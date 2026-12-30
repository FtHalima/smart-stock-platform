# StockCosmétiques

Plateforme de vente de cosmétiques, de suivi d’un dépôt et de prévision des ruptures à sept jours. Le Web, l’espace BI et l’application Flutter utilisent la même API Starlette. PostgreSQL stocke les comptes, réservations, réceptions, jeux de données et analyses.

## Démarrage sous Windows

Depuis la racine du dépôt, utiliser Python 3.12 et une base PostgreSQL 17 (par exemple la base existante `smart_stock`). Les scripts n’initialisent aucun compte avec un mot de passe prédéfini.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r analytics_ui/requirements.txt
$env:PGHOST = "localhost"
$env:PGPORT = "5432"
$env:PGDATABASE = "smart_stock"
$env:PGUSER = "postgres"
$credential = Get-Credential -UserName $env:PGUSER -Message "Connexion locale à PostgreSQL"
$env:PGPASSWORD = $credential.GetNetworkCredential().Password
.\.venv\Scripts\python.exe -m backend.manage init
.\.venv\Scripts\python.exe -m backend.manage compte halima admin
.\.venv\Scripts\python.exe -m backend.manage compte depot responsable
.\.venv\Scripts\python.exe -m backend.manage demo halima
.\.venv\Scripts\python.exe -m uvicorn backend.app:app --host 127.0.0.1 --port 8000
```

Créer chaque compte une seule fois. Le schéma est réapplicable sur la première version du dépôt. La démo conserve les stocks déjà saisis et crée un historique synthétique récent de 90 jours pour deux références, puis publie une analyse. Créer un compte client par inscription sur le Web ou le mobile. Une fois connecté en administrateur, attribuer le rôle analyste à un autre compte dans **Utilisateurs**. Pour une installation partagée, utiliser un compte PostgreSQL dédié.

Ouvrir **http://127.0.0.1:8000/**. Les routes Web Catalogue, Données, Prévisions, Dépôt, Profil et Utilisateurs sont accessibles suivant le rôle. L’onglet Dépôt permet de réceptionner, expédier ou annuler. Dans un deuxième terminal, lancer l’espace analyste Streamlit :

```powershell
.\.venv\Scripts\python.exe -m streamlit run analytics_ui/dashboard.py
```

Streamlit utilise l’API sur le port 8000. Pour changer son adresse, définir `STOCK_API_URL`. Pour les explications en langage naturel, définir `OPENAI_API_KEY` dans le processus du backend avant le lancement. `OPENAI_MODEL` permet de choisir le modèle (par défaut `gpt-4o-mini`). Les calculs et les graphiques fonctionnent localement. Une explication transmet seulement les indicateurs numériques.

## Application Android pour la coéquipière

Prérequis : Flutter stable (sources préparées avec 3.50.4), chaîne Android, émulateur ou téléphone en mode développement. Sur le poste connecté à Internet, terminer le premier téléchargement des composants Flutter et Android.

```powershell
cd mobile
flutter doctor
flutter pub get
flutter devices
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```

Sur l’émulateur Android standard, 10.0.2.2 désigne l’hôte. Sur téléphone physique, lancer le backend avec `--host 0.0.0.0` sur le réseau de démonstration et passer l’adresse LAN du PC à `API_URL`. HTTP local est prévu pour la version Android de débogage ; utiliser HTTPS pour une distribution. L’application conserve le jeton de session en mémoire. Un client consulte ses propres commandes et réserve des articles. Un responsable consulte les dernières prévisions publiées et saisit les réceptions au dépôt. Le bouton Actualiser recharge les données du serveur.

## Démonstration et recette

1. Ouvrir le catalogue comme visiteur. Vérifier le stock initial du sérum. Sur une base neuve, il est de cinq flacons.
2. S’inscrire comme client sur le mobile. Commander deux sérums. Actualiser le Web : trois sont disponibles. Vérifier le refus d’une commande de quatre.
3. Ouvrir le compte responsable. Enregistrer six flacons reçus : le stock disponible passe à neuf. Expédier la commande depuis le Web : les deux flacons quittent le dépôt et la réservation est libérée, le disponible reste à neuf.
4. Dans Données, sélectionner le dataset de démonstration ou importer un CSV puis filtrer par référence et date. Consulter qualité, distribution, évolution et statistiques.
5. Calculer une analyse, consulter les deux horizons, les pics et la MAE. Ouvrir Alertes sur le mobile responsable et vérifier la date de la dernière analyse.

## Données et modèle livrés

- `data/ventes_demo.csv` : 180 observations synthétiques datées, reproductibles, colonnes `sku,day,sold,was_available`. Le script de démo génère les mêmes motifs sur une fenêtre récente. Un produit inconnu ou une ligne invalide est signalé à l’import.
- `notebooks/ventes_et_previsions.ipynb` : exploration, comparaison chronologique et exemple de commande avec résultats exécutés. Ouvrir dans VS Code/Jupyter avec un kernel contenant les dépendances backend.
- `data/modeles_demo.json` : coefficients entraînés, ordonnée à l’origine, prévisions et mesures de test par référence.
- `docs/architecture-et-api.md` : contrats HTTP, modèle logique et limites.
- `docs/Cahier_des_charges_StockCosmetiques.docx` : spécification du binôme.

## Tests

Sur une base de test où le compte peut créer un schéma, renseigner `STOCK_TEST_DATABASE_URL` (ou une chaîne libpq telle que `dbname=stock_test` si les variables PG sont configurées). Les tests créent puis suppriment leur propre schéma.

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

Pour le travail en binôme, attribuer les tickets mobile à la coéquipière, les tickets API et Data à Halima, travailler sur des branches et valider la recette avant fusion. Les identifiants, environnements locaux et données de comptes ne sont pas suivis dans Git.
