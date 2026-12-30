import 'package:flutter/material.dart';

import '../composants.dart';
import '../magasin.dart';
import '../theme.dart';
import 'scanner.dart';

class Reception extends StatefulWidget {
  const Reception({super.key});
  @override
  State<Reception> createState() => _ReceptionState();
}

class _ReceptionState extends State<Reception> {
  String? sku;
  int quantite = 1;

  Future<void> scanner() async {
    final code = await scannerProduit(context);
    if (code == null || !mounted) return;
    if (AccesMagasin.of(context).produit(code) != null) {
      setState(() => sku = code);
    } else {
      annoncer(context, 'Produit inconnu : $code');
    }
  }

  Future<void> saisir() async {
    final texte = TextEditingController(text: '$quantite');
    final valeur = await showDialog<int>(
      context: context,
      builder: (dialogue) => AlertDialog(
        title: Text('Quantité reçue', style: Textes.moyen),
        content: TextField(
          controller: texte,
          autofocus: true,
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogue).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogue).pop(int.tryParse(texte.text.trim())),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (valeur != null && valeur > 0 && mounted) {
      setState(() => quantite = valeur);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = AccesMagasin.of(context);
    return Chargement(
      charger: m.chargerProduits,
      entete: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TitreMixte('colis', 'Réception', fortEnPremier: true),
          const SizedBox(height: 4),
          Text(
            'Enregistrer une livraison fournisseur',
            style: Textes.corpsDoux,
          ),
        ],
      ),
      contenu: (context) {
        if (m.produits.isEmpty) {
          return const [ListeVide(Icons.inventory_2, 'Aucun produit')];
        }
        final choix = m.produit(sku ?? '') == null
            ? m.produits.first['sku'] as String
            : sku!;
        return [
          Material(
            color: Couleurs.ciel,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: scanner,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Scanner le produit', style: Textes.moyen),
                          Text('Ouvrir la caméra QR', style: Textes.corpsDoux),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: Couleurs.encre,
                      child: Icon(Icons.arrow_forward, color: Couleurs.blanc),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Carte(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Produit', style: Textes.etiquette),
                const SizedBox(height: 4),
                InputDecorator(
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: choix,
                      style: Textes.corps,
                      items: [
                        for (final p in m.produits)
                          DropdownMenuItem(
                            value: p['sku'] as String,
                            child: Text(
                              '${p['nom']} (${p['sku']})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => sku = v),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: saisir,
                      icon: const Icon(Icons.edit, size: 18),
                      label: Text('Quantité reçue', style: Textes.bouton),
                    ),
                    ChoixQuantite(
                      valeur: quantite,
                      onChange: (v) => setState(() => quantite = v),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                BoutonAction(
                  'Enregistrer la réception',
                  action: () async {
                    await m.receptionner(choix, quantite);
                    if (!mounted) return;
                    setState(() => quantite = 1);
                    if (context.mounted) {
                      annoncer(
                        context,
                        'Réception enregistrée. '
                        'Stock disponible : ${m.stock(choix)}',
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ];
      },
    );
  }
}
