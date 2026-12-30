import 'package:flutter_test/flutter_test.dart';
import 'package:stock_cosmetiques/outils.dart';

void main() {
  test('les statistiques ignorent les commandes annulées', () {
    final s = StatistiquesAchat.depuis([
      {
        'statut': 'confirmée',
        'lignes': [
          {'sku': 'SERUM', 'quantite': 2},
          {'sku': 'CREME', 'quantite': 1},
        ],
      },
      {
        'statut': 'annulée',
        'lignes': [
          {'sku': 'CREME', 'quantite': 9},
        ],
      },
    ]);
    expect(s.commandes, 1);
    expect(s.articles, 3);
    expect(s.prefere, 'SERUM');
  });

  test('sans commande, aucun produit préféré', () {
    expect(StatistiquesAchat.depuis([]).prefere, isNull);
  });

  test('la date de l’API est affichée en français', () {
    expect(dateFrancaise('2026-12-29 12:46:52.826905+00'), '29 décembre 2026');
    expect(dateFrancaise('2026-12-01'), '1 décembre 2026');
  });

  test('la recherche ignore les accents et accepte la référence', () {
    final produits = [
      {'nom': 'Crème hydratante', 'sku': 'CREME'},
      {'nom': 'Sérum vitamine C', 'sku': 'SERUM'},
    ];
    expect(filtrerProduits(produits, 'hydra').single['sku'], 'CREME');
    expect(filtrerProduits(produits, ' serum ').single['sku'], 'SERUM');
    expect(filtrerProduits(produits, '').length, 2);
    expect(filtrerProduits(produits, 'savon'), isEmpty);
  });

  test('le stock est accordé et le stock inconnu est signalé', () {
    expect(
      quantiteStock({'stock_disponible': 5, 'unite': 'flacon'}),
      '5 flacons',
    );
    expect(quantiteStock({'stock_disponible': 1, 'unite': 'pot'}), '1 pot');
    expect(
      quantiteStock({'stock_disponible': null, 'unite': 'pot'}),
      'Stock à vérifier',
    );
  });
}
