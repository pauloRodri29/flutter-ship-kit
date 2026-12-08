import 'dart:async';

import 'package:flutter/widgets.dart';

enum ResumeReason {
  /// A janela voltou ao primeiro plano.
  foreground,

  /// O aparelho acordou da suspensão. O Flutter no Windows não avisa isso:
  /// é detectado por um salto no relógio entre dois ticks do timer.
  wakeFromSleep,
}

/// Avisa quando o app "volta" (primeiro plano ou fim da suspensão), com um
/// intervalo mínimo entre avisos.
class ResumeNotifier with WidgetsBindingObserver {
  ResumeNotifier({
    this.tick = const Duration(seconds: 30),
    this.sleepGap = const Duration(minutes: 2),
    this.minInterval = const Duration(minutes: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration tick;
  final Duration sleepGap;
  final Duration minInterval;
  final DateTime Function() _now;
  final _controller = StreamController<ResumeReason>.broadcast();
  Timer? _timer;
  DateTime? _lastTick;
  DateTime? _lastEmit;
  bool _observing = false;

  Stream<ResumeReason> get onResume => _controller.stream;

  void start() {
    if (_timer != null) return;
    _lastTick = _now();
    _timer = Timer.periodic(tick, (_) => checkClock());
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _observing = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _emit(ResumeReason.foreground);
  }

  @visibleForTesting
  void checkClock() {
    final now = _now();
    final last = _lastTick;
    _lastTick = now;
    if (last != null && now.difference(last) > sleepGap) {
      _emit(ResumeReason.wakeFromSleep);
    }
  }

  void _emit(ResumeReason reason) {
    final now = _now();
    if (_lastEmit != null && now.difference(_lastEmit!) < minInterval) return;
    _lastEmit = now;
    _controller.add(reason);
  }
}
