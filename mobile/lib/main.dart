import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';

void main() => runApp(
  MaterialApp(
    title: 'StockCosmétiques',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff42664b)),
      scaffoldBackgroundColor: const Color(0xfff8f6f1),
      useMaterial3: true,
    ),
    home: const StockPage(),
  ),
);

class StockPage extends StatefulWidget {
  const StockPage({super.key});
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  final api = StockApi(
    const String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://10.0.2.2:8000',
    ),
  );
  final account = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  List<dynamic> products = [], orders = [], predictions = [];
  String role = '',
      tab = 'Catalogue',
      sku = '',
      note = '',
      analysisDate = '',
      key = '',
      signature = '';
  bool busy = false, signup = false;
  @override
  void initState() {
    super.initState();
    run(refresh);
  }

  @override
  void dispose() {
    api.close();
    for (final c in [account, password, name, quantity]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get staff => role == 'responsable' || role == 'admin';
  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      note = '';
    });
    try {
      await task();
    } catch (e) {
      if (e is ApiError && e.status == 401 && role.isNotEmpty) {
        api.token = null;
        role = '';
        tab = 'Compte';
        orders = [];
        predictions = [];
        key = '';
      }
      note = e is ApiError ? e.message : 'Connexion au serveur impossible. Vérifiez le réseau puis réessayez.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> refresh() async {
    products = await api.send('/produits') as List;
    if (products.isNotEmpty && !products.any((p) => p['sku'] == sku)) {
      sku = products.first['sku'] as String;
    }
    if (role == 'client' && tab == 'Commandes') {
      orders = await api.send('/commandes/miennes') as List;
    }
    if (staff && tab == 'Alertes') {
      try {
        final result = await api.send('/previsions');
        predictions = result['produits'] as List;
        analysisDate = result['date'];
      } on ApiError catch (e) {
        if (e.status != 404) rethrow;
        predictions = [];
        analysisDate = '';
        note = e.message;
      }
    }
  }

  Future<void> signIn() async {
    final data = {
      'identifiant': account.text.trim(),
      'mot_de_passe': password.text,
    };
    if (signup)
      await api.send(
        '/inscription',
        method: 'POST',
        body: {...data, 'nom': name.text.trim()},
      );
    final user = await api.send('/connexion', method: 'POST', body: data);
    api.token = user['token'];
    role = user['role'];
    name.text = user['nom'];
    password.clear();
    signup = false;
    tab = staff ? 'Alertes' : 'Catalogue';
    await refresh();
  }

  Future<void> submit(bool receipt) async {
    final n = int.tryParse(quantity.text);
    if (n == null || n < 1 || sku.isEmpty) {
      note = 'Choisissez un produit et une quantité entière positive.';
      return;
    }
    final current = '$role/$receipt/$sku/$n';
    if (signature != current || key.isEmpty) {
      key = requestId();
      signature = current;
    }
    final line = {'sku': sku, 'quantite': n};
    final reply = await api.send(
      receipt ? '/receptions' : '/commandes',
      method: 'POST',
      body: receipt
          ? line
          : {
              'lignes': [line],
            },
      key: key,
    );
    key = '';
    signature = '';
    quantity.text = '1';
    final confirmation = receipt
        ? 'Réception enregistrée'
        : 'Commande n° ' + reply['id'].toString() + ' confirmée';
    note = confirmation;
    try {
      await refresh();
    } catch (_) {
      note =
          '$confirmation. Actualisez le catalogue pour lire le nouveau stock.';
    }
  }

  Widget box(Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
  Widget action(String text, Future<void> Function() f) =>
      FilledButton(onPressed: busy ? null : () => run(f), child: Text(text));
  Widget input(String label, TextEditingController c, {bool secret = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          obscureText: secret,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );
  Widget operation(bool receipt) => box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButton<String>(
          isExpanded: true,
          value: products.any((p) => p['sku'] == sku) ? sku : null,
          items: products
              .map(
                (p) => DropdownMenuItem<String>(
                  value: p['sku'],
                  child: Text(p['nom']),
                ),
              )
              .toList(),
          onChanged: busy ? null : (v) => setState(() => sku = v ?? ''),
        ),
        TextField(
          controller: quantity,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: receipt ? 'Quantité reçue' : 'Quantité à commander',
          ),
        ),
        const SizedBox(height: 10),
        action(
          receipt ? 'Enregistrer la réception' : 'Commander',
          () => submit(receipt),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Catalogue',
      if (role == 'client') 'Commandes',
      if (staff) ...['Réception', 'Alertes'],
      'Compte',
    ];
    final parts = <Widget>[
      Wrap(
        spacing: 6,
        children: tabs
            .map(
              (t) => ChoiceChip(
                label: Text(t),
                selected: tab == t,
                onSelected: busy
                    ? null
                    : (_) => run(() async {
                        tab = t;
                        await refresh();
                      }),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 12),
      Text(tab, style: Theme.of(context).textTheme.headlineMedium),
      if (busy) const LinearProgressIndicator(),
      if (note.isNotEmpty) box(Text(note)),
    ];
    if (tab == 'Compte') {
      if (role.isEmpty) {
        parts.addAll([
          if (signup) input('Nom affiché', name),
          input('Identifiant', account),
          input('Mot de passe', password, secret: true),
          action(signup ? 'Créer mon compte' : 'Se connecter', signIn),
          TextButton(
            onPressed: busy ? null : () => setState(() => signup = !signup),
            child: Text(signup ? 'Déjà inscrit ?' : 'Créer un compte client'),
          ),
        ]);
      } else {
        parts.addAll([
          Text('Profil : $role'),
          input('Nom affiché', name),
          action('Enregistrer', () async {
            await api.send(
              '/profil',
              method: 'PATCH',
              body: {'nom': name.text},
            );
            note = 'Profil enregistré.';
          }),
          action('Se déconnecter', () async {
            await api.send('/deconnexion', method: 'POST');
            api.token = null;
            role = '';
            tab = 'Catalogue';
            orders = [];
            predictions = [];
            key = '';
            await refresh();
          }),
        ]);
      }
    } else if (tab == 'Catalogue') {
      parts.addAll(
        products.map(
          (p) => box(
            ListTile(
              title: Text(p['nom']),
              subtitle: Text(p['sku']),
              trailing: Text(
                p['stock_disponible'] == null
                    ? 'À vérifier'
                    : p['stock_disponible'] == 0
                    ? 'En rupture'
                    : "${p['stock_disponible']} ${p['unite']}(s)",
              ),
            ),
          ),
        ),
      );
      if (role == 'client' && products.isNotEmpty) parts.add(operation(false));
      if (role.isEmpty)
        parts.add(
          TextButton(
            onPressed: () => setState(() => tab = 'Compte'),
            child: const Text('Se connecter pour commander'),
          ),
        );
    } else if (tab == 'Réception') {
      parts.add(operation(true));
    } else if (tab == 'Commandes') {
      if (orders.isEmpty) parts.add(const Text('Aucune commande.'));
      for (final o in orders) {
        parts.add(
          box(
            ListTile(
              title: Text("Commande n° ${o['id']} · ${o['statut']}"),
              subtitle: Text(
                (o['lignes'] as List)
                    .map((x) => "${x['sku']} × ${x['quantite']}")
                    .join(', '),
              ),
            ),
          ),
        );
      }
    } else if (tab == 'Alertes') {
      if (analysisDate.isNotEmpty)
        parts.add(Text('Dernière analyse : $analysisDate'));
      for (final p in predictions) {
        parts.add(
          box(
            ListTile(
              title: Text(p['nom']),
              subtitle: Text(
                p['a_commander'] == null
                    ? 'Données insuffisantes'
                    : "Risque à 7 jours : ${p['risque_7_jours'] == true ? 'oui' : 'non'}\nDemande à 7 jours : ${p['demande_7_jours']} · À commander : ${p['a_commander']}",
              ),
            ),
          ),
        );
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('StockCosmétiques'),
        actions: [
          IconButton(
            onPressed: busy ? null : () => run(refresh),
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: parts),
      ),
    );
  }
}
