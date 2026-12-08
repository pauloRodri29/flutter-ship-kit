import 'dart:async';
import 'dart:math';

enum CheckTrigger {
  startup,
  login,
  taskFinished,
  taskPaused,
  foreground,
  wakeFromSleep,
  fallback,
  realtimeHint,
  manual,
}

/// Decide QUANDO checar (seção 5.3): por evento, por aviso em tempo real e,
/// de reserva, a cada [fallbackMin]–[fallbackMax] com atraso aleatório (para
/// os terminais da fábrica não baterem no GitHub ao mesmo tempo).
///
/// - Checagens simultâneas se juntam: no máximo uma rodando e uma na fila.
/// - Eventos frequentes respeitam [minInterval]; `manual` e `realtimeHint`
///   não (o aviso chega uma vez por versão).
/// - Toda checagem reinicia o relógio da reserva.
class UpdateCheckScheduler {
  final Future<void> Function(CheckTrigger trigger) onCheck;
  final Duration fallbackMin;
  final Duration fallbackMax;
  final Duration minInterval;
  final Random _random;
  final DateTime Function() _now;

  Timer? _fallback;
  bool _running = false;
  CheckTrigger? _queued;
  DateTime? _lastCheck;
  bool _started = false;

  UpdateCheckScheduler({
    required this.onCheck,
    this.fallbackMin = const Duration(hours: 2),
    this.fallbackMax = const Duration(hours: 4),
    this.minInterval = const Duration(minutes: 1),
    Random? random,
    DateTime Function()? now,
  })  : _random = random ?? Random(),
        _now = now ?? DateTime.now;

  bool get isRunning => _running;

  void start() {
    if (_started) return;
    _started = true;
    _scheduleFallback();
  }

  void stop() {
    _started = false;
    _fallback?.cancel();
    _fallback = null;
    _queued = null;
  }

  /// Pede uma checagem. Retorna quando ela (ou a que estava rodando) acabar.
  Future<void> trigger(CheckTrigger trigger) async {
    if (!_started) return;
    final bypass =
        trigger == CheckTrigger.manual || trigger == CheckTrigger.realtimeHint;
    final last = _lastCheck;
    if (!bypass && last != null && _now().difference(last) < minInterval) {
      return;
    }
    if (_running) {
      _queued ??= trigger;
      return;
    }
    _running = true;
    try {
      var current = trigger;
      while (true) {
        _lastCheck = _now();
        _scheduleFallback();
        try {
          await onCheck(current);
        } on Object {
          // A checagem trata e expõe o erro no estado; aqui só segue.
        }
        final next = _queued;
        _queued = null;
        if (next == null || !_started) break;
        current = next;
      }
    } finally {
      _running = false;
    }
  }

  void _scheduleFallback() {
    _fallback?.cancel();
    if (!_started) return;
    final spread = fallbackMax - fallbackMin;
    final jitter = spread.inMilliseconds <= 0
        ? Duration.zero
        : Duration(milliseconds: _random.nextInt(spread.inMilliseconds));
    _fallback = Timer(fallbackMin + jitter, () {
      _fallback = null;
      trigger(CheckTrigger.fallback);
    });
  }
}
