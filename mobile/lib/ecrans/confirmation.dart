import 'package:flutter/material.dart';

import '../composants.dart';
import '../theme.dart';
import 'commandes.dart';

class CommandeConfirmee extends StatelessWidget {
  final int numero;
  final List<String> resume;
  const CommandeConfirmee({
    super.key,
    required this.numero,
    required this.resume,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Couleurs.lime,
    body: Stack(
      children: [
        const Positioned(top: -64, left: -64, child: Cercle(224)),
        const Positioned(bottom: 112, right: -48, child: Cercle(160)),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 48,
                    backgroundColor: Couleurs.blanc,
                    child: Icon(
                      Icons.check_circle,
                      size: 44,
                      color: Couleurs.encre,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const TitreMixte('C’est', 'confirmé !'),
                  const SizedBox(height: 8),
                  Text(
                    'Commande n° $numero',
                    style: Textes.code.copyWith(color: Couleurs.encre),
                  ),
                  const SizedBox(height: 8),
                  for (final ligne in resume)
                    Text(
                      ligne,
                      textAlign: TextAlign.center,
                      style: Textes.corps.copyWith(fontSize: 18),
                    ),
                  const SizedBox(height: 24),
                  BoutonAction(
                    'Voir mes commandes',
                    action: () async =>
                        Navigator.of(context).pushReplacement<void, void>(
                          MaterialPageRoute(
                            builder: (_) => const PageMesCommandes(),
                          ),
                        ),
                  ),
                  const SizedBox(height: 12),
                  BoutonAction(
                    'Retour au catalogue',
                    style: StyleBouton.contour,
                    action: () async =>
                        Navigator.of(context).popUntil((page) => page.isFirst),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
