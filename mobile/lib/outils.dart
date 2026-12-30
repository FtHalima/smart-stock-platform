import 'api.dart';

/// Statistiques d'achat du client, calculées sur ses propres commandes.
/// Les commandes annulées ne comptent pas.
class StatistiquesAchat {
  final int commandes, articles;
  final String? prefere;
  const StatistiquesAchat(this.commandes, this.articles, this.prefere);

  factory StatistiquesAchat.depuis(List<Json> liste) {
    final parProduit = <String, int>{};
    var nombre = 0;
    for (final c in liste) {
      if (c['statut'] == 'annulée') continue;
      nombre++;
      for (final l in c['lignes'] as List) {
        final sku = l['sku'] as String;
        parProduit[sku] = (parProduit[sku] ?? 0) + (l['quantite'] as int);
      }
    }
    String? prefere;
    for (final sku in parProduit.keys) {
      if (prefere == null || parProduit[sku]! > parProduit[prefere]!) {
        prefere = sku;
      }
    }
    return StatistiquesAchat(
      nombre,
      parProduit.values.fold(0, (a, b) => a + b),
      prefere,
    );
  }
}

const _mois = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
  'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

/// « 2026-12-29 16:46:52+00 » devient « 29 décembre 2026 ».
String dateFrancaise(String texte) {
  final d = DateTime.tryParse(texte)?.toLocal();
  return d == null ? texte : '${d.day} ${_mois[d.month - 1]} ${d.year}';
}

String _simplifier(String texte) {
  const avec = 'àâäéèêëîïôöùûüç', sans = 'aaaeeeeiioouuuc';
  return texte.toLowerCase().split('').map((c) {
    final i = avec.indexOf(c);
    return i < 0 ? c : sans[i];
  }).join();
}

/// « creme » trouve « Crème ».
List<Json> filtrerProduits(List<Json> produits, String recherche) {
  final q = _simplifier(recherche.trim());
  return [
    for (final p in produits)
      if (_simplifier('${p['nom']} ${p['sku']}').contains(q)) p,
  ];
}

String quantiteStock(Json p) {
  final n = p['stock_disponible'] as int?;
  if (n == null) return 'Stock à vérifier';
  return '$n ${p['unite']}${n > 1 ? 's' : ''}';
}
