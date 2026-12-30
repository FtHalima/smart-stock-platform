import 'package:flutter/material.dart';

import '../api.dart';
import '../composants.dart';
import '../magasin.dart';
import '../outils.dart';
import '../theme.dart';
import 'commandes.dart' show Tuile;

class Alertes extends StatelessWidget {
  const Alertes({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    final n = m.produitsARisque;
    return Chargement(
      charger: m.chargerPrevisions,
      entete: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TitreMixte(
            'à risque',
            n > 1 ? '$n produits' : '$n produit',
            fortEnPremier: true,
          ),
          if (m.dateAnalyse.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Analyse du ${dateFrancaise(m.dateAnalyse)}',
              style: Textes.corpsDoux,
            ),
          ],
        ],
      ),
      contenu: (context) => m.previsions.isEmpty
          ? const [
              ListeVide(
                Icons.analytics,
                'Aucune analyse publiée. Un analyste doit en lancer une.',
              ),
            ]
          : [
              for (final p in m.previsions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: CarteAlerte(p),
                ),
            ],
    );
  }
}

class CarteAlerte extends StatefulWidget {
  final Json produit;
  const CarteAlerte(this.produit, {super.key});
  @override
  State<CarteAlerte> createState() => _CarteAlerteState();
}

class _CarteAlerteState extends State<CarteAlerte> {
  String? explication;

  @override
  Widget build(BuildContext context) {
    final p = widget.produit;
    final modele = p['modele'] as Json?;
    final stock = p['stock_disponible'] as int?;
    final rupture = stock == 0;
    final risque = p['risque_7_jours'] == true;
    return Carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p['nom'], style: Textes.titre.copyWith(fontSize: 20)),
          Text(p['sku'], style: Textes.code),
          const SizedBox(height: 8),
          if (stock == null)
            const Pastille('Stock à vérifier', Icons.help, Couleurs.ciel)
          else if (rupture)
            const Pastille('En rupture', Icons.cancel, Couleurs.peche)
          else if (risque)
            const Pastille('Stock faible', Icons.warning, Couleurs.beurre)
          else if (modele != null)
            const Pastille(
              'Stock suffisant',
              Icons.check_circle,
              Couleurs.sauge,
            ),
          const SizedBox(height: 16),
          if (modele == null)
            Text(
              'Historique insuffisant pour prévoir la demande.',
              style: Textes.corps,
            )
          else ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Tuile(
                      'Stock',
                      '${stock ?? '?'}',
                      rupture ? Couleurs.peche : Couleurs.beurre,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tuile(
                      'Demande 7 j',
                      '${p['demande_7_jours']}',
                      Couleurs.beige,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tuile(
                      'À commander',
                      '${p['a_commander'] ?? '?'}',
                      Couleurs.lilas,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('Prévision de demande sur 7 jours', style: Textes.etiquette),
            const SizedBox(height: 8),
            BarresPrevision([
              for (final v in (modele['journalier'] as List).take(7))
                (v as num).toDouble(),
            ]),
            const SizedBox(height: 8),
            Text(
              'Erreur moyenne du modèle : ${modele['mae']} par jour',
              style: Textes.petit.copyWith(color: Couleurs.encreDouce),
            ),
            if (explication != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Couleurs.ciel,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(explication!, style: Textes.corps),
              ),
            ],
            const SizedBox(height: 16),
            BoutonAction(
              'Expliquer cette prévision',
              icone: Icons.analytics,
              style: StyleBouton.contour,
              action: () async {
                final texte = await AccesMagasin.of(
                  context,
                ).expliquer(p['sku']);
                if (mounted) setState(() => explication = texte);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class BarresPrevision extends StatelessWidget {
  final List<double> valeurs;
  const BarresPrevision(this.valeurs, {super.key});
  static const _couleurs = [
    Couleurs.sauge,
    Couleurs.beurre,
    Couleurs.lime,
    Couleurs.ciel,
    Couleurs.lilas,
    Couleurs.peche,
    Couleurs.sauge,
  ];

  @override
  Widget build(BuildContext context) {
    final haut = valeurs.fold<double>(1, (a, b) => b > a ? b : a);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Couleurs.beige,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, v) in valeurs.indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      child: Text(
                        v.toStringAsFixed(1).replaceAll('.', ','),
                        style: Textes.petit,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: 64 * v / haut,
                      decoration: BoxDecoration(
                        color: _couleurs[i % _couleurs.length],
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(child: Text('J${i + 1}', style: Textes.petit)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
