import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// "Saiu uma versão": só um aviso para checar. Quem decide é o manifesto
/// assinado, nunca este dado (o RTDB não é confiável para isso).
class ReleaseHint {
  final String version;
  const ReleaseHint(this.version);
  @override
  String toString() => 'ReleaseHint($version)';
}

/// Escuta o Firebase Realtime Database por streaming REST (Server-Sent
/// Events), sem SDK nativo. Ex. de [url]:
/// `https://<projeto>-default-rtdb.firebaseio.com/releases/meu_app/stable.json`.
///
/// - O primeiro evento traz o valor atual (o app compara com a versão dele).
/// - Reconecta sozinho com espera crescente até [maxBackoff].
/// - O Firebase manda `keep-alive` a cada ~30 s: sem nada por [idleTimeout]
///   (ex.: o aparelho dormiu), a conexão é refeita.
/// - Chame [reconnect] ao voltar da suspensão.
class ReleaseHintListener {
  final Uri url;
  final HttpClient Function() _clientFactory;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final Duration idleTimeout;
  final Future<void> Function(Duration) _delay;
  final bool allowHttpForTesting;

  final _hints = StreamController<ReleaseHint>.broadcast();
  HttpClient? _client;
  bool _active = false;
  bool _connected = false;
  int _generation = 0;
  Completer<void>? _wake;

  ReleaseHintListener({
    required this.url,
    HttpClient Function()? clientFactory,
    this.initialBackoff = const Duration(seconds: 5),
    this.maxBackoff = const Duration(minutes: 5),
    this.idleTimeout = const Duration(seconds: 90),
    Future<void> Function(Duration)? delay,
    this.allowHttpForTesting = false,
  })  : _clientFactory = clientFactory ?? HttpClient.new,
        _delay = delay ?? Future.delayed {
    if (!(url.scheme == 'https' ||
        (allowHttpForTesting && url.scheme == 'http'))) {
      throw ArgumentError.value(url, 'url', 'precisa ser https');
    }
  }

  Stream<ReleaseHint> get hints => _hints.stream;
  bool get isConnected => _connected;

  void start() {
    if (_active) return;
    _active = true;
    _loop(++_generation);
  }

  Future<void> stop() async {
    _active = false;
    _generation++;
    _closeClient();
    _wakeUp();
  }

  /// Derruba a conexão atual e reconecta já (sem esperar o backoff).
  void reconnect() {
    if (!_active) return;
    _closeClient();
    _wakeUp();
  }

  Future<void> dispose() async {
    await stop();
    await _hints.close();
  }

  void _closeClient() {
    _client?.close(force: true);
    _client = null;
    _connected = false;
  }

  void _wakeUp() {
    final w = _wake;
    _wake = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  Future<void> _loop(int generation) async {
    var failures = 0;
    while (_active && generation == _generation) {
      var gotEvent = false;
      try {
        await _listenOnce(() => gotEvent = true);
      } on Object {
        // cai para a reconexão
      }
      _connected = false;
      if (!_active || generation != _generation) return;
      failures = gotEvent ? 1 : failures + 1;
      final ms = min(
        initialBackoff.inMilliseconds * pow(2, failures - 1).toInt(),
        maxBackoff.inMilliseconds,
      );
      final wake = _wake = Completer<void>();
      await Future.any([_delay(Duration(milliseconds: ms)), wake.future]);
    }
  }

  Future<void> _listenOnce(void Function() onEvent) async {
    final client = _client = _clientFactory()
      ..connectionTimeout = const Duration(seconds: 30)
      ..userAgent = 'desktop_updater';
    final request = await client.getUrl(url)
      ..headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode}');
    }
    _connected = true;

    String? event;
    final data = StringBuffer();
    final lines = response
        .timeout(idleTimeout)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty) {
        if (event != null) {
          onEvent();
          final stop = _dispatch(event, data.toString());
          if (stop) return;
        }
        event = null;
        data.clear();
      } else if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (data.isNotEmpty) data.write('\n');
        data.write(line.substring(5).trim());
      }
    }
  }

  /// Retorna true quando o servidor encerrou o acesso (regras mudaram).
  bool _dispatch(String event, String data) {
    switch (event) {
      case 'put':
      case 'patch':
        final version = _versionFrom(data);
        if (version != null) _hints.add(ReleaseHint(version));
        return false;
      case 'cancel':
      case 'auth_revoked':
        return true;
      default: // keep-alive
        return false;
    }
  }

  static String? _versionFrom(String raw) {
    try {
      final payload = jsonDecode(raw);
      if (payload is! Map) return null;
      final path = payload['path'];
      final value = payload['data'];
      if (path == '/' && value is Map && value['version'] is String) {
        return value['version'] as String;
      }
      if (path == '/version' && value is String) return value;
    } on FormatException {
      return null;
    }
    return null;
  }
}
