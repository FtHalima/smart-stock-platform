import 'package:flutter/material.dart';

import '../composants.dart';
import '../magasin.dart';
import '../outils.dart';
import '../theme.dart';
import 'confirmation.dart';

class PageProduit extends StatefulWidget {
  final String sku;
  const PageProduit(this.sku, {super.key});
  @override
  State<PageProduit> createState() => _PageProduitState();
}

class _PageProduitState extends State<PageProduit> {
  int quantite = 1;

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    final p = m.produit(widget.sku);
    if (p == null) {
      return const Scaffold(
        body: Center(child: ListeVide(Icons.search_off, 'Produit introuvable')),
      );
    }
    final stock = m.stock(widget.sku);
    final dejaPris = m.panier[widget.sku] ?? 0;
    final n = stock == 0 ? 1 : quantite.clamp(1, stock);
    final nom = p['nom'] as String;
    final coupe = nom.indexOf(' ');
    final fond = couleurProduit(widget.sku);

    return Scaffold(
      backgroundColor: fond,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        BoutonRond(
                          Icons.arrow_back,
                          'Retour au catalogue',
                          action: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            m.connecte && !m.client ? 'Produit' : 'Commander',
                            style: Textes.moyen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: 224,
                      height: 224,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Couleurs.blanc.withValues(alpha: 0.6),
                      ),
                      child: PhotoProduit(widget.sku),
                    ),
                  ],
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                decoration: const BoxDecoration(
                  color: Couleurs.blanc,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TitreMixte(
                            coupe < 0 ? '' : nom.substring(0, coupe),
                            coupe < 0 ? nom : nom.substring(coupe + 1),
                            style: Textes.grand,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Pastille.stock(
                          p['stock_disponible'] as int?,
                          p['stock_securite'] as int? ?? 0,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(widget.sku, style: Textes.code),
                    const SizedBox(height: 16),
                    Text(quantiteStock(p), style: Textes.corpsDoux),
                    const SizedBox(height: 16),
                    if (m.connecte && !m.client)
                      Text(
                        'La commande est réservée aux comptes clients.',
                        style: Textes.corps,
                      )
                    else if (stock == 0)
                      const BoutonAction('Produit en rupture', action: null)
                    else ...[
                      const Divider(color: Couleurs.trait),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('Quantité', style: Textes.bouton),
                            ),
                            ChoixQuantite(
                              valeur: n,
                              maximum: stock,
                              onChange: (v) => setState(() => quantite = v),
                            ),
                          ],
                        ),
                      ),
                      const Divider(color: Couleurs.trait),
                      const SizedBox(height: 16),
                      if (!m.connecte)
                        BoutonAction(
                          'Se connecter pour commander',
                          action: () async => m.demanderConnexion(),
                        )
                      else ...[
                        BoutonAction(
                          'Commander',
                          action: () =>
                              passerCommande(context, m, {widget.sku: n}),
                        ),
                        const SizedBox(height: 12),
                        BoutonAction(
                          dejaPris == 0
                              ? 'Ajouter au panier'
                              : 'Ajouter au panier ($dejaPris déjà pris)',
                          icone: Icons.shopping_bag_outlined,
                          style: StyleBouton.contour,
                          action: dejaPris >= stock
                              ? null
                              : () async {
                                  m.changerPanier(widget.sku, dejaPris + n);
                                  annoncer(context, 'Panier mis à jour');
                                },
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Envoie la commande, puis remplace la page par la confirmation.
Future<void> passerCommande(
  BuildContext context,
  Magasin m,
  Map<String, int> articles, {
  bool depuisPanier = false,
}) async {
  final copie = Map.of(articles);
  final resume = [
    for (final a in copie.entries)
      '${m.produit(a.key)?['nom'] ?? a.key} × ${a.value}',
  ];
  final numero = await m.commander(copie);
  if (depuisPanier) m.viderPanier();
  if (!context.mounted) return;
  Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(
      builder: (_) => CommandeConfirmee(numero: numero, resume: resume),
    ),
  );
}
