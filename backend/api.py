import json
import os
from pathlib import Path
from urllib.request import Request, urlopen

import psycopg
from starlette.applications import Starlette
from starlette.concurrency import run_in_threadpool
from starlette.responses import FileResponse, JSONResponse
from starlette.routing import Route, Mount
from starlette.staticfiles import StaticFiles

from . import analytics, inventory
from .core import Problem, authorize, database, login, quantity, register, string, token_hash

ROOT = Path(__file__).resolve().parents[1]
STAFF = {"responsable","admin"}
DATA = {"analyste","admin"}
INSIGHTS = STAFF | DATA
roles = {"client","responsable","analyste","admin"}
routes = []


def endpoint(path, method, allowed=None):
    def wrap(fn):
        async def view(request):
            try:
                data = {}
                if method in {"POST","PATCH"}:
                    body = bytearray()
                    async for chunk in request.stream():
                        body.extend(chunk)
                        if len(body)>2_200_000:
                            raise Problem(413,"Fichier trop volumineux.")
                    if body:
                        data = json.loads(body)
                    if not isinstance(data,dict):
                        raise Problem(422,"Objet JSON attendu.")
                def execute():
                    with database() as conn:
                        user = None if allowed is None else authorize(conn,request,allowed)
                        result = fn(conn,request,user,data)
                    value,status = result if isinstance(result,tuple) else (result,200)
                    return JSONResponse(value,status)
                return await run_in_threadpool(execute)
            except Problem as error:
                return JSONResponse({"erreur":str(error)},error.status)
            except (json.JSONDecodeError,UnicodeDecodeError):
                return JSONResponse({"erreur":"JSON invalide."},400)
            except psycopg.OperationalError:
                return JSONResponse({"erreur":"Base momentanément indisponible."},503)
        routes.append(Route(path,view,methods=[method]))
        return fn
    return wrap


@endpoint("/produits","GET")
def products(c,r,u,d):
    return inventory.catalogue(c)


@endpoint("/produits/{sku}/parametres","PATCH",STAFF)
def parameters(c,r,u,d):
    lead = quantity(d, "delai_jours")
    safety = quantity(d, "stock_securite", 0)
    if lead > 90:
        raise Problem(422, "Le délai doit être compris entre 1 et 90 jours.")
    result = c.execute("""
        UPDATE products SET lead_days=%s, safety_stock=%s WHERE sku=%s RETURNING sku
    """, (lead, safety, r.path_params["sku"])).fetchone()
    if not result:
        raise Problem(404, "Référence inconnue.")
    return result


@endpoint("/inscription","POST")
def signup(c,r,u,d):
    return register(c,d),201


@endpoint("/connexion","POST")
def signin(c,r,u,d):
    return login(c,d)


@endpoint("/deconnexion","POST",roles)
def signout(c,r,u,d):
    c.execute("DELETE FROM stock_sessions WHERE token_hash=%s",(token_hash(r.headers["authorization"][7:]),))
    return {"ok":True}


@endpoint("/profil","GET",roles)
def profile(c,r,u,d):
    return {"identifiant":u["login"],"nom":u["display_name"],"role":u["role"]}


@endpoint("/profil","PATCH",roles)
def set_profile(c,r,u,d):
    name=string(d,"nom",100)
    c.execute("UPDATE stock_users SET display_name=%s WHERE login=%s",(name,u["login"]))
    return {"nom":name}


@endpoint("/utilisateurs","GET",{"admin"})
def users(c,r,u,d):
    return c.execute("SELECT login AS identifiant,display_name AS nom,role FROM stock_users ORDER BY login").fetchall()


@endpoint("/utilisateurs/{identifiant}/role","PATCH",{"admin"})
def set_role(c,r,u,d):
    name,role=r.path_params["identifiant"],d.get("role")
    if name==u["login"] or not isinstance(role,str) or role not in roles:
        raise Problem(422,"Choisir un autre compte et un rôle valide.")
    if not c.execute("UPDATE stock_users SET role=%s WHERE login=%s RETURNING login",(role,name)).fetchone():
        raise Problem(404,"Compte inconnu.")
    c.execute("DELETE FROM stock_sessions WHERE login=%s",(name,))
    return {"identifiant":name,"role":role}


endpoint("/commandes","POST",{"client"})(inventory.create_order)
endpoint("/receptions","POST",STAFF)(inventory.receive)


@endpoint("/commandes/miennes","GET",{"client"})
def mine(c,r,u,d):
    return inventory.order_list(c,u["login"])


@endpoint("/commandes","GET",STAFF)
def orders(c,r,u,d):
    return inventory.order_list(c)


@endpoint("/commandes/{id:int}","PATCH",STAFF)
def close(c,r,u,d):
    return inventory.finish_order(c,r.path_params["id"],d)


@endpoint("/datasets","GET",DATA)
def datasets(c,r,u,d):
    return analytics.datasets(c)


@endpoint("/datasets","POST",DATA)
def upload(c,r,u,d):
    return analytics.import_dataset(c,u,d),201


@endpoint("/datasets/{id:int}","GET",DATA)
def rows(c,r,u,d):
    return analytics.sales(c,r.path_params["id"])


@endpoint("/datasets/{id:int}","DELETE",{"admin"})
def remove(c,r,u,d):
    if not c.execute("DELETE FROM datasets WHERE id=%s RETURNING id",(r.path_params["id"],)).fetchone():
        raise Problem(404,"Dataset inconnu.")
    return {"ok":True}


@endpoint("/datasets/{id:int}/analyser","POST",DATA)
def calculate(c,r,u,d):
    return analytics.analyze(c,r.path_params["id"]),201


@endpoint("/previsions","GET",INSIGHTS)
def forecasts(c,r,u,d):
    return analytics.latest(c)


@endpoint("/previsions/{sku}/explication","POST",INSIGHTS)
def explain(c,r,u,d):
    analysis=analytics.latest(c)
    row=next((item for item in analysis["produits"] if item["sku"]==r.path_params["sku"]),None)
    if not row or row.get("a_commander") is None:
        raise Problem(422,"Prévision ou stock indisponible.")
    key=os.getenv("OPENAI_API_KEY")
    if not key:
        raise Problem(503,"Configurer OPENAI_API_KEY sur le serveur pour activer cette option.")
    facts={k:row[k] for k in ("delai_jours","stock_disponible","stock_securite","demande_7_jours","demande_delai","a_commander")}
    body={"model":os.getenv("OPENAI_MODEL","gpt-4o-mini"),"messages":[
        {"role":"system","content":"Explique ces indicateurs de stock en français en deux phrases. Utilise uniquement les valeurs calculées. Distingue la semaine et le délai fournisseur."},
        {"role":"user","content":json.dumps(facts)}]}
    request=Request("https://api.openai.com/v1/chat/completions",data=json.dumps(body).encode(),
                    headers={"Authorization":f"Bearer {key}","Content-Type":"application/json"})
    try:
        with urlopen(request,timeout=20) as reply:
            message=json.load(reply)["choices"][0]["message"]["content"]
        if not isinstance(message,str) or not message.strip():
            raise ValueError
    except (OSError,KeyError,IndexError,TypeError,ValueError):
        raise Problem(502,"Explication externe indisponible.") from None
    return {"explication":message}


async def web(request):
    return FileResponse(ROOT/"web"/"index.html")


async def failure(request,exc):
    return JSONResponse({"erreur":"Erreur interne. Consultez le journal du serveur."},500)


app=Starlette(routes=routes+[Route("/",web),Mount("/web",StaticFiles(directory=ROOT/"web"),name="web")],
              exception_handlers={500:failure})

