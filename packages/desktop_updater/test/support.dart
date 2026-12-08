import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:desktop_updater/desktop_updater.dart';

/// Par de chaves só para testes.
class TestKeys {
  final SimpleKeyPair pair;
  final String publicKey;
  TestKeys._(this.pair, this.publicKey);

  static Future<TestKeys> create() async {
    final pair = await Ed25519().newKeyPair();
    final pub = await pair.extractPublicKey();
    return TestKeys._(pair, base64.encode(pub.bytes));
  }

  Future<String> sign(List<int> bytes) async =>
      base64.encode((await Ed25519().sign(bytes, keyPair: pair)).bytes);
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// Mesmo formato do `ship manifest` (JSON com indentação + "\n").
Uint8List manifestBytes({
  String appId = 'com.test.app',
  String channel = 'stable',
  String version = '1.1.0',
  int build = 9,
  String urgency = 'normal',
  String? minSupported,
  Map<String, Object>? installers,
  List<Map<String, String>> warnings = const [],
  Map<String, Object?> extra = const {},
  int schema = 1,
}) {
  final m = {
    'schema': schema,
    'app_id': appId,
    'channel': channel,
    'version': version,
    'build': build,
    'urgency': urgency,
    'min_supported_version': minSupported,
    'published_at': '2026-12-08T12:00:00.000Z',
    'installers': installers ??
        {
          'x64': {
            'url':
                'https://github.com/dono/dist/releases/download/v$version/App-Setup-$version.exe',
            'size': 10,
            'sha256': '0' * 64,
          },
        },
    'notes': ['Nota'],
    'warnings': warnings,
    ...extra,
  };
  return Uint8List.fromList(
      utf8.encode('${const JsonEncoder.withIndent('  ').convert(m)}\n'));
}

UpdaterConfig testConfig({
  required String publicKey,
  List<String>? publicKeys,
  String currentVersion = '1.0.0',
  int currentBuild = 8,
  List<String> architectures = const ['x64'],
  List<String> prefixes = const [
    'https://github.com/dono/dist/releases/download/'
  ],
  Uri? manifestUrl,
  Directory? downloadDir,
  bool allowHttp = false,
}) =>
    UpdaterConfig(
      appId: 'com.test.app',
      channel: 'stable',
      manifestUrl: manifestUrl ??
          Uri.parse(
              'https://github.com/dono/dist/releases/latest/download/version.json'),
      publicKeys: publicKeys ?? [publicKey],
      allowedInstallerPrefixes: prefixes,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      architectures: architectures,
      downloadDir: downloadDir ?? Directory.systemTemp,
      allowHttpForTesting: allowHttp,
    );

typedef Handler = Future<void> Function(HttpRequest request);

/// Servidor HTTP local com rotas trocáveis e registro das requisições.
class TestServer {
  final HttpServer _server;
  final Map<String, Handler> routes = {};
  final List<({String path, String? range})> requests = [];

  TestServer._(this._server) {
    _server.listen((request) async {
      requests.add((
        path: request.uri.path,
        range: request.headers.value(HttpHeaders.rangeHeader),
      ));
      final handler = routes[request.uri.path];
      if (handler == null) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      try {
        await handler(request);
      } on Object {
        // conexão derrubada de propósito
      }
    });
  }

  static Future<TestServer> start() async =>
      TestServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  Uri url(String path) => Uri.parse('http://127.0.0.1:${_server.port}$path');

  Future<void> close() => _server.close(force: true);

  /// Serve [bytes] com suporte a `Range` (como o CDN do GitHub).
  static Handler file(List<int> bytes, {bool honorRange = true}) =>
      (request) async {
        final range = request.headers.value(HttpHeaders.rangeHeader);
        final match = RegExp(r'^bytes=(\d+)-$').firstMatch(range ?? '');
        final res = request.response;
        if (honorRange && match != null) {
          final start = int.parse(match.group(1)!);
          if (start >= bytes.length) {
            res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          } else {
            res.statusCode = HttpStatus.partialContent;
            res.headers.set(HttpHeaders.contentRangeHeader,
                'bytes $start-${bytes.length - 1}/${bytes.length}');
            res.add(bytes.sublist(start));
          }
        } else {
          res.add(bytes);
        }
        await res.close();
      };

  static Handler bytes(List<int> body) => (request) async {
        request.response.add(body);
        await request.response.close();
      };
}
