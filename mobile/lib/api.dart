import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  final int status;
  final String message;
  ApiError(this.status, this.message);
  @override
  String toString() => message;
}

String requestId() {
  final rng = Random.secure();
  final bytes = List.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final h = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return [
    h.substring(0, 8),
    h.substring(8, 12),
    h.substring(12, 16),
    h.substring(16, 20),
    h.substring(20),
  ].join('-');
}

class StockApi {
  final Uri base;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  String? token;
  StockApi(String url) : base = Uri.parse(url);
  void close() => _http.close(force: true);
  Future<dynamic> send(
    String path, {
    String method = 'GET',
    Json? body,
    String? key,
  }) async {
    final req = await _http.openUrl(method, base.resolve(path));
    if (token != null) req.headers.set('Authorization', 'Bearer $token');
    if (key != null) req.headers.set('Idempotency-Key', key);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close().timeout(const Duration(seconds: 20));
    final raw = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 20));
    final obj = jsonDecode(raw);
    if (res.statusCode >= 400)
      throw ApiError(
        res.statusCode,
        obj is Map ? obj['erreur']?.toString() ?? 'Erreur HTTP' : 'Erreur HTTP',
      );
    return obj;
  }
}
