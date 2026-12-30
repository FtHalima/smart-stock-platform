import 'package:flutter/material.dart';

import '../api.dart';
import '../composants.dart';
import '../magasin.dart';
import '../outils.dart';
import '../theme.dart';

/// Même écran, ouvert depuis la confirmation avec un bouton de retour.
class PageMesCommandes extends StatelessWidget {
  const PageMesCommandes({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: BoutonRond(
              Icons.arrow_back,
              'Retour',
              action: () => Navigator.of(context).pop(),
            ),
          ),
          const Expanded(child: MesCommandes()),
        ],
      ),
    ),
  );
}

class MesCommandes extends StatelessWidget {
  const MesCommandes({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    String nom(String sku) => m.produit(sku)?['nom'] ?? sku;
    return Chargement(
      charger: m.chargerCommandes,
      entete: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TitreMixte('Mes', 'commandes'),
          const SizedBox(height: 4),
          Text('Suivi de vos commandes récentes', style: Textes.corpsDoux),
        ],
      ),
      contenu: (context) {
        if (m.commandes.isEmpty) {
          return const [
            ListeVide(Icons.receipt_long, 'Aucune commande pour le moment'),
          ];
        }
        final s = StatistiquesAchat.depuis(m.commandes);
        return [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Tuile('Commandes', '${s.commandes}', Couleurs.lime),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Tuile('Articles', '${s.articles}', Couleurs.beurre),
                ),
              ],
            ),
          ),
          if (s.prefere != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Couleurs.lilas,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Capsule(s.prefere!, largeur: 40, hauteur: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Votre produit le plus commandé',
                          style: Textes.petit,
                        ),
                        Text(nom(s.prefere!), style: Textes.titre),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          for (final c in m.commandes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _CarteCommande(c, nom),
            ),
        ];
      },
    );
  }
}

class Tuile extends StatelessWidget {
  final String titre, valeur;
  final Color fond;
  const Tuile(this.titre, this.valeur, this.fond, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: fond,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(titre, style: Textes.petit),
        const SizedBox(height: 4),
        Text(valeur, style: Textes.grand),
      ],
    ),
  );
}

class _CarteCommande extends StatelessWidget {
  final Json commande;
  final String Function(String) nom;
  const _CarteCommande(this.commande, this.nom);

  @override
  Widget build(BuildContext context) {
    final lignes = (commande['lignes'] as List).cast<Json>();
    return Carte(
      marge: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Capsule(lignes.first['sku']),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Commande n° ${commande['id']}', style: Textes.titre),
                    Text(
                      dateFrancaise(commande['date']),
                      style: Textes.corpsDoux,
                    ),
                    const SizedBox(height: 4),
                    Pastille.commande(commande['statut']),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Couleurs.trait),
          for (final l in lignes)
            Text('${nom(l['sku'])} × ${l['quantite']}', style: Textes.corps),
        ],
      ),
    );
  }
}
