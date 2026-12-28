import hashlib
import hmac
import os
import secrets
from uuid import UUID

import psycopg
from psycopg.rows import dict_row


def database():
    return psycopg.connect(os.getenv("STOCK_DATABASE_URL", ""), row_factory=dict_row, connect_timeout=5)


class Problem(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def string(data, field, maximum=200):
    value = data.get(field)
    if not isinstance(value, str) or not value.strip() or len(value) > maximum or "\x00" in value:
        raise Problem(422, f"Champ invalide : {field}.")
    return value.strip()


def quantity(data, field="quantite", minimum=1):
    value = data.get(field)
    if type(value) is not int or not minimum <= value <= 2_147_483_647:
        raise Problem(422, f"Entier invalide : {field}.")
    return value


def request_key(request):
    try:
        return UUID(request.headers.get("Idempotency-Key", ""))
    except ValueError:
        raise Problem(422, "Idempotency-Key doit être un UUID.") from None


def credentials(password, salt=None):
    if not isinstance(password, str) or not 8 <= len(password) <= 256:
        raise Problem(422, "Le mot de passe doit comporter entre 8 et 256 caractères.")
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), 600_000)
    return salt, digest.hex()


def register(conn, payload, role="client"):
    login = string(payload, "identifiant", 80).lower()
    name = string(payload, "nom", 100)
    salt, digest = credentials(payload.get("mot_de_passe"))
    row = conn.execute("""
        INSERT INTO stock_users(login, display_name, role, salt, digest) VALUES (%s,%s,%s,%s,%s)
        ON CONFLICT DO NOTHING RETURNING login
    """, (login, name, role, salt, digest)).fetchone()
    if not row:
        raise Problem(409, "Identifiant déjà utilisé.")
    return {"identifiant": login, "nom": name, "role": role}


def login(conn, payload):
    name = string(payload, "identifiant", 80).lower()
    user = conn.execute("SELECT * FROM stock_users WHERE login=%s", (name,)).fetchone()
    _, digest = credentials(payload.get("mot_de_passe"), user["salt"] if user else "00"*16)
    if not user or not hmac.compare_digest(digest, user["digest"]):
        raise Problem(401, "Identifiant ou mot de passe incorrect.")
    token = secrets.token_urlsafe(32)
    conn.execute("INSERT INTO stock_sessions(token_hash,login) VALUES (%s,%s)", (token_hash(token), name))
    return {"token": token, "identifiant": name, "nom": user["display_name"], "role": user["role"]}


def token_hash(token):
    return hashlib.sha256(token.encode()).hexdigest()


def authorize(conn, request, roles):
    header = request.headers.get("Authorization", "")
    token = header.removeprefix("Bearer ") if header.startswith("Bearer ") else ""
    user = conn.execute("""
        SELECT u.login, u.role, u.display_name FROM stock_sessions s JOIN stock_users u USING(login)
        WHERE s.token_hash=%s AND s.expires_at>now()
    """, (token_hash(token),)).fetchone()
    if not user:
        raise Problem(401, "Connexion requise.")
    if roles and user["role"] not in roles:
        raise Problem(403, "Accès refusé pour ce profil.")
    return user

