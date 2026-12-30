"""Copie initiale du catalogue local vers une base Neon vide pour la démo."""
from getpass import getpass
from pathlib import Path
from urllib.parse import urlsplit

import psycopg


def main():
    url = getpass("Collez la chaîne PostgreSQL Neon (saisie masquée) : ").strip()
    host = urlsplit(url).hostname or ""
    if not host.endswith(".neon.tech"):
        raise SystemExit("Utilisez la chaîne PostgreSQL affichée par Neon dans Connect.")
    password = getpass("Mot de passe PostgreSQL LOCAL de postgres : ")
    schema = Path(__file__).with_name("schema.sql").read_text(encoding="utf-8")
    with psycopg.connect(host="localhost", dbname="smart_stock", user="postgres",
                         port=5432, password=password, connect_timeout=10) as source:
        source.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        produits = source.execute("""
            SELECT sku, name, unit, lead_days, safety_stock, categorie, format_ml, prix_dh
            FROM products ORDER BY sku
        """).fetchall()
        if not produits:
            raise SystemExit("Le catalogue local est vide. Transfert arrêté.")
        stocks = source.execute("SELECT sku, quantity FROM available_stock").fetchall()
        photos = source.execute("SELECT sku, content_type, image_data FROM product_images").fetchall()

    with psycopg.connect(url, sslmode="require", connect_timeout=20) as cible:
        cible.execute(schema)
        cible.execute("LOCK TABLE products IN SHARE ROW EXCLUSIVE MODE")
        if cible.execute("SELECT EXISTS (SELECT 1 FROM products)").fetchone()[0]:
            raise SystemExit("Neon contient déjà des produits. Aucune donnée remplacée.")
        with cible.cursor() as cur:
            cur.executemany("""
                INSERT INTO products(sku, name, unit, lead_days, safety_stock, categorie, format_ml, prix_dh)
                VALUES (%s,%s,%s,%s,%s,%s,%s,%s)
            """, produits)
            cur.executemany("INSERT INTO stock_snapshots(sku, day, quantity) VALUES (%s,CURRENT_DATE,%s)", stocks)
            cur.executemany("INSERT INTO product_images(sku, content_type, image_data) VALUES (%s,%s,%s)", photos)
    print(f"Transfert terminé : {len(produits)} produits, {len(stocks)} stocks et {len(photos)} photos SQL.")


if __name__ == "__main__":
    main()
