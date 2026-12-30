import 'package:flutter/material.dart';

import '../composants.dart';
import '../magasin.dart';
import '../theme.dart';

class Connexion extends StatefulWidget {
  const Connexion({super.key});
  @override
  State<Connexion> createState() => _ConnexionState();
}

class _ConnexionState extends State<Connexion> {
  final identifiant = TextEditingController(),
      motDePasse = TextEditingController(),
      nom = TextEditingController();
  bool inscription = false, cache = true;

  @override
  void dispose() {
    identifiant.dispose();
    motDePasse.dispose();
    nom.dispose();
    super.dispose();
  }

  Future<void> valider() async {
    final m = AccesMagasin.of(context);
    if (inscription) {
      await m.inscrire(identifiant.text, nom.text, motDePasse.text);
      // Le compte existe : si la connexion échoue, on ne le recrée pas.
      if (mounted) setState(() => inscription = false);
    }
    await m.connecter(identifiant.text, motDePasse.text);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Couleurs.blanc,
    body: ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: Couleurs.lime,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          child: Stack(
            children: [
              const Positioned(top: -40, right: -40, child: Cercle(176)),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Logo(),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                style: Textes.moyen.copyWith(fontSize: 20),
                                children: const [
                                  TextSpan(text: 'Stock'),
                                  TextSpan(
                                    text: 'Cosmétiques',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          const Expanded(
                            child: TitreMixte(
                              'Ta beauté,',
                              'toujours en stock.',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 112,
                            height: 144,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Couleurs.blanc,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const PhotoProduit('SERUM'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          child: Column(
            children: [
              Carte(
                child: AutofillGroup(
                  child: Column(
                    children: [
                      if (inscription) ...[
                        Champ('Nom affiché', nom, exemple: 'Mina'),
                        const SizedBox(height: 16),
                      ],
                      Champ(
                        'Identifiant',
                        identifiant,
                        exemple: 'mina',
                        remplissage: const [AutofillHints.username],
                      ),
                      const SizedBox(height: 16),
                      Champ(
                        inscription
                            ? 'Mot de passe (8 caractères minimum)'
                            : 'Mot de passe',
                        motDePasse,
                        exemple: '••••••••',
                        secret: cache,
                        remplissage: [
                          inscription
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        bouton: IconButton(
                          tooltip: cache
                              ? 'Afficher le mot de passe'
                              : 'Masquer le mot de passe',
                          onPressed: () => setState(() => cache = !cache),
                          icon: Icon(
                            cache ? Icons.visibility : Icons.visibility_off,
                            color: Couleurs.encre,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      BoutonAction(
                        inscription ? 'Créer mon compte' : 'Se connecter',
                        action: valider,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => setState(() => inscription = !inscription),
                child: Text(
                  inscription
                      ? 'J’ai déjà un compte'
                      : 'Créer un compte client',
                  style: Textes.bouton.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: AccesMagasin.of(context).continuerEnVisiteur,
                child: Text(
                  'Continuer en visiteur',
                  style: Textes.etiquette.copyWith(color: Couleurs.encreDouce),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
