from .core import Problem, quantity, request_key, string


def catalogue(conn):
    return conn.execute("""
        SELECT p.sku, p.name AS nom, p.unit AS unite, a.quantity AS stock_disponible,
               p.lead_days AS delai_jours, p.safety_stock AS stock_securite,
               p.categorie, p.format_ml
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
    row = conn.execute("""
        INSERT INTO customer_orders(customer_id,request_id) VALUES(%s,%s)
        ON CONFLICT DO NOTHING RETURNING id,status
    """, (who,key)).fetchone()
    if not row:
        row = conn.execute("SELECT id,status FROM customer_orders WHERE customer_id=%s AND request_id=%s",
                           (who,key)).fetchone()
        lines = conn.execute("SELECT sku,quantity FROM order_lines WHERE order_id=%s", (row["id"],)).fetchall()
        if {x["sku"]:x["quantity"] for x in lines} != items:
            raise Problem(409, "Clé déjà utilisée pour un autre panier.")
        return {"id": row["id"], "statut": row["status"]}, 200
    lock_products(conn, items)
    rows = conn.execute("SELECT sku,quantity FROM available_stock WHERE sku=ANY(%s)", (list(items),)).fetchall()
    available = {x["sku"]:x["quantity"] for x in rows}
    for sku, qty in items.items():
        if qty > available.get(sku, 0):
           raise Problem(409, "La quantité demandée est indisponible. Veuillez la réduire.")
        conn.execute("INSERT INTO order_lines VALUES (%s,%s,%s)", (row["id"],sku,qty))
    return {"id":row["id"],"statut":"confirmée"}, 201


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
    where = "WHERE o.customer_id=%s" if customer else ""
    return conn.execute(f"""
        SELECT o.id,o.status AS statut,o.customer_id AS client,o.confirmed_at::text AS date,
          jsonb_agg(jsonb_build_object('sku',l.sku,'quantite',l.quantity) ORDER BY l.sku) AS lignes
        FROM customer_orders o JOIN order_lines l ON l.order_id=o.id {where}
        GROUP BY o.id ORDER BY o.id DESC
    """, (customer,) if customer else ()).fetchall()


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

