import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'session.dart';

/// État partagé par tous les écrans : session, catalogue, panier, commandes.
class Magasin extends ChangeNotifier {
  Magasin(this.api, this.session);
  final StockApi api;
  final SessionStore session;

  bool demarrage = true, visiteur = false;
  String identifiant = '', nom = '', role = '';
  List<Json> produits = [], commandes = [], previsions = [];
  String dateAnalyse = '';
  final Map<String, int> panier = {};

  /// Appelé quand la session se termine, pour fermer les pages ouvertes.
  VoidCallback? surDeconnexion;

  String _cle = '', _signature = '';

  bool get connecte => role.isNotEmpty;
  bool get client => role == 'client';
  bool get depot => role == 'responsable' || role == 'admin';
  bool get lecteurPrevisions => depot || role == 'analyste';
  int get articlesPanier => panier.values.fold(0, (a, b) => a + b);
  int get produitsARisque =>
      previsions.where((p) => p['risque_7_jours'] == true).length;

  Json? produit(String sku) {
    for (final p in produits) {
      if (p['sku'] == sku) return p;
    }
    return null;
  }

  int stock(String sku) => (produit(sku)?['stock_disponible'] as int?) ?? 0;

  Future<dynamic> _appel(
    String route, {
    String methode = 'GET',
    Json? corps,
    String? cle,
  }) async {
    try {
      return await api.send(route, method: methode, body: corps, key: cle);
    } on ApiError catch (e) {
      if (e.status == 401 && connecte) {
        await _oublier();
        throw ApiError(401, 'Session expirée. Reconnectez-vous.');
      }
      rethrow;
    }
  }

  List<Json> _liste(dynamic valeur) => (valeur as List).cast<Json>();

  Future<void> demarrer() async {
    try {
      final jeton = await session.read();
      if (jeton != null) {
        api.token = jeton;
        try {
          _identifier(await api.send('/profil') as Json);
        } on ApiError catch (e) {
          if (e.status == 401) await _oublier();
        }
      }
    } catch (_) {
      // Hors ligne : le jeton reste enregistré pour le prochain démarrage.
    } finally {
      demarrage = false;
      notifyListeners();
    }
  }

  void _identifier(Json compte) {
    identifiant = compte['identifiant'];
    nom = compte['nom'];
    role = compte['role'];
    visiteur = false;
  }

  Future<void> connecter(String login, String motDePasse) async {
    final compte =
        await api.send(
              '/connexion',
              method: 'POST',
              body: {'identifiant': login.trim(), 'mot_de_passe': motDePasse},
            )
            as Json;
    api.token = compte['token'];
    await session.save(compte['token']);
    _identifier(compte);
    notifyListeners();
  }

  Future<void> inscrire(String login, String affiche, String motDePasse) =>
      api.send(
        '/inscription',
        method: 'POST',
        body: {
          'identifiant': login.trim(),
          'nom': affiche.trim(),
          'mot_de_passe': motDePasse,
        },
      );

  void continuerEnVisiteur() {
    visiteur = true;
    notifyListeners();
  }

  void demanderConnexion() {
    visiteur = false;
    surDeconnexion?.call();
    notifyListeners();
  }

  Future<void> deconnecter() async {
    try {
      await api.send('/deconnexion', method: 'POST');
    } catch (_) {
      // Hors ligne : on efface quand même la session du téléphone.
    }
    await _oublier();
  }

  Future<void> _oublier() async {
    api.token = null;
    identifiant = nom = role = dateAnalyse = _cle = _signature = '';
    commandes = [];
    previsions = [];
    panier.clear();
    visiteur = false;
    await session.clear();
    surDeconnexion?.call();
    notifyListeners();
  }

  Future<void> renommer(String affiche) async {
    final r = await _appel(
      '/profil',
      methode: 'PATCH',
      corps: {'nom': affiche.trim()},
    );
    nom = r['nom'];
    notifyListeners();
  }

  Future<void> chargerProduits() async {
    produits = _liste(await _appel('/produits'));
    // Le stock a pu baisser depuis l'ajout au panier.
    for (final sku in panier.keys.toList()) {
      changerPanier(sku, panier[sku]!, notifier: false);
    }
    notifyListeners();
  }

  Future<void> chargerCommandes() async {
    commandes = _liste(await _appel('/commandes/miennes'));
    notifyListeners();
  }

  Future<void> chargerPrevisions() async {
    try {
      final r = await _appel('/previsions');
      previsions = _liste(r['produits']);
      dateAnalyse = r['date'];
      num urgence(Json p) => (p['a_commander'] ?? -1) as num;
      num reste(Json p) => (p['stock_disponible'] ?? 0) as num;
      previsions.sort((a, b) {
        final parStock = reste(a).compareTo(reste(b));
        return parStock != 0 ? parStock : urgence(b).compareTo(urgence(a));
      });
    } on ApiError catch (e) {
      if (e.status != 404) rethrow;
      previsions = [];
      dateAnalyse = '';
    }
    notifyListeners();
  }

  Future<String> expliquer(String sku) async =>
      (await _appel(
            '/previsions/${Uri.encodeComponent(sku)}/explication',
            methode: 'POST',
          ))['explication']
          as String;

  /// Fixe la quantité d'un produit, sans dépasser le stock. 0 le retire.
  void changerPanier(String sku, int quantite, {bool notifier = true}) {
    final n = quantite.clamp(0, stock(sku));
    if (n == 0) {
      panier.remove(sku);
    } else {
      panier[sku] = n;
    }
    if (notifier) notifyListeners();
  }

  void viderPanier() {
    panier.clear();
    notifyListeners();
  }

  /// La même opération renvoyée garde la même clé : aucun doublon.
  String _cleePour(String route, Json corps) {
    final signature = '$route ${jsonEncode(corps)}';
    if (_signature != signature || _cle.isEmpty) {
      _signature = signature;
      _cle = requestId();
    }
    return _cle;
  }

  Future<int> commander(Map<String, int> articles) async {
    final corps = <String, dynamic>{
      'lignes': [
        for (final a in articles.entries) {'sku': a.key, 'quantite': a.value},
      ],
    };
    final Json r;
    try {
      r =
          await _appel(
                '/commandes',
                methode: 'POST',
                corps: corps,
                cle: _cleePour('/commandes', corps),
              )
              as Json;
    } on ApiError catch (e) {
      if (e.status == 409) await _rafraichir();
      rethrow;
    }
    _cle = '';
    await _rafraichir();
    return r['id'] as int;
  }

  Future<void> receptionner(String sku, int quantite) async {
    final corps = <String, dynamic>{'sku': sku, 'quantite': quantite};
    await _appel(
      '/receptions',
      methode: 'POST',
      corps: corps,
      cle: _cleePour('/receptions', corps),
    );
    _cle = '';
    await _rafraichir();
  }

  /// L'opération est déjà enregistrée : un échec ici ne doit pas l'annuler.
  Future<void> _rafraichir() async {
    try {
      await chargerProduits();
    } catch (_) {}
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }
}

class AccesMagasin extends InheritedNotifier<Magasin> {
  const AccesMagasin({
    super.key,
    required Magasin magasin,
    required super.child,
  }) : super(notifier: magasin);

  static Magasin of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccesMagasin>()!.notifier!;
}
