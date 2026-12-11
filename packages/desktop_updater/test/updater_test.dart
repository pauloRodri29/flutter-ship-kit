import 'dart:async';
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:test/test.dart';

import 'support.dart';

class FakeLauncher extends InstallerLauncher {
  final launched = <(String, List<String>)>[];
  Object? fail;
  @override
  Future<void> launch(File installer, List<String> arguments) async {
    if (fail != null) throw fail!;
    launched.add((installer.path, arguments));
  }
}

void main() {
  final installer = List<int>.generate(64 * 1024, (i) => i % 251);
  late TestKeys keys;
  late TestServer server;
  late Directory dir;
  late FakeLauncher launcher;
  late int exits;

  setUpAll(() async => keys = await TestKeys.create());

  setUp(() async {
    server = await TestServer.start();
    dir = await Directory.systemTemp.createTemp('du_updater_');
    launcher = FakeLauncher();
    exits = 0;
    server.routes['/dl/v1.1.0/App-Setup-1.1.0.exe'] =
        TestServer.file(installer);
  });

  tearDown(() async {
    await server.close();
    await dir.delete(recursive: true);
  });

  Future<void> publish({
    String version = '1.1.0',
    int build = 9,
    String urgency = 'normal',
    List<Map<String, String>> warnings = const [],
    Map<String, Object?> extra = const {},
    bool badSignature = false,
  }) async {
    final bytes = manifestBytes(
      version: version,
      build: build,
      urgency: urgency,
      warnings: warnings,
      extra: extra,
      installers: {
        'x64': {
          'url': server.url('/dl/v$version/App-Setup-$version.exe').toString(),
          'size': installer.length,
          'sha256': sha256Hex(installer),
        },
      },
    );
    final sig =
        await (badSignature ? await TestKeys.create() : keys).sign(bytes);
    server.routes['/latest/version.json'] = TestServer.bytes(bytes);
    server.routes['/latest/version.json.sig'] = TestServer.bytes(sig.codeUnits);
  }

  DesktopUpdater updater({
    AppBlockers? appBlockers,
    DeviceProbe device = const DeviceProbe(freeDiskBytes: _plenty),
  }) =>
      DesktopUpdater(
        config: testConfig(
          publicKey: keys.publicKey,
          manifestUrl: server.url('/latest/version.json'),
          prefixes: [server.url('/dl/').toString()],
          downloadDir: dir,
          allowHttp: true,
        ),
        device: device,
        appBlockers: appBlockers,
        downloader:
            InstallerDownloader(allowHttpForTesting: true, delay: (_) async {}),
        launcher: launcher,
        exitApp: () => exits++,
      );

  Future<UpdateState> settle(DesktopUpdater u) async {
    // espera o download em segundo plano terminar (ou falhar)
    for (var i = 0;
        i < 300 && u.state is! UpdateReady && u.state is! UpdateFailed;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return u.state;
  }

  test('versão igual: em dia e limpa instaladores antigos', () async {
    await publish(version: '1.0.0', build: 8);
    final old = File('${dir.path}/App-Setup-0.9.0.exe')..writeAsStringSync('x');
    final u = updater();
    expect(await u.check(), isA<UpdateUpToDate>());
    expect(old.existsSync(), isFalse);
  });

  test('normal: fica disponível e só baixa no clique', () async {
    await publish();
    final u = updater();
    final s = await u.check();
    expect(s, isA<UpdateAvailable>());
    expect(server.requests.where((r) => r.path.startsWith('/dl/')), isEmpty);

    final states = <UpdateState>[];
    final sub = u.states.listen(states.add);
    await u.download();
    await sub.cancel();
    expect(states.whereType<UpdateDownloading>(), isNotEmpty);
    expect(u.state, isA<UpdateReady>());
    expect(await (u.state as UpdateReady).installer.readAsBytes(), installer);
  });

  test('urgente: baixa sozinho em segundo plano', () async {
    await publish(urgency: 'urgent');
    final u = updater();
    await u.check();
    expect(await settle(u), isA<UpdateReady>());
  });

  test('urgente com pendências: baixa, mas não deixa instalar', () async {
    await publish(urgency: 'urgent');
    var pending = true;
    final u = updater(
      appBlockers: (_) async => [
        if (pending) const UpdateBlocker('pending_sync', data: {'count': 3})
      ],
    );
    await u.check();
    final ready = await settle(u) as UpdateReady;
    expect(ready.isBlocked, isTrue);
    await expectLater(u.install(), throwsA(isA<UpdateBlockedException>()));
    expect(launcher.launched, isEmpty);

    pending = false;
    await u.install();
    expect(launcher.launched.single.$2, contains('/SILENT'));
    expect(exits, 1);
  });

  test('normal em rede limitada: não baixa e mostra o motivo', () async {
    await publish();
    final u = updater(
        device: DeviceProbe(metered: () async => true, freeDiskBytes: _plenty));
    await u.check();
    await u.download();
    final s = u.state as UpdateAvailable;
    expect(s.blockers.single.code, BlockerCodes.meteredConnection);
    expect(server.requests.where((r) => r.path.startsWith('/dl/')), isEmpty);
  });

  test('aviso "check" exige confirmação', () async {
    await publish(warnings: [
      {'level': 'check', 'text': 'Confira o leitor'},
    ]);
    final u = updater();
    await u.check();
    await u.download();
    final ready = u.state as UpdateReady;
    expect(ready.isBlocked, isFalse);
    expect(ready.needsAcknowledgement, isTrue);
    await expectLater(u.install(), throwsA(isA<UpdateBlockedException>()));
    await u.install(acknowledged: true);
    expect(launcher.launched, hasLength(1));
  });

  test('versão pulada: urgência sobe, mas o check dela não bloqueia', () async {
    await publish(extra: {
      'history': [
        {
          'version': '1.0.5',
          'urgency': 'critical',
          'notes': ['Correção grave'],
          'warnings': [
            {'level': 'check', 'text': 'Confira o leitor'},
          ],
        },
      ],
    });
    final u = updater();
    await u.check();
    expect(u.candidate!.urgency, UpdateUrgency.critical);
    expect(u.policy, same(u.policies.critical));
    await u.download();
    final ready = u.state as UpdateReady;
    expect(ready.needsAcknowledgement, isFalse);
    await u.install();
    expect(launcher.launched, hasLength(1));
  });

  test('instalador alterado depois do download: não executa', () async {
    await publish();
    final u = updater();
    await u.check();
    await u.download();
    final file = (u.state as UpdateReady).installer;
    await file.writeAsBytes([...installer]..[0] ^= 1);
    await expectLater(u.install(), throwsStateError);
    expect(launcher.launched, isEmpty);
    expect(file.existsSync(), isFalse);
    expect(u.state, isA<UpdateAvailable>());
  });

  test('beforeLaunch falha (ex.: backup): não executa e volta a pronto',
      () async {
    await publish();
    final u = updater();
    await u.check();
    await u.download();
    await expectLater(
        u.install(beforeLaunch: () async => throw StateError('backup falhou')),
        throwsStateError);
    expect(launcher.launched, isEmpty);
    expect(exits, 0);
    expect(u.state, isA<UpdateReady>());
  });

  test('ordem: beforeLaunch roda antes do instalador', () async {
    await publish();
    final u = updater();
    await u.check();
    await u.download();
    final order = <String>[];
    await u.install(beforeLaunch: () async {
      order.add('before:${launcher.launched.length}');
    });
    expect(order, ['before:0']);
    expect(launcher.launched, hasLength(1));
  });

  test('assinatura inválida: recusado, nada baixado', () async {
    await publish(urgency: 'critical', badSignature: true);
    final u = updater();
    final s = await u.check();
    expect(
        s,
        isA<UpdateFailed>()
            .having((f) => f.kind, 'kind', UpdateErrorKind.rejected));
    await settle(u);
    expect(server.requests.where((r) => r.path.startsWith('/dl/')), isEmpty);
  });

  test('servidor fora: erro de rede', () async {
    final u = updater();
    expect(
        await u.check(),
        isA<UpdateFailed>()
            .having((f) => f.kind, 'kind', UpdateErrorKind.network));
  });

  test('instalador já baixado antes (app reiniciou): pronto sem baixar',
      () async {
    await publish();
    await File('${dir.path}/App-Setup-1.1.0.exe').writeAsBytes(installer);
    final u = updater();
    expect(await u.check(), isA<UpdateReady>());
    expect(server.requests.where((r) => r.path.startsWith('/dl/')), isEmpty);
  });

  test('reavaliação lenta não desfaz o download que terminou no meio',
      () async {
    await publish();
    var slow = false;
    final gate = Completer<void>();
    final entered = Completer<void>();
    final u = updater(appBlockers: (_) async {
      if (slow) {
        slow = false;
        entered.complete();
        await gate.future;
      }
      return const [];
    });
    await u.check();
    slow = true;
    final refreshing = u.refreshBlockers(); // fica esperando o gate
    // Só baixa depois que a reavaliação entrou no trecho lento. Sem isso,
    // sob carga o download chegava antes, pegava o gate e travava (timeout).
    await entered.future;
    await u.download();
    expect(u.state, isA<UpdateReady>());
    gate.complete();
    await refreshing;
    expect(u.state, isA<UpdateReady>());
  });

  test('checagens simultâneas viram uma só', () async {
    await publish();
    final u = updater();
    await Future.wait([u.check(), u.check(), u.check()]);
    expect(server.requests.where((r) => r.path == '/latest/version.json'),
        hasLength(1));
  });
}

int? _plenty(String _) => 1 << 40;
