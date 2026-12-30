"""Run from the repository root: python -m backend.manage --help."""
import argparse
import csv
import getpass
import io
from datetime import date, timedelta
from pathlib import Path

from .analytics import analyze, import_dataset
from .core import database, register

ROOT=Path(__file__).resolve().parents[1]


def sample_csv(end):
    stream=io.StringIO()
    writer=csv.writer(stream)
    writer.writerow(["sku","day","sold","was_available"])
    for i in range(90):
        day=end-timedelta(days=89-i)
        for sku,base in (("SERUM",2),("CREME",1)):
            sold=base+int(day.weekday()>=5)+int(i%11==0)
            if sku=="SERUM" and i==70:
                sold+=10
            writer.writerow([sku,day,sold,"true"])
    return stream.getvalue()


def seed(conn, owner):
    if not conn.execute("SELECT 1 FROM stock_users WHERE login=%s AND role IN ('analyste','admin')",(owner,)).fetchone():
        raise ValueError("Choisir un compte analyste ou administrateur existant.")
    for sku,name,unit,qty in (("SERUM","Sérum vitamine C","flacon",5),("CREME","Crème hydratante","pot",0)):
        conn.execute("INSERT INTO products(sku,name,unit) VALUES(%s,%s,%s) ON CONFLICT DO NOTHING",(sku,name,unit))
        conn.execute("""
          INSERT INTO stock_snapshots SELECT %s,CURRENT_DATE,%s
          WHERE NOT EXISTS (SELECT 1 FROM stock_snapshots WHERE sku=%s)
        """,(sku,qty,sku))
    end=date.today()-timedelta(days=1)
    data={"titre":f"Démonstration au {end}","description":"90 jours de ventes synthétiques pour deux produits.",
          "source":"Générateur déterministe de démonstration","categorie":"Ventes","csv":sample_csv(end)}
    old=conn.execute("SELECT id FROM datasets WHERE title=%s AND owner_login=%s AND source=%s",
                     (data["titre"],owner,data["source"])).fetchone()
    key=old["id"] if old else import_dataset(conn,{"login":owner},data)["id"]
    return analyze(conn,key)["id"]


def main():
    parser=argparse.ArgumentParser(description="Administration locale de StockCosmétiques")
    sub=parser.add_subparsers(dest="command",required=True)
    sub.add_parser("init")
    account=sub.add_parser("compte")
    account.add_argument("identifiant")
    account.add_argument("role",choices=["admin","analyste","responsable","client"])
    demo=sub.add_parser("demo")
    demo.add_argument("proprietaire")
    args=parser.parse_args()
    with database() as conn:
        if args.command=="init":
            conn.execute((ROOT/"backend/schema.sql").read_text(encoding="utf8"))
        elif args.command=="compte":
            register(conn,{"identifiant":args.identifiant,"nom":args.identifiant,
                           "mot_de_passe":getpass.getpass("Mot de passe : ")},args.role)
        else:
            print("Analyse publiée",seed(conn,args.proprietaire))
    print("Terminé.")


if __name__=="__main__":
    main()

