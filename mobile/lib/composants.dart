import 'dart:math';

import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

void annoncer(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

String messageErreur(Object e) => e is ApiError
    ? e.message
    : 'Connexion au serveur impossible. Vérifiez le réseau puis réessayez.';

/// Logo, variation 1 : goutte de sérum au-dessus d'une boîte ouverte.
class Logo extends StatelessWidget {
  final double taille;
  const Logo({super.key, this.taille = 32});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(taille), painter: const _LogoPeintre());
}

class _LogoPeintre extends CustomPainter {
  const _LogoPeintre();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    final encre = Paint()..color = Couleurs.encre;
    canvas.drawPath(
      Path()
        ..moveTo(32, 6)
        ..cubicTo(32, 6, 44, 20, 44, 29)
        ..lineTo(20, 29)
        ..cubicTo(20, 20, 32, 6, 32, 6)
        ..close(),
      encre,
    );
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        14,
        32,
        50,
        58,
        bottomLeft: const Radius.circular(6),
        bottomRight: const Radius.circular(6),
      ),
      encre,
    );
    canvas.drawPath(
      Path()
        ..moveTo(22, 32)
        ..lineTo(32, 41)
        ..lineTo(42, 32)
        ..close(),
      Paint()..color = Couleurs.orange,
    );
  }

  @override
  bool shouldRepaint(_LogoPeintre ancien) => false;
}

/// Grand titre éditorial qui mélange graisse fine et graisse forte.
class TitreMixte extends StatelessWidget {
  final String fin, fort;
  final bool fortEnPremier;
  final TextStyle? style;
  const TitreMixte(
    this.fin,
    this.fort, {
    super.key,
    this.fortEnPremier = false,
    this.style,
  });
  @override
  Widget build(BuildContext context) {
    final base = style ?? Textes.geant;
    final a = TextSpan(
      text: fin,
      style: const TextStyle(fontWeight: FontWeight.w400),
    );
    final b = TextSpan(text: fort);
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          style: base,
          children: fortEnPremier
              ? [b, const TextSpan(text: ' '), a]
              : [a, const TextSpan(text: ' '), b],
        ),
      ),
    );
  }
}

class Cercle extends StatelessWidget {
  final double taille;
  const Cercle(this.taille, {super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Couleurs.beurre),
      ),
    ),
  );
}

class Carte extends StatelessWidget {
  final Widget child;
  final double marge;
  const Carte({super.key, required this.child, this.marge = 24});
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(marge),
    decoration: BoxDecoration(
      color: Couleurs.blanc,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: Couleurs.trait),
    ),
    child: child,
  );
}

enum StyleBouton { noir, contour, peche }

/// Bouton qui se bloque pendant l'action, puis affiche l'erreur éventuelle.
class BoutonAction extends StatefulWidget {
  final String texte;
  final IconData? icone;
  final StyleBouton style;
  final Future<void> Function()? action;
  const BoutonAction(
    this.texte, {
    super.key,
    required this.action,
    this.icone,
    this.style = StyleBouton.noir,
  });
  @override
  State<BoutonAction> createState() => _BoutonActionState();
}

class _BoutonActionState extends State<BoutonAction> {
  bool occupe = false;

  Future<void> lancer() async {
    setState(() => occupe = true);
    final messager = ScaffoldMessenger.of(context);
    try {
      await widget.action!();
    } catch (e) {
      messager
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(messageErreur(e))));
    } finally {
      if (mounted) setState(() => occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final noir = widget.style == StyleBouton.noir;
    final texte = noir ? Couleurs.blanc : Couleurs.encre;
    final fond = switch (widget.style) {
      StyleBouton.noir => Couleurs.encre,
      StyleBouton.contour => Couleurs.blanc,
      StyleBouton.peche => Couleurs.peche,
    };
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: occupe || widget.action == null ? null : lancer,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          backgroundColor: fond,
          disabledBackgroundColor: fond.withValues(alpha: 0.5),
          foregroundColor: texte,
          disabledForegroundColor: texte.withValues(alpha: 0.8),
          textStyle: Textes.bouton,
          shape: StadiumBorder(
            side: widget.style == StyleBouton.contour
                ? const BorderSide(color: Couleurs.trait)
                : BorderSide.none,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (occupe)
              SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: texte),
              )
            else if (widget.icone != null)
              Icon(widget.icone, size: 20),
            if (occupe || widget.icone != null) const SizedBox(width: 8),
            Flexible(child: Text(widget.texte, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

class BoutonRond extends StatelessWidget {
  final IconData icone;
  final String aide;
  final VoidCallback? action;
  const BoutonRond(this.icone, this.aide, {super.key, this.action});
  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: action,
    tooltip: aide,
    icon: Icon(icone),
    style: IconButton.styleFrom(
      fixedSize: const Size.square(48),
      backgroundColor: Couleurs.blanc,
      disabledBackgroundColor: Couleurs.blanc.withValues(alpha: 0.4),
      foregroundColor: Couleurs.encre,
      side: const BorderSide(color: Couleurs.trait),
    ),
  );
}

class Pastille extends StatelessWidget {
  final String texte;
  final IconData icone;
  final Color fond;
  const Pastille(this.texte, this.icone, this.fond, {super.key});

  factory Pastille.stock(int? stock, int securite) => switch (stock) {
    null => const Pastille('À vérifier', Icons.help, Couleurs.ciel),
    0 => const Pastille('En rupture', Icons.cancel, Couleurs.peche),
    _ when stock <= securite => const Pastille(
      'Stock faible',
      Icons.warning,
      Couleurs.beurre,
    ),
    _ => const Pastille('Disponible', Icons.check_circle, Couleurs.sauge),
  };

  factory Pastille.commande(String statut) => switch (statut) {
    'expédiée' => const Pastille(
      'Expédiée',
      Icons.local_shipping,
      Couleurs.ciel,
    ),
    'annulée' => const Pastille('Annulée', Icons.cancel, Couleurs.peche),
    _ => const Pastille('Confirmée', Icons.check_circle, Couleurs.sauge),
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: fond,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 14, color: Couleurs.encre),
        const SizedBox(width: 6),
        Flexible(child: Text(texte, style: Textes.petit)),
      ],
    ),
  );
}

/// Photo et couleur d'un produit. L'API ne fournit pas encore d'image :
/// ajouter ici chaque nouvelle référence.
const _photos = {
  'SERUM': 'assets/images/serum.jpg',
  'CREME': 'assets/images/creme.jpg',
};
const _fonds = {'SERUM': Couleurs.beurre, 'CREME': Couleurs.lilas};
const _palette = [Couleurs.lime, Couleurs.ciel, Couleurs.peche, Couleurs.sauge];

Color couleurProduit(String sku) =>
    _fonds[sku] ??
    _palette[sku.codeUnits.fold(0, (a, b) => a + b) % _palette.length];

class PhotoProduit extends StatelessWidget {
  final String sku;
  const PhotoProduit(this.sku, {super.key});
  @override
  Widget build(BuildContext context) {
    final photo = _photos[sku];
    return Transform.rotate(
      angle: (sku == 'CREME' ? 6 : -6) * pi / 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: photo == null
            ? const ColoredBox(
                color: Couleurs.blanc,
                child: Center(child: Logo(taille: 40)),
              )
            : Image.asset(
                photo,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}

class Capsule extends StatelessWidget {
  final String sku;
  final double largeur, hauteur;
  const Capsule(this.sku, {super.key, this.largeur = 48, this.hauteur = 64});
  @override
  Widget build(BuildContext context) => Container(
    width: largeur,
    height: hauteur,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: couleurProduit(sku),
      borderRadius: BorderRadius.circular(999),
    ),
    child: PhotoProduit(sku),
  );
}

class ChoixQuantite extends StatelessWidget {
  final int valeur, maximum, minimum;
  final ValueChanged<int> onChange;
  const ChoixQuantite({
    super.key,
    required this.valeur,
    required this.onChange,
    this.minimum = 1,
    this.maximum = 9999,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Couleurs.beige,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: Couleurs.trait),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BoutonRond(
          Icons.remove,
          'Diminuer la quantité',
          action: valeur > minimum ? () => onChange(valeur - 1) : null,
        ),
        Semantics(
          label: 'Quantité',
          value: '$valeur',
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52),
            child: Text(
              '$valeur',
              textAlign: TextAlign.center,
              style: Textes.moyen,
            ),
          ),
        ),
        BoutonRond(
          Icons.add,
          'Augmenter la quantité',
          action: valeur < maximum ? () => onChange(valeur + 1) : null,
        ),
      ],
    ),
  );
}

class Champ extends StatelessWidget {
  final String titre;
  final TextEditingController controleur;
  final String? exemple;
  final bool secret;
  final Widget? bouton;
  final Iterable<String>? remplissage;
  const Champ(
    this.titre,
    this.controleur, {
    super.key,
    this.exemple,
    this.secret = false,
    this.bouton,
    this.remplissage,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Text(titre, style: Textes.etiquette)),
      const SizedBox(height: 4),
      Semantics(
        label: titre,
        child: TextField(
          controller: controleur,
          obscureText: secret,
          autofillHints: remplissage,
          autocorrect: false,
          style: Textes.corps,
          decoration: InputDecoration(hintText: exemple, suffixIcon: bouton),
        ),
      ),
    ],
  );
}

/// Charge des données, puis montre l'attente, l'erreur ou le contenu.
class Chargement extends StatefulWidget {
  final Future<void> Function() charger;
  final List<Widget> Function(BuildContext) contenu;
  final Widget entete;
  const Chargement({
    super.key,
    required this.charger,
    required this.entete,
    required this.contenu,
  });
  @override
  State<Chargement> createState() => _ChargementState();
}

class _ChargementState extends State<Chargement> {
  bool charge = false;
  Object? erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => recharger());
  }

  Future<void> recharger() async {
    try {
      await widget.charger();
      erreur = null;
    } catch (e) {
      erreur = e;
    }
    if (mounted) setState(() => charge = true);
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: recharger,
    color: Couleurs.encre,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 140),
      children: [
        widget.entete,
        const SizedBox(height: 16),
        if (!charge)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(
              child: CircularProgressIndicator(color: Couleurs.encre),
            ),
          )
        else if (erreur != null)
          Carte(
            child: Column(
              children: [
                const Icon(Icons.cloud_off, size: 40),
                const SizedBox(height: 12),
                Text(
                  messageErreur(erreur!),
                  textAlign: TextAlign.center,
                  style: Textes.corps,
                ),
                const SizedBox(height: 16),
                BoutonAction('Réessayer', action: recharger),
              ],
            ),
          )
        else
          ...widget.contenu(context),
      ],
    ),
  );
}

class ListeVide extends StatelessWidget {
  final IconData icone;
  final String texte;
  const ListeVide(this.icone, this.texte, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Icon(icone, size: 48, color: Couleurs.encreDouce),
        const SizedBox(height: 12),
        Text(texte, textAlign: TextAlign.center, style: Textes.corpsDoux),
      ],
    ),
  );
}
