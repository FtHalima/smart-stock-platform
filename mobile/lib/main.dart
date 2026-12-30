import 'package:flutter/material.dart';

import 'api.dart';
import 'composants.dart';
import 'ecrans/alertes.dart';
import 'ecrans/catalogue.dart';
import 'ecrans/commandes.dart';
import 'ecrans/compte.dart';
import 'ecrans/connexion.dart';
import 'ecrans/reception.dart';
import 'magasin.dart';
import 'session.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final magasin = Magasin(
    StockApi(
      const String.fromEnvironment(
        'API_URL',
        defaultValue: 'http://10.0.2.2:8000',
      ),
    ),
    SessionStore(),
  );
  runApp(StockCosmetiques(magasin));
}

class StockCosmetiques extends StatefulWidget {
  final Magasin magasin;
  const StockCosmetiques(this.magasin, {super.key});
  @override
  State<StockCosmetiques> createState() => _StockCosmetiquesState();
}

class _StockCosmetiquesState extends State<StockCosmetiques> {
  final navigateur = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.magasin.surDeconnexion = () =>
        navigateur.currentState?.popUntil((page) => page.isFirst);
    widget.magasin.demarrer();
  }

  @override
  void dispose() {
    widget.magasin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AccesMagasin(
    magasin: widget.magasin,
    child: MaterialApp(
      title: 'StockCosmétiques',
      debugShowCheckedModeBanner: false,
      theme: themeApp,
      navigatorKey: navigateur,
      home: const Accueil(),
    ),
  );
}

class Accueil extends StatelessWidget {
  const Accueil({super.key});
  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    if (m.demarrage) {
      return const Scaffold(
        backgroundColor: Couleurs.lime,
        body: Center(child: Logo(taille: 96)),
      );
    }
    if (!m.connecte && !m.visiteur) return const Connexion();
    // La clé recrée les onglets quand le profil change.
    return Onglets(key: ValueKey('${m.identifiant}/${m.role}'));
  }
}

typedef _Onglet = ({String nom, IconData icone, Widget page});

class Onglets extends StatefulWidget {
  const Onglets({super.key});
  @override
  State<Onglets> createState() => _OngletsState();
}

class _OngletsState extends State<Onglets> {
  int actif = 0;

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    final onglets = <_Onglet>[
      (nom: 'Catalogue', icone: Icons.storefront, page: const Catalogue()),
      if (m.client)
        (
          nom: 'Commandes',
          icone: Icons.receipt_long,
          page: const MesCommandes(),
        ),
      if (m.depot)
        (nom: 'Réception', icone: Icons.inventory_2, page: const Reception()),
      if (m.lecteurPrevisions)
        (
          nom: 'Alertes',
          icone: Icons.notifications_active,
          page: const Alertes(),
        ),
      (nom: 'Compte', icone: Icons.person, page: const Compte()),
    ];
    return Scaffold(
      extendBody: true,
      body: SafeArea(bottom: false, child: onglets[actif].page),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: Couleurs.encre,
            borderRadius: BorderRadius.circular(40),
          ),
          child: Row(
            children: [
              for (final (i, o) in onglets.indexed)
                Expanded(
                  child: _BoutonOnglet(
                    nom: o.nom,
                    icone: o.icone,
                    actif: i == actif,
                    onTap: () => setState(() => actif = i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoutonOnglet extends StatelessWidget {
  final String nom;
  final IconData icone;
  final bool actif;
  final VoidCallback onTap;
  const _BoutonOnglet({
    required this.nom,
    required this.icone,
    required this.actif,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: actif,
    child: InkResponse(
      onTap: onTap,
      radius: 40,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: actif ? Couleurs.lime : Couleurs.encre,
            ),
            child: Icon(
              icone,
              size: 22,
              color: actif ? Couleurs.encre : Couleurs.blanc,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              nom,
              style: Textes.petit.copyWith(color: Couleurs.blanc),
            ),
          ),
        ],
      ),
    ),
  );
}
