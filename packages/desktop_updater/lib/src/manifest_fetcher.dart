import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'config.dart';

/// Baixa o `version.json` e a assinatura, com cliente HTTP próprio.
class ManifestFetcher {
  final HttpClient Function() _clientFactory;
  final Duration timeout;

  /// O manifesto real tem ~1 KB. Limite para não ler lixo grande.
  static const int maxBytes = 256 * 1024;

  ManifestFetcher({
    HttpClient Function()? clientFactory,
    this.timeout = const Duration(seconds: 30),
  }) : _clientFactory = clientFactory ?? HttpClient.new;

  Future<({Uint8List manifest, String signature})> fetch(
      UpdaterConfig config) async {
    for (final url in [config.manifestUrl, config.signatureUrl]) {
      if (!config.isAllowedScheme(url)) {
        throw ArgumentError.value(url, 'url', 'precisa ser https');
      }
    }
    final client = _clientFactory()
      ..connectionTimeout = timeout
      ..userAgent = 'desktop_updater';
    try {
      final results = await Future.wait([
        _get(client, config.manifestUrl),
        _get(client, config.signatureUrl),
      ]).timeout(timeout);
      return (manifest: results[0], signature: utf8.decode(results[1]));
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> _get(HttpClient client, Uri url) async {
    final request = await client.getUrl(url);
    // Evita resposta velha de proxy/cache no meio do caminho.
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw HttpException('resposta grande demais', uri: url);
      }
    }
    return builder.takeBytes();
  }
}
