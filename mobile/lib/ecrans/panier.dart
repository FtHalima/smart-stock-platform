import 'package:flutter/material.dart';

import '../composants.dart';
import '../magasin.dart';
import '../theme.dart';
import 'produit.dart';

class PagePanier extends StatelessWidget {
  const PagePanier({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: BoutonRond(
                Icons.arrow_back,
                'Retour',
                action: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(height: 16),
            const TitreMixte('Mon', 'panier'),
            const SizedBox(height: 16),
            if (m.panier.isEmpty)
              const ListeVide(Icons.shopping_bag_outlined, 'Panier vide')
            else ...[
              for (final a in m.panier.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Carte(
                    marge: 16,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Capsule(a.key),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.produit(a.key)?['nom'] ?? a.key,
                                    style: Textes.titre,
                                  ),
                                  Text(a.key, style: Textes.code),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Retirer du panier',
                              onPressed: () => m.changerPanier(a.key, 0),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ChoixQuantite(
                            valeur: a.value,
                            maximum: m.stock(a.key),
                            onChange: (v) => m.changerPanier(a.key, v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              BoutonAction(
                'Commander ${m.articlesPanier} article'
                '${m.articlesPanier > 1 ? 's' : ''}',
                action: () =>
                    passerCommande(context, m, m.panier, depuisPanier: true),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
