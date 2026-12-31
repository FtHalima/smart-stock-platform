from uuid import uuid4

import base64
import binascii
import io
import re

from PIL import Image, UnidentifiedImageError

import json
import os
from pathlib import Path
from urllib.request import Request, urlopen

import psycopg
from starlette.applications import Starlette
from starlette.concurrency import run_in_threadpool
from starlette.responses import FileResponse, JSONResponse, Response
from starlette.routing import Route, Mount
from starlette.staticfiles import StaticFiles

from . import analytics, inventory
from .core import Problem, authorize, database, login, quantity, register, string, token_hash

ROOT = Path(__file__).resolve().parents[1]
STAFF = DATA = INSIGHTS = frozenset({"admin"})
roles = {"client", "admin"}
routes = []


def endpoint(path, method, allowed=None, max_body=2_200_000):
    def wrap(fn):
        async def view(request):
            try:
                data = {}
                if method in {"POST","PATCH"}:
                    body = bytearray()
                    async for chunk in request.stream():
                        body.extend(chunk)
                        if len(body) > max_body:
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
def products(c, r, u, d):

    catalogue_public = []

    fichier_photos = ROOT / "web" / "images" / "produits" / "photos.json"
    photos_web = json.loads(fichier_photos.read_text(encoding="utf-8-sig"))

    photos_sql = {
        ligne["sku"]
        for ligne in c.execute("SELECT sku FROM product_images").fetchall()
    }

    for produit in inventory.catalogue(c):
        stock = produit["stock_disponible"]

        if stock is None:
            disponibilite = "inconnu"
        elif stock <= 0:
            disponibilite = "rupture"
        else:
            disponibilite = "disponible"

        sku = produit["sku"]
        if sku in photos_sql:
            image_url = f"/produits/{sku}/photo"
        elif sku in photos_web:
            image_url = f"/web/images/produits/{photos_web[sku]}"
        else:
            image_url = None

        catalogue_public.append({

            "sku": produit["sku"],
            "nom": produit["nom"],
            "unite": produit["unite"],
            "categorie": produit["categorie"],
            "format_ml": produit["format_ml"],
            "prix_dh": produit["prix_dh"],
            "image_url": image_url,
            "disponibilite": disponibilite,
        })

    return catalogue_public


@endpoint("/gestion/produits", "GET", {"admin"})
def produits_gestion(c, r, u, d):
    return inventory.catalogue(c)



@endpoint("/gestion/produits", "POST", {"admin"}, max_body=7_100_000)
def creer_produit(conn, request, user, data):
    sku = string(data, "sku", 50).upper()
    nom = string(data, "nom", 150)
    categorie = string(data, "categorie", 20)
    unite = string(data, "unite", 20)
    format_ml = quantity(data, "format_ml")

    prix_dh = lire_prix(data)

    if not re.fullmatch(r"[A-Z0-9][A-Z0-9_-]*", sku):
        raise Problem(422, "Référence invalide. Exemple : MASQUE_VISAGE.")
    if categorie not in {"Visage", "Corps"}:
        raise Problem(422, "Choisissez Visage ou Corps.")
    if unite not in {"pot", "flacon", "tube"}:
        raise Problem(422, "Choisissez pot, flacon ou tube.")

    photo = data.get("image_base64")
    if not isinstance(photo, str) or not photo:
        raise Problem(422, "Choisissez une photo du produit.")
    try:
        contenu = base64.b64decode(photo, validate=True)
    except (ValueError, binascii.Error):
        raise Problem(422, "La photo transmise est illisible.") from None

    if len(contenu) > 5 * 1024 * 1024:
        raise Problem(413, "La photo dépasse 5 Mo.")

    formats = {"JPEG": "image/jpeg", "PNG": "image/png", "WEBP": "image/webp"}
    try:
        with Image.open(io.BytesIO(contenu)) as image:
            type_image = formats.get(image.format)
            if type_image is None:
                raise Problem(422, "Choisissez une image JPG, PNG ou WebP.")
            image.verify()
    except (UnidentifiedImageError, OSError, SyntaxError, Image.DecompressionBombError):
        raise Problem(422, "La photo est invalide ou trop grande.") from None

    produit = conn.execute(
        """
        INSERT INTO products (sku, name, unit, categorie, format_ml, prix_dh)
        VALUES (%s, %s, %s, %s, %s, %s)
        ON CONFLICT (sku) DO NOTHING
        RETURNING sku
        """,
        (sku, nom, unite, categorie, format_ml, prix_dh),
    ).fetchone()

    if produit is None:
        raise Problem(409, "Cette référence produit existe déjà.")

    conn.execute(
        "INSERT INTO product_images (sku, content_type, image_data) VALUES (%s, %s, %s)",
        (sku, type_image, contenu),
    )
    conn.execute(
        "INSERT INTO stock_snapshots (sku, day, quantity) VALUES (%s, CURRENT_DATE, 0)",
        (sku,),
    )
    return {"sku": sku, "nom": nom, "disponibilite": "rupture"}, 201
def lire_prix(data):
    prix = string(data, "prix_dh", 11).replace(",", ".")
    if not re.fullmatch(r"[0-9]{1,8}(?:\.[0-9]{1,2})?", prix):
        raise Problem(422, "Saisissez un prix positif ou nul avec deux décimales maximum.")
    return prix


@endpoint("/gestion/produits/{sku}/prix", "PATCH", STAFF)
def modifier_prix(conn, request, user, data):
    prix = lire_prix(data)
    produit = conn.execute(
        """
        UPDATE products
        SET prix_dh = %s
        WHERE sku = %s
        RETURNING sku, prix_dh::text AS prix_dh
        """,
        (prix, request.path_params["sku"]),
    ).fetchone()

    if produit is None:
        raise Problem(404, "Produit introuvable.")

    return produit



@endpoint("/produits/{sku}/parametres", "PATCH", STAFF)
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
    return c.execute("""
        SELECT login AS identifiant, display_name AS nom, role,
               delivery_address AS adresse, delivery_city AS ville, delivery_phone AS telephone
        FROM stock_users WHERE login = %s
    """, (u["login"],)).fetchone()


@endpoint("/profil","PATCH",roles)
def set_profile(c,r,u,d):
    name=string(d,"nom",100)
    fields = [("adresse", 250), ("ville", 100), ("telephone", 30)]
    values = []
    for field, limit in fields:
        if field not in d:
            values.append(None)
        elif d[field] == "":
            values.append("")
        else:
            values.append(string(d, field, limit))
    c.execute("""
        UPDATE stock_users SET display_name = %s,
            delivery_address = COALESCE(%s, delivery_address),
            delivery_city = COALESCE(%s, delivery_city),
            delivery_phone = COALESCE(%s, delivery_phone)
        WHERE login = %s
    """, (name, *values, u["login"]))
    return profile(c, r, u, {})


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


@endpoint("/gestion/commandes-fournisseur", "POST", STAFF)
def creer_commande_fournisseur(conn, request, user, data):
    sku = string(data, "sku", 50).upper()
    fournisseur = string(data, "fournisseur", 150)
    quantite = quantity(data, "quantite")
    cle = inventory.request_key(request)
    gestionnaire = user["login"]

    inventory.lock_products(conn, [sku])

    commande = conn.execute(
        """
        INSERT INTO supplier_orders
            (sku, supplier_name, quantity, created_by, request_id)
        VALUES (%s, %s, %s, %s, %s)
        ON CONFLICT (created_by, request_id) DO NOTHING
        RETURNING id
        """,
        (sku, fournisseur, quantite, gestionnaire, cle),
    ).fetchone()

    if commande:
        return {"id": commande["id"], "statut": "en attente"}, 201

    # Une même demande peut être renvoyée après une coupure réseau.
    existante = conn.execute(
        """
        SELECT id, sku, supplier_name, quantity, receipt_id
        FROM supplier_orders
        WHERE created_by = %s AND request_id = %s
        """,
        (gestionnaire, cle),
    ).fetchone()

    if (existante["sku"], existante["supplier_name"], existante["quantity"]) != (
        sku, fournisseur, quantite
    ):
        raise Problem(409, "Cette clé a déjà servi pour une autre commande.")

    statut = "en attente" if existante["receipt_id"] is None else "réceptionnée"
    return {"id": existante["id"], "statut": statut}, 200


@endpoint("/gestion/commandes-fournisseur", "GET", STAFF)
def commandes_fournisseur_en_attente(conn, request, user, data):
    return conn.execute(
        """
        SELECT s.id, s.sku, p.name AS produit,
               s.supplier_name AS fournisseur,
               s.quantity AS quantite,
               s.ordered_at::text AS date_commande
        FROM supplier_orders s
        JOIN products p ON p.sku = s.sku
        WHERE s.receipt_id IS NULL
        ORDER BY s.ordered_at DESC, s.id DESC
        """
    ).fetchall()


@endpoint("/gestion/commandes-fournisseur/{id:int}/reception", "POST", STAFF)
def receptionner_commande_fournisseur(conn, request, user, data):
    commande = conn.execute(
        """
        SELECT id, sku, quantity, receipt_id
        FROM supplier_orders
        WHERE id = %s
        FOR UPDATE
        """,
        (request.path_params["id"],),
    ).fetchone()

    if commande is None:
        raise Problem(404, "Commande fournisseur introuvable.")

    if commande["receipt_id"] is not None:
        return {
            "reception_id": commande["receipt_id"],
            "deja_receptionnee": True,
        }

    sku = commande["sku"]
    quantite = commande["quantity"]
    inventory.lock_products(conn, [sku])

    reception = conn.execute(
        """
        INSERT INTO receipts (login, request_id, sku, quantity)
        VALUES (%s, %s, %s, %s)
        RETURNING id
        """,
        (user["login"], uuid4(), sku, quantite),
    ).fetchone()

    inventory.adjust_stock(conn, sku, quantite)
    conn.execute(
        "UPDATE supplier_orders SET receipt_id = %s WHERE id = %s",
        (reception["id"], commande["id"]),
    )

    return {
        "reception_id": reception["id"],
        "deja_receptionnee": False,
    }, 201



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
        quantite = row["a_commander"]
        if quantite == 0:
            recommandation = "Aucun réapprovisionnement recommandé."
        else:
            recommandation = f"Quantité à commander : {quantite}."

        return {
            "source": "calcul",
            "explication": (
                f"Explication calculée — {row['nom']}. "
                f"Demande prévue sur 7 jours : {row['demande_7_jours']}. "
                f"Demande prévue pendant le délai fournisseur "
                f"de {row['delai_jours']} jours : {row['demande_delai']}. "
                f"Stock disponible lors de l’analyse : {row['stock_disponible']}. "
                f"Stock de sécurité : {row['stock_securite']}. "
                f"{recommandation}"
            ),
        }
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

    except (OSError, KeyError, IndexError, TypeError, ValueError):
        raise Problem(502, "Explication externe indisponible.") from None

    return {"source": "llm", "explication": message}

async def photo_produit(request):
    sku = request.path_params["sku"]

    def lire_photo():
        with database() as conn:
            return conn.execute(
                "SELECT content_type, image_data FROM product_images WHERE sku = %s",
                (sku,),
            ).fetchone()

    photo = await run_in_threadpool(lire_photo)

    if photo is None:
        return JSONResponse({"erreur": "Photo introuvable."}, status_code=404)

    return Response(
        content=bytes(photo["image_data"]),
        media_type=photo["content_type"],
        headers={"X-Content-Type-Options": "nosniff"},
    )


routes.append(Route("/produits/{sku}/photo", photo_produit, methods=["GET"]))



async def web(request):
    return FileResponse(ROOT/"web"/"index.html")


async def failure(request,exc):
    return JSONResponse({"erreur":"Erreur interne. Consultez le journal du serveur."},500)


app=Starlette(routes=routes+[Route("/",web),Mount("/web",StaticFiles(directory=ROOT/"web"),name="web")],
              exception_handlers={500:failure})

