import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('UpdateCheckScheduler', () {
    test('reserva dispara entre 2 h e 4 h e reagenda', () {
      fakeAsync((async) {
        final checks = <CheckTrigger>[];
        final s = UpdateCheckScheduler(
          onCheck: (t) async => checks.add(t),
          random: Random(1),
          now: () => async.getClock(DateTime(2026)).now(),
        )..start();
        async.elapse(const Duration(hours: 1, minutes: 59));
        expect(checks, isEmpty);
        // dispara uma vez dentro da janela de 2–4 h
        while (checks.isEmpty) {
          async.elapse(const Duration(minutes: 1));
        }
        expect(async.elapsed, lessThanOrEqualTo(const Duration(hours: 4)));
        // e reagenda: nada nas próximas 2 h, algo até 4 h
        async.elapse(const Duration(hours: 1, minutes: 59));
        expect(checks, hasLength(1));
        async.elapse(const Duration(hours: 2, minutes: 1));
        expect(checks, [CheckTrigger.fallback, CheckTrigger.fallback]);
        s.stop();
        async.elapse(const Duration(hours: 10));
        expect(checks.length, 2);
      });
    });

    test('evento respeita o intervalo mínimo; manual e aviso não', () {
      fakeAsync((async) {
        final checks = <CheckTrigger>[];
        final s = UpdateCheckScheduler(
          onCheck: (t) async => checks.add(t),
          now: () => async.getClock(DateTime(2026)).now(),
        )..start();
        s.trigger(CheckTrigger.startup);
        async.flushMicrotasks();
        s.trigger(CheckTrigger.taskFinished);
        async.flushMicrotasks();
        s.trigger(CheckTrigger.manual);
        async.flushMicrotasks();
        s.trigger(CheckTrigger.realtimeHint);
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 2));
        s.trigger(CheckTrigger.taskPaused);
        async.flushMicrotasks();
        expect(checks, [
          CheckTrigger.startup,
          CheckTrigger.manual,
          CheckTrigger.realtimeHint,
          CheckTrigger.taskPaused,
        ]);
      });
    });

    test('checagens simultâneas se juntam (uma rodando, uma na fila)', () {
      fakeAsync((async) {
        final checks = <CheckTrigger>[];
        final s = UpdateCheckScheduler(
          onCheck: (t) async {
            checks.add(t);
            await Future<void>.delayed(const Duration(seconds: 10));
          },
          now: () => async.getClock(DateTime(2026)).now(),
        )..start();
        s.trigger(CheckTrigger.manual);
        s.trigger(CheckTrigger.realtimeHint);
        s.trigger(CheckTrigger.manual);
        s.trigger(CheckTrigger.realtimeHint);
        async.elapse(const Duration(seconds: 30));
        expect(checks, [CheckTrigger.manual, CheckTrigger.realtimeHint]);
      });
    });

    test('erro na checagem não derruba o agendador', () {
      fakeAsync((async) {
        var calls = 0;
        final s = UpdateCheckScheduler(
          onCheck: (t) async {
            calls++;
            throw StateError('falhou');
          },
          now: () => async.getClock(DateTime(2026)).now(),
        )..start();
        s.trigger(CheckTrigger.manual);
        async.flushMicrotasks();
        s.trigger(CheckTrigger.manual);
        async.flushMicrotasks();
        expect(calls, 2);
      });
    });

    test('antes de start não checa', () {
      fakeAsync((async) {
        var calls = 0;
        final s = UpdateCheckScheduler(onCheck: (t) async => calls++);
        s.trigger(CheckTrigger.manual);
        async.elapse(const Duration(hours: 5));
        expect(calls, 0);
      });
    });
  });

  group('ReleaseHintListener', () {
    late TestServer server;
    setUp(() async => server = await TestServer.start());
    tearDown(() async => server.close());

    Future<void> sse(HttpRequest r, List<String> events,
        {Future<void>? holdOpen}) async {
      // Sem isso o HttpServer do Dart segura os eventos até fechar.
      r.response.bufferOutput = false;
      r.response.headers.contentType =
          ContentType('text', 'event-stream', charset: 'utf-8');
      for (final e in events) {
        r.response.write(e);
        await r.response.flush();
      }
      if (holdOpen != null) await holdOpen;
      await r.response.close();
    }

    String put(Object data, {String path = '/'}) =>
        'event: put\ndata: ${jsonEncode({'path': path, 'data': data})}\n\n';

    test('emite a versão do put inicial e do patch', () async {
      final hold = Completer<void>();
      server.routes['/releases/app/stable.json'] = (r) => sse(
          r,
          [
            put({'version': '1.0.0', 'published_at': 'x'}),
            'event: keep-alive\ndata: null\n\n',
            put('1.1.0', path: '/version'),
          ],
          holdOpen: hold.future);
      final listener = ReleaseHintListener(
        url: server.url('/releases/app/stable.json'),
        allowHttpForTesting: true,
      )..start();
      final hints = await listener.hints.take(2).toList();
      expect(hints.map((h) => h.version), ['1.0.0', '1.1.0']);
      expect(listener.isConnected, isTrue);
      hold.complete();
      await listener.dispose();
    });

    test('reconecta quando o servidor fecha a conexão', () async {
      var connections = 0;
      server.routes['/r.json'] = (r) {
        connections++;
        return sse(r, [
          put({'version': '1.0.$connections'})
        ]);
      };
      final listener = ReleaseHintListener(
        url: server.url('/r.json'),
        allowHttpForTesting: true,
        delay: (_) async {},
      )..start();
      final hints = await listener.hints.take(3).toList();
      expect(hints.map((h) => h.version), ['1.0.1', '1.0.2', '1.0.3']);
      await listener.dispose();
    });

    test('sem dados por idleTimeout (aparelho dormiu): reconecta', () async {
      var connections = 0;
      final hold = Completer<void>();
      server.routes['/r.json'] = (r) {
        connections++;
        return sse(
            r,
            [
              put({'version': '1.0.$connections'})
            ],
            holdOpen: hold.future);
      };
      final listener = ReleaseHintListener(
        url: server.url('/r.json'),
        allowHttpForTesting: true,
        idleTimeout: const Duration(milliseconds: 200),
        delay: (_) async {},
      )..start();
      final hints = await listener.hints.take(2).toList();
      expect(hints.map((h) => h.version), ['1.0.1', '1.0.2']);
      hold.complete();
      await listener.dispose();
    });

    test('exige https fora do modo de teste', () {
      expect(
          () => ReleaseHintListener(
              url: Uri.parse('http://x.firebaseio.com/a.json')),
          throwsArgumentError);
    });
  });

  group('aparelho e urgência', () {
    const normal = UrgencyPolicy(
        downloadInBackground: false,
        allowMeteredDownload: false,
        minBatteryPercent: 30);
    final critical = const UrgencyPolicies().critical;

    test('desconhecido (desktop sem bateria) não bloqueia', () {
      expect(downloadBlockers(const DeviceStatus(), normal, 100), isEmpty);
      expect(installBlockers(const DeviceStatus(), normal), isEmpty);
    });

    test('bateria baixa bloqueia só fora do carregador', () {
      const low = DeviceStatus(batteryPercent: 20, charging: false);
      expect(installBlockers(low, normal).single.code, BlockerCodes.lowBattery);
      expect(installBlockers(low, critical), isEmpty); // crítica aceita 15%
      expect(
          installBlockers(
              const DeviceStatus(batteryPercent: 5, charging: true), normal),
          isEmpty);
    });

    test('rede limitada bloqueia download só na normal', () {
      const metered = DeviceStatus(metered: true);
      expect(downloadBlockers(metered, normal, 100).single.code,
          BlockerCodes.meteredConnection);
      expect(downloadBlockers(metered, critical, 100), isEmpty);
    });

    test('espaço livre precisa ser 3× o instalador', () {
      expect(
          downloadBlockers(const DeviceStatus(freeDiskBytes: 299), normal, 100)
              .single
              .code,
          BlockerCodes.lowDiskSpace);
      expect(
          downloadBlockers(const DeviceStatus(freeDiskBytes: 300), normal, 100),
          isEmpty);
    });

    test('espaço livre real no Windows', () {
      final free = windowsFreeDiskBytes(Directory.systemTemp.path);
      if (Platform.isWindows) {
        expect(free, greaterThan(0));
      } else {
        expect(free, isNull);
      }
    }, testOn: 'vm');

    test('falha ao ler a bateria vira desconhecido', () async {
      final probe = DeviceProbe(
        batteryPercent: () async => throw StateError('sem plugin'),
        freeDiskBytes: (_) => null,
      );
      final s = await probe.read(Directory.systemTemp);
      expect(s.batteryPercent, isNull);
    });

    test('adiar: urgente 2 vezes ou 30 min; crítica nunca; normal livre', () {
      final t0 = DateTime(2026, 12, 8, 10);
      final urgent = const UrgencyPolicies().urgent;
      var p = PostponeTracker.forVersion('1.1.0', t0);
      expect(p.canPostpone(urgent, t0), isTrue);
      p = p.postponed().postponed();
      expect(p.canPostpone(urgent, t0), isFalse);
      expect(
          PostponeTracker.forVersion('1.1.0', t0)
              .canPostpone(urgent, t0.add(const Duration(minutes: 30))),
          isFalse);
      expect(p.canPostpone(critical, t0), isFalse);
      expect(p.postponed().postponed().canPostpone(normal, t0), isTrue);
    });

    test('adiar persiste e zera em versão nova', () {
      final t0 = DateTime.utc(2026, 12, 8, 10);
      final p = PostponeTracker.forVersion('1.1.0', t0).postponed();
      final restored =
          PostponeTracker.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(restored!.count, 1);
      expect(
          PostponeTracker.forVersion('1.1.0', t0, previous: restored).count, 1);
      expect(
          PostponeTracker.forVersion('1.2.0', t0, previous: restored).count, 0);
      expect(PostponeTracker.fromJson('lixo'), isNull);
    });

    test('prazo de adiar só começa quando o aviso aparece', () {
      final t0 = DateTime.utc(2026, 12, 8, 10);
      final urgent = const UrgencyPolicies().urgent;
      // Achou a versão, mas o download demorou 2 h (ex.: bateria baixa).
      final pending = PostponeTracker.pending('1.1.0');
      expect(pending.firstPromptAt, isNull);
      final late = t0.add(const Duration(hours: 2));
      expect(pending.canPostpone(urgent, late), isTrue);
      // O aviso aparece agora: o prazo de 30 min conta daqui.
      final shown = pending.prompted(late);
      expect(shown.firstPromptAt, late);
      expect(shown.prompted(late.add(const Duration(minutes: 5))).firstPromptAt,
          late); // só a primeira vez
      expect(
          shown.canPostpone(urgent, late.add(const Duration(minutes: 29))),
          isTrue);
      expect(
          shown.canPostpone(urgent, late.add(const Duration(minutes: 30))),
          isFalse);
      // Mesmo sem aviso, o limite de vezes vale; e a versão nova zera.
      expect(pending.postponed().postponed().canPostpone(urgent, late),
          isFalse);
      expect(
          PostponeTracker.pending('1.1.0', previous: shown).firstPromptAt, late);
      expect(PostponeTracker.pending('1.2.0', previous: shown).firstPromptAt,
          isNull);
      // Persiste sem a data enquanto não apareceu (e lê o formato antigo).
      final json = jsonDecode(jsonEncode(pending.toJson())) as Map;
      expect(json.containsKey('first_prompt_at'), isFalse);
      expect(PostponeTracker.fromJson(json)!.firstPromptAt, isNull);
      expect(
          PostponeTracker.fromJson({
            'version': '1.1.0',
            'first_prompt_at': 'não é data',
            'count': 0
          }),
          isNull);
    });
  });
}
