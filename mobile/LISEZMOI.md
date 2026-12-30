# StockCosmétiques, application mobile

## Lancer

Backend démarré sur le port 8000, puis dans ce dossier :

    flutter pub get
    flutter analyze
    flutter test
    flutter run --dart-define=API_URL=http://10.0.2.2:8000

Téléphone en USB : lancer `adb reverse tcp:8000 tcp:8000`, puis utiliser
`API_URL=http://127.0.0.1:8000`.

## Organisation

- `lib/theme.dart` : couleurs et textes du design
- `lib/composants.dart` : logo, boutons, pastilles, photos, chargement
- `lib/api.dart` : appels HTTP
- `lib/session.dart` : jeton dans le stockage sécurisé
- `lib/magasin.dart` : état partagé (session, catalogue, panier, commandes)
- `lib/outils.dart` : statistiques, dates, recherche
- `lib/ecrans/` : un fichier par écran
- `test/` : tests des appels API et des calculs

## Ajouter un produit

L'API ne fournit pas d'image. Placer la photo dans `assets/images/`, puis
ajouter le SKU dans `_photos` (`lib/composants.dart`). Sans photo, le logo
s'affiche. Le QR code d'un produit contient seulement son SKU.

## Limites

Android uniquement. HTTP réservé au mode debug. Prévisions calculées au moment
de la dernière analyse. Pas d'annulation de commande par le client.

Polices Instrument Sans et Source Code Pro, licence SIL OFL 1.1.
