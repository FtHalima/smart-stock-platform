import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../composants.dart';
import '../theme.dart';

/// Ouvre la caméra et renvoie le SKU lu, ou null si l'on ferme la page.
Future<String?> scannerProduit(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<String>(builder: (_) => const Scanner()));

class Scanner extends StatefulWidget {
  const Scanner({super.key});
  @override
  State<Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<Scanner> {
  bool termine = false;

  void lire(BarcodeCapture capture) {
    if (termine || capture.barcodes.isEmpty) return;
    final code = capture.barcodes.first.rawValue?.trim();
    if (code == null || code.isEmpty) return;
    termine = true; // la caméra détecte plusieurs fois le même code
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Couleurs.encre,
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          onDetect: lire,
          errorBuilder: (context, erreur) => Center(
            child: Padding(
              padding: const EdgeInsets.all(48),
              child: Text(
                'Caméra indisponible. Autorisez-la dans les paramètres du '
                'téléphone, ou choisissez le produit dans la liste.',
                textAlign: TextAlign.center,
                style: Textes.corps.copyWith(color: Couleurs.blanc),
              ),
            ),
          ),
        ),
        const IgnorePointer(
          child: Center(
            child: SizedBox.square(
              dimension: 256,
              child: CustomPaint(painter: _CadrePeintre()),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Scanner',
                        style: Textes.grand.copyWith(color: Couleurs.blanc),
                      ),
                    ),
                    BoutonRond(
                      Icons.close,
                      'Fermer le scanner',
                      action: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                decoration: const BoxDecoration(
                  color: Couleurs.blanc,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  children: [
                    Text(
                      'Placez le code dans le cadre',
                      textAlign: TextAlign.center,
                      style: Textes.bouton,
                    ),
                    const SizedBox(height: 16),
                    BoutonAction(
                      'Choisir dans la liste',
                      icone: Icons.list,
                      action: () async => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Quatre coins blancs et une fine ligne orange.
class _CadrePeintre extends CustomPainter {
  const _CadrePeintre();
  @override
  void paint(Canvas canvas, Size size) {
    final coin = Paint()
      ..color = Couleurs.blanc
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const long = 44.0, rayon = 28.0;
    final trace = Path()
      ..moveTo(0, long)
      ..lineTo(0, rayon)
      ..arcToPoint(const Offset(rayon, 0), radius: const Radius.circular(rayon))
      ..lineTo(long, 0);
    for (final (x, y) in const [
      (1.0, 1.0),
      (-1.0, 1.0),
      (1.0, -1.0),
      (-1.0, -1.0),
    ]) {
      canvas
        ..save()
        ..translate(x < 0 ? size.width : 0, y < 0 ? size.height : 0)
        ..scale(x, y)
        ..drawPath(trace, coin)
        ..restore();
    }
    canvas.drawLine(
      Offset(20, size.height / 2),
      Offset(size.width - 20, size.height / 2),
      Paint()
        ..color = Couleurs.orange
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CadrePeintre ancien) => false;
}
