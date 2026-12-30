import 'package:flutter/material.dart';

import '../composants.dart';
import '../magasin.dart';
import '../theme.dart';

const _roles = {
  'client': 'Client',
  'responsable': 'Responsable',
  'analyste': 'Analyste',
  'admin': 'Administrateur',
};

class Compte extends StatefulWidget {
  const Compte({super.key});
  @override
  State<Compte> createState() => _CompteState();
}

class _CompteState extends State<Compte> {
  final nom = TextEditingController();
  bool pret = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!pret) nom.text = AccesMagasin.of(context).nom;
    pret = true;
  }

  @override
  void dispose() {
    nom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 140),
      children: [
        const TitreMixte('Mon', 'compte'),
        const SizedBox(height: 4),
        Text('Informations personnelles et session', style: Textes.corpsDoux),
        const SizedBox(height: 16),
        if (!m.connecte)
          Carte(
            child: Column(
              children: [
                Text(
                  'Connectez-vous pour commander et suivre vos achats.',
                  textAlign: TextAlign.center,
                  style: Textes.corps,
                ),
                const SizedBox(height: 16),
                BoutonAction(
                  'Se connecter',
                  action: () async => m.demanderConnexion(),
                ),
              ],
            ),
          )
        else ...[
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Couleurs.lilas,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Stack(
              children: [
                const Positioned(top: -24, right: -24, child: Cercle(96)),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: Couleurs.encre,
                        child: Text(
                          m.nom.isEmpty
                              ? '?'
                              : m.nom.characters.first.toUpperCase(),
                          style: Textes.grand.copyWith(color: Couleurs.blanc),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.nom, style: Textes.moyen),
                            Text(m.identifiant, style: Textes.code),
                            const SizedBox(height: 8),
                            Pastille(
                              _roles[m.role] ?? m.role,
                              Icons.badge,
                              Couleurs.blanc,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Carte(
            child: Column(
              children: [
                Champ('Nom affiché', nom),
                const SizedBox(height: 16),
                BoutonAction(
                  'Enregistrer',
                  action: () async {
                    await m.renommer(nom.text);
                    if (context.mounted) annoncer(context, 'Nom enregistré');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          BoutonAction(
            'Se déconnecter',
            icone: Icons.logout,
            style: StyleBouton.peche,
            action: m.deconnecter,
          ),
        ],
      ],
    );
  }
}
