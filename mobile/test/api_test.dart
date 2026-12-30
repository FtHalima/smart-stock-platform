import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stock_cosmetiques/api.dart';

void main() {
  late HttpServer server;
  late StockApi api;
  late HttpHeaders headers;
  late String body;
  var status = 200;
  Object reply = {};

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      headers = request.headers;
      body = await utf8.decoder.bind(request).join();
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(reply));
      await request.response.close();
    });
    api = StockApi('http://127.0.0.1:${server.port}');
  });
  tearDown(() async {
    api.close();
    await server.close(force: true);
  });

  test('une commande envoie le jeton, la clé et le panier', () async {
    status = 201;
    reply = {'id': 12, 'statut': 'confirmée'};
    api.token = 'abc';
    final key = requestId();
    final panier = {
      'lignes': [
        {'sku': 'SERUM', 'quantite': 2},
      ],
    };
    final result = await api.send(
      '/commandes',
      method: 'POST',
      body: panier,
      key: key,
    );
    expect(result['id'], 12);
    expect(headers.value('authorization'), 'Bearer abc');
    expect(headers.value('idempotency-key'), key);
    expect(jsonDecode(body), panier);
  });

  test('un refus 409 affiche le message du serveur', () async {
    status = 409;
    reply = {'erreur': 'Stock disponible insuffisant pour SERUM.'};
    await expectLater(
      api.send('/commandes', method: 'POST', body: {}),
      throwsA(
        isA<ApiError>()
            .having((e) => e.status, 'status', 409)
            .having((e) => e.message, 'message', contains('insuffisant')),
      ),
    );
  });

  test('chaque nouvelle clé est un UUID v4 différent', () {
    final a = requestId();
    expect(
      a,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(a, isNot(requestId()));
  });
}
