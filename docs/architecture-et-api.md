# Architecture et contrat d’intégration

## Composants

```mermaid
flowchart TD
    Web["Web responsive"] --> API["API Starlette"]
    Flutter["Flutter Android"] --> API
    BI["Espace Streamlit"] --> API
    API --> DB["PostgreSQL"]
    API --> ML["pandas et Ridge"]
    ML --> DB
    API --> LLM["API LLM sur demande"]
```

Le backend appelle le module analytique avec une connexion de transaction. Comptes, sessions et ventes sont centralisés. L’accès visiteur est public. Les privilèges supplémentaires sont attribués côté serveur. Les sessions ont une durée de huit heures et sont révocables ; seule l’empreinte du jeton est stockée dans PostgreSQL. Les mots de passe utilisent un sel propre au compte et PBKDF2. Le Web envoie le jeton dans l’en-tête Authorization. La modification d’un rôle révoque les sessions du compte. SQL paramétré, validation serveur et réponses d’erreur JSON s’appliquent aux interfaces.

## Modèle de données

| Table ou vue | Objet et liens |
|---|---|
| products, stock_snapshots | Produit identifié par SKU ; relevé physique par produit et date ; délai fournisseur et réserve sur la fiche produit. |
| customer_orders, order_lines | Une commande porte l’identifiant client, la clé de requête et le statut. Une ligne réserve une quantité pour un SKU. La clé de requête est unique par client. |
| available_stock | Dernier relevé physique connu moins quantités des commandes confirmées. Stock inconnu si aucun relevé. |
| receipts | Mouvement fournisseur enregistré par compte et UUID. Le dernier stock physique est augmenté dans la même transaction. |
| stock_users, stock_sessions | Comptes, droits, empreintes des sessions et expiration. L’inscription publique crée des clients. |
| datasets, dataset_sales | Métadonnées et qualité de chaque import ; observations acceptées identifiées par dataset, SKU et jour. Les lignes refusées sont comptées par motif. |
| analyses | Résultats datés liés au dataset : paramètres Ridge, MAE, pics, prévisions et recommandations calculées avec le stock disponible au moment de l’analyse. |

Les références produit sont verrouillées dans un ordre stable avant toute réservation ou modification du stock. Le panier est atomique. Une expédition réduit le stock physique et libère la réservation ; une annulation libère uniquement la réservation. La réception est indépendante de la commande client.

## Routes REST

Les requêtes avec contenu utilisent `Content-Type: application/json`. Les routes privées utilisent `Authorization: Bearer <jeton>`. Les erreurs ont la forme `{"erreur":"message"}`.

| Méthode et route | Profil | Entrée ou résultat |
|---|---|---|
| GET /produits | Tous | Liste des SKU, noms, unités, stocks disponibles, délais et réserves. |
| PATCH /produits/{sku}/parametres | Responsable, admin | delai_jours entre 1 et 90, stock_securite entier positif ou nul. Prise en compte à la prochaine analyse. |
| POST /inscription | Visiteur | identifiant, nom, mot_de_passe. Retour 201 ; rôle client. |
| POST /connexion | Tous | identifiant, mot_de_passe. Retour token, identifiant, nom et role. |
| GET, PATCH /profil | Connecté | Lecture du profil ou modification du champ nom. |
| POST /deconnexion | Connecté | Révocation du jeton courant. |
| GET /utilisateurs ; PATCH /utilisateurs/{identifiant}/role | Admin | Comptes ; changement de role de l’autre compte. |
| POST /commandes | Client | Panier + Idempotency-Key UUID. 201 à la création, 200 au rejeu identique, 409 en cas de stock insuffisant ou de clé conflictuelle. |
| GET /commandes/miennes | Client | Commandes et lignes appartenant au compte. |
| GET /commandes ; PATCH /commandes/{id} | Responsable, admin | Liste globale ; statut expédiée ou annulée. |
| POST /receptions | Responsable, admin | sku, quantite positive, Idempotency-Key UUID. 201 ou 200 au rejeu. |
| GET, POST /datasets | Analyste, admin | Métadonnées ; import avec titre, description, categorie, source et csv (texte UTF-8). Limite : 2 Mo de CSV et 30 000 observations. |
| GET /datasets/{id} ; DELETE /datasets/{id} | Analyste/admin en lecture ; admin en suppression | Lignes validées ; suppression explicite du dataset et des analyses associées. |
| POST /datasets/{id}/analyser | Analyste, admin | Calcule et persiste une analyse ; renvoie l’identifiant et les produits. |
| GET /previsions | Analyste, responsable, admin | Dernière analyse publiée, datée ; 404 s’il n’en existe aucune. |
| POST /previsions/{sku}/explication | Analyste, responsable, admin | Explication basée sur les chiffres de la dernière analyse. 503 si la clé est absente, 502 si le fournisseur échoue. |

Un achat de deux sérums utilise `{"lignes":[{"sku":"SERUM","quantite":2}]}`. En réponse, le client reçoit par exemple `{"id":12,"statut":"confirmée"}`. Une resoumission après coupure réseau conserve la clé de requête. Un nouveau panier utilise une nouvelle clé. L’API renvoie 401 pour une session absente ou expirée et 403 pour des droits insuffisants.

## Analyses et limites

La qualité est le pourcentage de lignes sources acceptées. L’unicité du couple produit-jour, les champs requis, les types, le catalogue et les dates sont contrôlés. Le classement, les histogrammes, les parts et les tendances s’adaptent aux filtres du Web.

Le modèle exploite uniquement les journées observées où l’article était disponible. Les sept derniers jours terminés sont réservés au test ; au moins cinq observations y sont requises, ainsi que cinq jours dans la semaine de référence et 21 observations antérieures couvrant les sept jours de semaine. La MAE moyenne les erreurs absolues par jour de test. Les expéditions postérieures à la dernière journée importée d’une référence enrichissent l’historique ; les jours manquants restent inconnus. Une alerte de pic compare la quantité au niveau moyen des 28 observations précédentes augmenté de trois écarts-types (minimum 14 observations).

La demande cumulée est arrondie à l’unité supérieure. La quantité conseillée est le maximum entre zéro et la demande sur le délai fournisseur augmentée de la réserve et diminuée du stock disponible. Les commandes fournisseurs en transit et les promotions futures ne sont pas modélisées. Les résultats publiés sont des instantanés : relancer l’analyse après un changement de stock. Les graphiques de distribution et les coefficients de démonstration sont issus de données synthétiques. Les indicateurs géographiques sont hors sujet pour ce dépôt unique. Une validation sur des ventes réelles et plusieurs fenêtres temporelles reste nécessaire avant un usage métier.

