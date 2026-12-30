import 'package:flutter/material.dart';

import '../api.dart';
import '../composants.dart';
import '../magasin.dart';
import '../outils.dart';
import '../theme.dart';
import 'panier.dart';
import 'produit.dart';
import 'scanner.dart';

class Catalogue extends StatefulWidget {
  const Catalogue({super.key});
  @override
  State<Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<Catalogue> {
  String recherche = '';

  void ouvrir(String sku) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => PageProduit(sku)));

  Future<void> scanner() async {
    final code = await scannerProduit(context);
    if (code == null || !mounted) return;
    if (AccesMagasin.of(context).produit(code) != null) {
      ouvrir(code);
    } else {
      annoncer(context, 'Produit inconnu : $code');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    return Stack(
      children: [
        const Positioned(top: 24, right: -48, child: Cercle(144)),
        Chargement(
          charger: m.chargerProduits,
          entete: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      m.connecte ? 'Hey, ${m.nom}' : 'Bienvenue',
                      style: Textes.corpsDoux,
                    ),
                  ),
                  if (!m.connecte || m.client)
                    Badge(
                      isLabelVisible: m.articlesPanier > 0,
                      label: Text('${m.articlesPanier}'),
                      backgroundColor: Couleurs.orange,
                      textColor: Couleurs.encre,
                      child: BoutonRond(
                        Icons.shopping_bag_outlined,
                        'Ouvrir le panier',
                        action: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PagePanier(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              const TitreMixte('Prends soin', 'de ta peau'),
              const SizedBox(height: 16),
              TextField(
                onChanged: (v) => setState(() => recherche = v),
                textInputAction: TextInputAction.search,
                style: Textes.corps,
                decoration: InputDecoration(
                  hintText: 'Rechercher un produit',
                  fillColor: Couleurs.blanc,
                  prefixIcon: const Icon(Icons.search, color: Couleurs.encre),
                  suffixIcon: IconButton(
                    tooltip: 'Scanner un produit',
                    onPressed: scanner,
                    icon: const Icon(
                      Icons.qr_code_scanner,
                      color: Couleurs.encre,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(99),
                    borderSide: const BorderSide(color: Couleurs.trait),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(99),
                    borderSide: const BorderSide(
                      color: Couleurs.encre,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          contenu: (context) {
            final trouves = filtrerProduits(m.produits, recherche);
            if (trouves.isEmpty) {
              return const [ListeVide(Icons.search_off, 'Aucun produit')];
            }
            return [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _colonne(trouves, 0)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 32),
                      child: _colonne(trouves, 1),
                    ),
                  ),
                ],
              ),
            ];
          },
        ),
      ],
    );
  }

  Widget _colonne(List<Json> produits, int reste) => Column(
    children: [
      for (var i = reste; i < produits.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _CarteProduit(
            produits[i],
            onTap: () => ouvrir(produits[i]['sku']),
          ),
        ),
    ],
  );
}

class _CarteProduit extends StatelessWidget {
  final Json produit;
  final VoidCallback onTap;
  const _CarteProduit(this.produit, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final sku = produit['sku'] as String;
    final rupture = produit['stock_disponible'] == 0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: rupture ? 0.65 : 1,
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: couleurProduit(sku),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: PhotoProduit(sku),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(produit['nom'], style: Textes.titre),
          const SizedBox(height: 4),
          Text(sku, style: Textes.code),
          const SizedBox(height: 4),
          Text(quantiteStock(produit), style: Textes.corps),
          const SizedBox(height: 4),
          Pastille.stock(
            produit['stock_disponible'] as int?,
            produit['stock_securite'] as int? ?? 0,
          ),
        ],
      ),
    );
  }
}
