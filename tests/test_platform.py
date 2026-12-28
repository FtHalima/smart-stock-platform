"""Requires a dedicated PostgreSQL database specified by STOCK_TEST_DATABASE_URL."""
import asyncio
import io
import json
import os
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import patch
from uuid import uuid4

import psycopg
from psycopg import sql
from psycopg.conninfo import make_conninfo

from backend.app import app
from backend.core import database, register
from backend.manage import seed


def call(path, method="GET", data=None, token=None, key=None):
    body=json.dumps(data).encode() if data is not None else b""
    headers=[]
    if token:
        headers.append((b"authorization",f"Bearer {token}".encode()))
    if key:
        headers.append((b"idempotency-key",str(key).encode()))
    scope={"type":"http","method":method,"path":path,"headers":headers,"query_string":b"",
           "scheme":"http","http_version":"1.1"}
    messages=[]
    async def receive():
        return {"type":"http.request","body":body,"more_body":False}
    async def send(msg):
        messages.append(msg)
    asyncio.run(app(scope,receive,send))
    return messages[0]["status"],json.loads(messages[1]["body"])


@unittest.skipUnless(os.getenv("STOCK_TEST_DATABASE_URL"),"PostgreSQL de test requis")
class PlatformTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        base=os.environ["STOCK_TEST_DATABASE_URL"]
        conn=psycopg.connect(base,autocommit=True)
        cls.addClassCleanup(conn.close)
        name="stock_test_"+uuid4().hex
        conn.execute(sql.SQL("CREATE SCHEMA {}").format(sql.Identifier(name)))
        cls.addClassCleanup(conn.execute,sql.SQL("DROP SCHEMA {} CASCADE").format(sql.Identifier(name)))
        env=patch.dict(os.environ,STOCK_DATABASE_URL=make_conninfo(base,options="-c search_path="+name))
        env.start()
        cls.addClassCleanup(env.stop)
        cls.tokens={}
        with database() as db:
            schema=(Path(__file__).resolve().parents[1]/"backend/schema.sql").read_text(encoding="utf8")
            db.execute(schema)
            db.execute(schema)
            for role in ["client","responsable","admin","analyste"]:
                register(db,{"identifiant":role,"nom":role,"mot_de_passe":"mot-de-test-uniquement"},role)
            seed(db,"analyste")
        for role in ["client","responsable","admin","analyste"]:
            cls.tokens[role]=call("/connexion","POST",{"identifiant":role,"mot_de_passe":"mot-de-test-uniquement"})[1]["token"]

    def test_catalogue_checkout_receipt_and_lifecycle(self):
        client=self.tokens["client"]
        staff=self.tokens["responsable"]
        def stock():
            return next(p["stock_disponible"] for p in call("/produits")[1] if p["sku"]=="SERUM")
        basket={"lignes":[{"sku":"SERUM","quantite":2}]}
        key=uuid4()
        self.assertEqual(stock(),5)
        code,order=call("/commandes","POST",basket,client,key)
        self.assertEqual(code,201)
        self.assertEqual(call("/commandes","POST",basket,client,key),(200,order))
        self.assertEqual(stock(),3)
        self.assertEqual(call("/commandes","POST",{"lignes":[{"sku":"SERUM","quantite":4}]},client,uuid4())[0],409)
        self.assertEqual(call("/commandes/miennes",token=client)[1][0]["id"],order["id"])
        receipt={"sku":"SERUM","quantite":6}
        rk=uuid4()
        self.assertEqual(call("/receptions","POST",receipt,client,rk)[0],403)
        self.assertEqual(call("/receptions","POST",receipt,staff,rk)[0],201)
        self.assertEqual(call("/receptions","POST",receipt,staff,rk)[0],200)
        self.assertEqual(stock(),9)
        self.assertEqual(call("/commandes/"+str(order["id"]),"PATCH",{"statut":"expédiée"},staff)[0],200)
        self.assertEqual(stock(),9)

    def test_concurrent_checkout(self):
        with database() as db:
            db.execute("INSERT INTO products(sku,name,unit) VALUES('UNIQUE','Édition test','pièce')")
            db.execute("INSERT INTO stock_snapshots VALUES('UNIQUE',CURRENT_DATE,1)")
        gate=threading.Barrier(2)
        def checkout(_):
            gate.wait(timeout=10)
            return call("/commandes","POST",{"lignes":[{"sku":"UNIQUE","quantite":1}]},
                        self.tokens["client"],uuid4())[0]
        with ThreadPoolExecutor(2) as pool:
            self.assertEqual(sorted(pool.map(checkout,range(2))),[201,409])

    def test_insights_and_quality(self):
        analyst=self.tokens["analyste"]
        self.assertEqual(call("/previsions",token=self.tokens["client"])[0],403)
        result=call("/previsions",token=analyst)[1]
        serum=next(p for p in result["produits"] if p["sku"]=="SERUM")
        self.assertEqual(serum["modele"]["jours_test"],7)
        self.assertTrue(serum["risque_7_jours"])
        self.assertTrue(serum["pics"])
        d={"titre":"Qualité","categorie":"test","source":"synthétique","description":"doublon",
           "csv":"sku,day,sold,was_available\nSERUM,2020-01-01,3,true\nSERUM,2020-01-01,4,true"}
        status,res=call("/datasets","POST",d,analyst)
        self.assertEqual((status,res["qualite"]),(201,50.0))
        self.assertEqual(len(call("/datasets/"+str(res["id"]),token=analyst)[1]),1)
        self.assertEqual(call("/datasets/"+str(res["id"]),"DELETE",token=self.tokens["admin"])[0],200)

    def test_identity_and_permissions(self):
        payload={"identifiant":"nouveau","nom":"Client","mot_de_passe":"mot-de-test-uniquement","role":"admin"}
        self.assertEqual(call("/inscription","POST",payload)[1]["role"],"client")
        token=call("/connexion","POST",payload)[1]["token"]
        self.assertEqual(call("/commandes/miennes",token=token)[1],[])
        self.assertEqual(call("/profil","PATCH",{"nom":"Mina"},token)[1]["nom"],"Mina")
        self.assertEqual(call("/utilisateurs",token=token)[0],403)
        self.assertEqual(call("/deconnexion","POST",{},token)[0],200)
        self.assertEqual(call("/profil",token=token)[0],401)

    def test_llm_explanation_contract(self):
        token = self.tokens["analyste"]
        with patch.dict(os.environ, OPENAI_API_KEY=""):
            self.assertEqual(call("/previsions/SERUM/explication", "POST", {}, token)[0], 503)
        reply = io.BytesIO(json.dumps({"choices": [{"message": {"content": "Explication de test"}}]}).encode())
        with patch.dict(os.environ, OPENAI_API_KEY="simulation"), patch("backend.api.urlopen", return_value=reply) as send:
            status, result = call("/previsions/SERUM/explication", "POST", {}, token)
            self.assertEqual((status, result["explication"]), (200, "Explication de test"))
            payload = json.loads(send.call_args.args[0].data)
            facts = json.loads(payload["messages"][-1]["content"])
            self.assertEqual(set(facts), {"delai_jours", "stock_disponible", "stock_securite",
                             "demande_7_jours", "demande_delai", "a_commander"})

    def test_supplier_settings(self):
        path = "/produits/CREME/parametres"
        settings = {"delai_jours": 10, "stock_securite": 4}
        self.assertEqual(call(path, "PATCH", settings, self.tokens["client"])[0], 403)
        self.assertEqual(call(path, "PATCH", settings, self.tokens["responsable"])[0], 200)
        item = next(p for p in call("/produits")[1] if p["sku"] == "CREME")
        self.assertEqual((item["delai_jours"], item["stock_securite"]), (10, 4))

