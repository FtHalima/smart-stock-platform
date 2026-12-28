import csv
import io
import math
from collections import Counter
from datetime import date, timedelta

import pandas as pd
from sklearn.linear_model import Ridge
from sklearn.metrics import mean_absolute_error
from psycopg.types.json import Jsonb

from .core import Problem, string
from .inventory import catalogue

FIELDS = ["sku", "day", "sold", "was_available"]


def import_dataset(conn, user, payload):
    meta = [string(payload, f, 600) for f in ("titre", "description", "categorie", "source")]
    raw = string(payload, "csv", 2_000_000)
    reader = csv.DictReader(io.StringIO(raw.lstrip("\ufeff")), strict=True)
    if sorted(reader.fieldnames or []) != sorted(FIELDS):
        raise Problem(422, "Colonnes CSV attendues : " + ", ".join(FIELDS))
    known = {p["sku"] for p in catalogue(conn)}
    seen, valid, errors = set(), [], Counter()
    total = 0
    try:
        for total, row in enumerate(reader, 1):
            if total > 30000:
                raise Problem(422,"Maximum de 30 000 observations par import.")
            try:
                if None in row or any(not (row[f] or "").strip() for f in FIELDS):
                    raise ValueError("champs manquants ou supplémentaires")
                sku, day, sold, flag = [row[f].strip() for f in FIELDS]
                if sku not in known:
                    raise ValueError("référence inconnue")
                try:
                    day = date.fromisoformat(day)
                except ValueError:
                    raise ValueError("date invalide") from None
                if day > date.today():
                    raise ValueError("date future")
                if not sold.isascii() or not sold.isdigit() or len(sold)>10 or int(sold)>2147483647:
                    raise ValueError("quantité invalide")
                if flag.lower() not in {"true","false"}:
                    raise ValueError("disponibilité invalide")
                if (sku,day) in seen:
                    raise ValueError("doublon produit-jour")
                seen.add((sku,day))
                valid.append((sku,day,int(sold),flag.lower()=="true"))
            except ValueError as issue:
                errors[str(issue)]+=1
    except csv.Error:
        raise Problem(422,"CSV illisible.") from None
    if not valid:
        raise Problem(422, "Aucune ligne exploitable : " + str(dict(errors)))
    dataset = conn.execute("""
        INSERT INTO datasets(title,description,category,source,owner_login,total_rows,rejected,issues)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s) RETURNING id
    """, (*meta,user["login"],total,total-len(valid),Jsonb(dict(errors)))).fetchone()["id"]
    with conn.cursor() as cur:
        cur.executemany("INSERT INTO dataset_sales VALUES (%s,%s,%s,%s,%s)", [(dataset,*r) for r in valid])
    return {"id":dataset,"lignes_valides":len(valid),"qualite":round(100*len(valid)/total,2),"erreurs":dict(errors)}


def datasets(conn):
    return conn.execute("""
        SELECT id,title AS titre,description,category AS categorie,source,owner_login AS responsable,
        imported_at::text AS date,total_rows AS lignes,rejected AS rejetees,issues AS erreurs,
        round(100.0*(total_rows-rejected)/total_rows,2)::float8 AS qualite
        FROM datasets ORDER BY id DESC
    """).fetchall()


def sales(conn, dataset):
    if not conn.execute("SELECT 1 FROM datasets WHERE id=%s",(dataset,)).fetchone():
        raise Problem(404,"Dataset inconnu.")
    return conn.execute("""
        SELECT sku,day::text AS day,sold,available AS was_available FROM dataset_sales
        WHERE dataset_id=%s ORDER BY day,sku
    """,(dataset,)).fetchall()


def weekdays(index):
    return pd.DataFrame({i:(index.day_of_week==i).astype(int) for i in range(7)})


def project(series, today, horizon):
    # Only completed days with observed availability participate in fitting and evaluation.
    series = series.loc[series.index < pd.Timestamp(today)].sort_index()
    split = pd.Timestamp(today)-pd.Timedelta(days=7)
    train, test = series.loc[series.index<split],series.loc[series.index>=split]
    reference = train.loc[train.index>=split-pd.Timedelta(days=7)]
    if len(train)<21 or train.index.day_of_week.nunique()<7 or len(test)<5 or len(reference)<5:
        return None
    model = Ridge(alpha=1.0).fit(weekdays(train.index),train)
    estimate=model.predict(weekdays(test.index)).clip(min=0)
    mae=float(mean_absolute_error(test,estimate))
    baseline=float(mean_absolute_error(test,[reference.mean()]*len(test)))
    model.fit(weekdays(series.index),series)
    dates=pd.date_range(today,periods=horizon)
    return {"mae":round(mae,3),"mae_reference":round(baseline,3),"jours_test":len(test),
            "intercept":float(model.intercept_), "coefficients":model.coef_.tolist(),
            "journalier":model.predict(weekdays(dates)).clip(min=0).tolist()}


def analyze(conn, dataset):
    rows=sales(conn,dataset)
    df=pd.DataFrame(rows)
    df["day"]=pd.to_datetime(df["day"])
    # Confirmed shipments after the last imported observation augment history once.
    extras=conn.execute("""
        SELECT l.sku,o.closed_at::date AS day,sum(l.quantity)::bigint AS sold
        FROM order_lines l JOIN customer_orders o ON o.id=l.order_id
        WHERE o.status='expédiée' AND o.closed_at::date > COALESCE(
          (SELECT max(day) FROM dataset_sales d WHERE d.dataset_id=%s AND d.sku=l.sku),DATE '1900-01-01')
        GROUP BY l.sku,o.closed_at::date
    """,(dataset,)).fetchall()
    if extras:
        extra=pd.DataFrame(extras).assign(was_available=True)
        extra["day"]=pd.to_datetime(extra["day"])
        df=pd.concat([df,extra],ignore_index=True)
    today=date.today()
    result=[]
    for product in catalogue(conn):
        series=df.loc[(df.sku==product["sku"]) & df.was_available].set_index("day").sold.sort_index()
        row=dict(product)
        projected=project(series,today,max(7,product["delai_jours"]))
        row["modele"]=projected
        row["pics"]=[]
        hist=series.shift().rolling(28,min_periods=14)
        limits=hist.mean()+3*hist.std(ddof=0)
        for when,val in series[series>limits].items():
            row["pics"].append({"date":str(when.date()),"ventes":int(val),"seuil":round(float(limits[when]),2)})
        if projected:
            daily=projected["journalier"]
            week=math.ceil(round(sum(daily[:7]),8))
            lead=math.ceil(round(sum(daily[:product["delai_jours"]]),8))
            q=product["stock_disponible"]
            row.update(demande_7_jours=week,demande_delai=lead,
                       risque_7_jours=None if q is None else q<week,
                       risque_delai=None if q is None else q<lead,
                       a_commander=None if q is None else max(0,lead+product["stock_securite"]-q))
        result.append(row)
    output={"date":today.isoformat(),"dataset_id":dataset,"produits":result}
    key=conn.execute("INSERT INTO analyses(dataset_id,result) VALUES(%s,%s) RETURNING id",
                     (dataset,Jsonb(output))).fetchone()["id"]
    return dict(output,id=key)


def latest(conn):
    row=conn.execute("SELECT id,result FROM analyses ORDER BY id DESC LIMIT 1").fetchone()
    if not row:
        raise Problem(404,"Aucune analyse publiée. Un analyste doit analyser un dataset.")
    return dict(row["result"],id=row["id"])


