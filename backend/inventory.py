from .core import Problem, quantity, request_key, string


def catalogue(conn):
    return conn.execute("""
        SELECT p.sku, p.name AS nom, p.unit AS unite, a.quantity AS stock_disponible,
               p.lead_days AS delai_jours, p.safety_stock AS stock_securite,
               p.categorie, p.format_ml, p.prix_dh::text AS prix_dh
        FROM products p LEFT JOIN available_stock a USING(sku) ORDER BY p.sku
    """).fetchall()


def order_items(payload):
    lines = payload.get("lignes")
    if not isinstance(lines, list) or not 1 <= len(lines) <= 100:
        raise Problem(422, "Le panier doit contenir de 1 à 100 lignes.")
    items = {}
    for line in lines:
        if not isinstance(line, dict):
            raise Problem(422, "Ligne invalide.")
        sku = string(line, "sku")
        if sku in items:
            raise Problem(422, "Regroupez les quantités d’une même référence.")
        items[sku] = quantity(line)
    return items


def lock_products(conn, skus):
    rows = conn.execute("SELECT sku FROM products WHERE sku=ANY(%s) ORDER BY sku FOR UPDATE",
                        (list(skus),)).fetchall()
    if len(rows) != len(skus):
        raise Problem(404, "Référence inconnue.")


def create_order(conn, req, user, payload):
    items = order_items(payload)
    key = request_key(req)
    who = user["login"]
    adresse = ville = telephone = None
    if "livraison" in payload:
        livraison = payload["livraison"]
        if not isinstance(livraison, dict):
            raise Problem(422, "Les informations de livraison sont invalides.")
        adresse = string(livraison, "adresse", 250)
        ville = string(livraison, "ville", 100)
        telephone = string(livraison, "telephone", 30)

    row = conn.execute("""
        INSERT INTO customer_orders (
            customer_id, request_id, delivery_address, delivery_city, delivery_phone
        )
        VALUES (%s, %s, %s, %s, %s)
        ON CONFLICT DO NOTHING
        RETURNING id, status
    """, (who, key, adresse, ville, telephone)).fetchone()

    if not row:
        row = conn.execute("""
            SELECT id, status, delivery_address, delivery_city, delivery_phone
            FROM customer_orders
            WHERE customer_id = %s AND request_id = %s
        """, (who, key)).fetchone()

        lines = conn.execute("""
            SELECT sku, quantity FROM order_lines WHERE order_id = %s
        """, (row["id"],)).fetchall()

        memes_articles = {x["sku"]: x["quantity"] for x in lines} == items
        livraison_enregistree = (
            row["delivery_address"], row["delivery_city"], row["delivery_phone"]
        )
        if not memes_articles or livraison_enregistree != (adresse, ville, telephone):
            raise Problem(409, "Cette confirmation correspond déjà à une autre commande.")

        return {"id": row["id"], "statut": row["status"]}, 200

    lock_products(conn, items)

    produits = conn.execute(
        """
        SELECT p.sku, p.prix_dh, a.quantity AS disponible
        FROM products p
        LEFT JOIN available_stock a ON a.sku = p.sku
        WHERE p.sku = ANY(%s)
        """,
        (list(items),),
    ).fetchall()
    par_reference = {p["sku"]: p for p in produits}

    for sku, quantite in items.items():
        produit = par_reference[sku]

        if produit["disponible"] is None or quantite > produit["disponible"]:
            raise Problem(409, "La quantité demandée est indisponible. Veuillez la réduire.")

        if produit["prix_dh"] is None:
            raise Problem(409, "Le prix de ce produit doit être renseigné avant la commande.")

        conn.execute(
            """
            INSERT INTO order_lines (order_id, sku, quantity, prix_unitaire_dh)
            VALUES (%s, %s, %s, %s)
            """,
            (row["id"], sku, quantite, produit["prix_dh"]),
        )

    return {"id": row["id"], "statut": "confirmée"}, 201


def adjust_stock(conn, sku, delta):
    latest = conn.execute("""
        SELECT quantity FROM stock_snapshots WHERE sku=%s AND day<=CURRENT_DATE
        ORDER BY day DESC LIMIT 1
    """, (sku,)).fetchone()
    value = (latest["quantity"] if latest else 0) + delta
    if value < 0 or value > 2147483647:
        raise Problem(409, "Mouvement incompatible avec le stock physique.")
    conn.execute("""
        INSERT INTO stock_snapshots(sku,day,quantity) VALUES (%s,CURRENT_DATE,%s)
        ON CONFLICT(sku,day) DO UPDATE SET quantity=EXCLUDED.quantity
    """, (sku,value))


def receive(conn, req, user, payload):
    key = request_key(req)
    sku, qty = string(payload,"sku"), quantity(payload)
    lock_products(conn, [sku])
    row = conn.execute("""
        INSERT INTO receipts(login,request_id,sku,quantity) VALUES (%s,%s,%s,%s)
        ON CONFLICT DO NOTHING RETURNING id
    """, (user["login"], key, sku, qty)).fetchone()
    if not row:
        row = conn.execute("SELECT id,sku,quantity FROM receipts WHERE login=%s AND request_id=%s",
                           (user["login"],key)).fetchone()
        if (row["sku"],row["quantity"]) != (sku,qty):
            raise Problem(409, "Clé utilisée pour une autre réception.")
        return {"id":row["id"]}, 200
    adjust_stock(conn, sku, qty)
    return {"id":row["id"]}, 201


def order_list(conn, customer=None):
    where = "WHERE o.customer_id = %s" if customer is not None else ""
    params = (customer,) if customer is not None else ()

    return conn.execute(f"""
        SELECT
            o.id,
            o.status AS statut,
            o.customer_id AS client,
            o.confirmed_at::text AS date,
            o.delivery_address AS adresse, o.delivery_city AS ville, o.delivery_phone AS telephone,
            jsonb_agg(
                jsonb_build_object(
                    'sku', l.sku,
                    'nom', p.name,
                    'quantite', l.quantity,
                    'prix_unitaire_dh', l.prix_unitaire_dh::text,
                    'sous_total_dh', (l.quantity * l.prix_unitaire_dh)::text
                )
                ORDER BY l.sku
            ) AS lignes,
            CASE
                WHEN count(l.prix_unitaire_dh) = count(*)
                THEN sum(l.quantity * l.prix_unitaire_dh)::text
            END AS total_dh
        FROM customer_orders o
        JOIN order_lines l ON l.order_id = o.id
        JOIN products p ON p.sku = l.sku
        {where}
        GROUP BY o.id
        ORDER BY o.id DESC
    """, params).fetchall()


def finish_order(conn, order_id, payload):
    status = string(payload,"statut")
    if status not in {"expédiée","annulée"}:
        raise Problem(422,"Statut inconnu.")
    row = conn.execute("SELECT status FROM customer_orders WHERE id=%s FOR UPDATE",(order_id,)).fetchone()
    if not row:
        raise Problem(404,"Commande inconnue.")
    if row["status"] == status:
        return {"id":order_id,"statut":status}
    if row["status"] != "confirmée":
        raise Problem(409,"Cette commande est déjà clôturée.")
    lines = conn.execute("SELECT sku,quantity FROM order_lines WHERE order_id=%s",(order_id,)).fetchall()
    lock_products(conn,[l["sku"] for l in lines])
    if status=="expédiée":
        for line in lines:
            adjust_stock(conn,line["sku"],-line["quantity"])
    conn.execute("UPDATE customer_orders SET status=%s,closed_at=now() WHERE id=%s",(status,order_id))
    return {"id":order_id,"statut":status}

