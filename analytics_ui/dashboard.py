"""Espace BI Streamlit utilisant la même API que le mobile."""
import os
from urllib.parse import quote

import pandas as pd
import requests
import streamlit as st

BASE = os.getenv("STOCK_API_URL", "http://127.0.0.1:8000").rstrip("/")
st.set_page_config(page_title="Analyse des stocks", layout="wide")


def request(method, path, payload=None):
    token = st.session_state.get("token")
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    try:
        response = requests.request(method, BASE + path, headers=headers, json=payload, timeout=35)
        data = response.json()
        if not response.ok:
            if response.status_code == 401:
                st.session_state.pop("token", None)
            st.error(data.get("erreur", "Requête refusée."))
            st.stop()
        return data
    except (requests.RequestException, ValueError):
        st.error("L’API est indisponible. Vérifiez son adresse et son lancement.")
        st.stop()


st.title("Analyse des stocks")
if "token" not in st.session_state:
    with st.form("login"):
        login = st.text_input("Identifiant")
        password = st.text_input("Mot de passe", type="password")
        if st.form_submit_button("Se connecter"):
            result = request("POST", "/connexion", {"identifiant": login, "mot_de_passe": password})
            st.session_state.token = result["token"]
            st.rerun()
    st.stop()

if st.sidebar.button("Déconnexion"):
    request("POST", "/deconnexion", {})
    st.session_state.clear()
    st.rerun()

sets = request("GET", "/datasets")
if not sets:
    st.info("Importez un dataset depuis l’espace Web ou lancez la démonstration.")
    st.stop()
selected = st.selectbox("Jeu de données", sets, format_func=lambda d: d["titre"])
rows = pd.DataFrame(request("GET", f"/datasets/{selected['id']}"))
skus = sorted(rows.sku.unique())
filtered = rows[rows.sku.isin(st.multiselect("Produits", skus, default=skus))]
units, quality, count = st.columns(3)
units.metric("Unités vendues", int(filtered.sold.sum()))
quality.metric("Qualité de l’import", f"{selected['qualite']:.1f} %")
count.metric("Observations sélectionnées", len(filtered))
if not filtered.empty:
    st.line_chart(filtered.groupby(["day", "sku"]).sold.sum().unstack())
    st.bar_chart(filtered.groupby("sku").sold.sum())
    st.dataframe(filtered, hide_index=True)
if st.button("Évaluer et publier les prévisions"):
    result = request("POST", f"/datasets/{selected['id']}/analyser", {})
    st.success(f"Analyse n° {result['id']} publiée.")
if st.checkbox("Afficher la dernière analyse publiée"):
    result = request("GET", "/previsions")
    st.caption(f"Dataset n° {result['dataset_id']} · {result['date']}")
    for item in result["produits"]:
        with st.expander(item["nom"]):
            if not item["modele"]:
                st.info("Historique récent insuffisant.")
                continue
            st.write("Demande à sept jours", item["demande_7_jours"])
            st.write("Demande pendant le délai fournisseur", item["demande_delai"])
            st.write("Quantité à commander", item["a_commander"])
            st.write("MAE du modèle", item["modele"]["mae"])
            if st.button("Expliquer l’alerte", key=item["sku"]):
                explanation = request("POST", "/previsions/" + quote(item["sku"], safe="") + "/explication", {})
                st.write(explanation["explication"])

