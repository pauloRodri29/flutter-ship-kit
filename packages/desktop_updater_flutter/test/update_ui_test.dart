import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// "GitHub" falso: devolve o manifesto assinado em memória.
class _FakeFetcher extends ManifestFetcher {
  Uint8List manifest = Uint8List(0);
  String signature = '';
  bool offline = false;
  @override
  Future<({Uint8List manifest, String signature})> fetch(
      UpdaterConfig config) async {
    if (offline) throw const SocketException('sem internet');
    return (manifest: manifest, signature: signature);
  }
}

/// Download falso: grava o instalador direto no destino.
class _FakeDownloader extends InstallerDownloader {
  final List<int> bytes;
  _FakeDownloader(this.bytes);
  @override
  Future<File> download(InstallerAsset asset, File target,
      {void Function(DownloadProgress)? onProgress,
      CancelToken? cancel}) async {
    onProgress?.call(DownloadProgress(bytes.length ~/ 2, bytes.length));
    await target.parent.create(recursive: true);
    return target.writeAsBytes(bytes);
  }
}

class _FakeLauncher extends InstallerLauncher {
  final launched = <List<String>>[];
  @override
  Future<void> launch(File installer, List<String> arguments) async =>
      launched.add(arguments);
}

void main() {
  final installer = List<int>.generate(4096, (i) => i % 256);
  final texts = UpdateTexts.pt(appName: 'Demo');

  late Directory dir;
  late SimpleKeyPair pair;
  late String publicKey;
  late _FakeFetcher fetcher;
  late _FakeLauncher launcher;
  late MemoryUpdateStorage storage;
  late int exits;

  setUpAll(() async {
    pair = await Ed25519().newKeyPair();
    publicKey = base64.encode((await pair.extractPublicKey()).bytes);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kit_update_ui_');
    fetcher = _FakeFetcher();
    launcher = _FakeLauncher();
    storage = MemoryUpdateStorage();
    exits = 0;
  });

  tearDown(() => dir.delete(recursive: true));

  Future<void> publish(String urgency,
      {List<Map<String, String>> warnings = const [],
      bool? autoOpen,
      String version = '1.1.0',
      int build = 9,
      List<Map<String, Object>> history = const []}) async {
    final m = {
      'schema': 1,
      'app_id': 'com.example.demo',
      'channel': 'stable',
      'version': version,
      'build': build,
      'urgency': urgency,
      if (autoOpen != null) 'auto_open': autoOpen,
      'min_supported_version': null,
      'published_at': '2026-12-08T12:00:00.000Z',
      'installers': {
        'x64': {
          'url':
              'https://github.com/dono/dist/releases/download/v$version/Demo-Setup-$version.exe',
          'size': installer.length,
          'sha256': sha256.convert(installer).toString(),
        },
      },
      'notes': ['Correção na sincronização de tarefas'],
      'warnings': warnings,
      if (history.isNotEmpty) 'history': history,
    };
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(m)));
    fetcher
      ..manifest = bytes
      ..signature =
          base64.encode((await Ed25519().sign(bytes, keyPair: pair)).bytes);
  }

  UpdateController controller(
          {String version = '1.0.0',
          int build = 8,
          List<UpdateCriterion> criteria = const [],
          UpdateSteps? steps,
          InstallerLauncher? using,
          AndroidInstaller android = const AndroidInstaller()}) =>
      UpdateController.test(
        (appBlockers, exitApp) => DesktopUpdater(
          config: UpdaterConfig(
            appId: 'com.example.demo',
            channel: 'stable',
            manifestUrl: Uri.parse(
                'https://github.com/dono/dist/releases/latest/download/version.json'),
            publicKeys: [publicKey],
            allowedInstallerPrefixes: [
              'https://github.com/dono/dist/releases/download/'
            ],
            currentVersion: version,
            currentBuild: build,
            downloadDir: dir,
          ),
          device: DeviceProbe(freeDiskBytes: (_) => 1 << 40),
          appBlockers: appBlockers,
          fetcher: fetcher,
          downloader: _FakeDownloader(installer),
          launcher: using ?? launcher,
          exitApp: exitApp,
        ),
        storage: storage,
        version: version,
        buildNumber: build,
        criteria: criteria,
        steps: steps,
        exitProcess: () => exits++,
        android: android,
      );

  Future<void> pumpApp(WidgetTester tester, UpdateController c) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) =>
          UpdateOverlay(controller: c, texts: texts, child: child!),
      home: const Scaffold(
        body: Column(children: [Text('tela do app'), UpdateFooter()]),
      ),
    ));
    await tester.pump();
  }

  /// IO de verdade (arquivos, criptografia) fora do relógio falso.
  Future<void> run(WidgetTester tester, Future<void> Function() action) async {
    await tester.runAsync(() async {
      await action();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester, UpdateController c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  }

  bool enabled(WidgetTester tester, String label) {
    final button = find.ancestor(
        of: find.text(label), matching: find.byType(FilledButton));
    return tester.widget<FilledButton>(button.first).onPressed != null;
  }

  testWidgets('auto_open: abre, mostra versões e notas, baixa e instala',
      (tester) async {
    await publish('normal', autoOpen: true);
    final calls = <String>[];
    final c = controller(
      steps: UpdateSteps(
        beforeInstall: [
          UpdateStep('Backup', () async => calls.add('backup')),
          UpdateStep('Fechar fila', () async => calls.add('fecha fila')),
        ],
        beforeExit: [
          UpdateStep('Fechar banco', () async => calls.add('fecha banco'))
        ],
      ),
    );
    await pumpApp(tester, c);
    expect(find.text('Nova atualização do Demo'), findsNothing);

    await run(tester, c.checkNow);
    expect(c.modalOpen, isTrue);
    expect(find.text('Nova atualização do Demo'), findsOneWidget);
    expect(find.text('1.0.0+8'), findsOneWidget);
    expect(find.text('1.1.0+9'), findsOneWidget);
    expect(find.textContaining('Correção na sincronização'), findsOneWidget);
    expect(find.text('Lembrar mais tarde'), findsOneWidget);

    await run(tester, c.download);
    expect(find.text('Atualização baixada e pronta para instalar'),
        findsOneWidget);
    expect(enabled(tester, 'Atualizar agora'), isTrue);

    await run(tester, c.install);
    expect(c.lastError, isNull);
    expect(launcher.launched.single, contains('/SILENT'));
    expect(calls, ['backup', 'fecha fila', 'fecha banco']);
    expect(exits, 1);
    await finish(tester, c);
  });

  testWidgets(
      'etapa antes de instalar falhou: não instala nem guarda "Novidades"',
      (tester) async {
    await publish('normal', autoOpen: true);
    final c = controller(
      steps: UpdateSteps(beforeInstall: [
        UpdateStep('Backup dos dados', () async => throw 'disco cheio'),
      ]),
    );
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await run(tester, c.download);
    await run(tester, c.install);
    expect(launcher.launched, isEmpty);
    expect(c.lastError, contains('disco cheio'));
    expect(c.failedStep, 'Backup dos dados');
    expect(find.textContaining('Não foi possível concluir "Backup dos dados"'),
        findsOneWidget);
    expect(storage.read('whats_new'), isNull);
    expect(find.text('Tentar novamente'), findsOneWidget);
    await finish(tester, c);
  });

  testWidgets(
      'critério recusado tem ação de correção; "acknowledge" pede ciência',
      (tester) async {
    await publish('normal');
    var queue = 3;
    var online = false;
    final c = controller(criteria: [
      UpdateCriterion(
        id: 'fila_vazia',
        label: 'Tarefas sincronizadas',
        check: () async => queue == 0
            ? Criterion.pass()
            : Criterion.fail('$queue aguardando envio'),
        fix: CriterionAction('Sincronizar agora', () async {
          if (online) queue = 0;
        }),
      ),
      UpdateCriterion(
        id: 'itens_guardados',
        label: 'Itens guardados',
        check: () async =>
            Criterion.acknowledge('2 continuam guardados após atualizar'),
      ),
    ]);
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    c.openModal();
    await run(tester, c.download);

    expect(find.text('Antes de atualizar'), findsOneWidget);
    expect(
        find.text('Tarefas sincronizadas: 3 aguardando envio'), findsOneWidget);
    expect(find.text('Itens guardados: 2 continuam guardados após atualizar'),
        findsOneWidget);
    expect(find.text('Sincronizar agora'), findsOneWidget);
    expect(enabled(tester, 'Atualizar agora'), isFalse);
    expect(c.criteriaStates.map((s) => s.result.status), [
      CriterionStatus.fail,
      CriterionStatus.acknowledge,
    ]);

    // offline: a ação roda, mas o critério continua recusado
    await run(tester, () => c.runFix('fila_vazia'));
    expect(
        find.text('Tarefas sincronizadas: 3 aguardando envio'), findsOneWidget);

    online = true;
    await run(tester, () => c.runFix('fila_vazia'));
    expect(find.text('Tarefas sincronizadas'), findsOneWidget); // ✓
    expect(find.text('Sincronizar agora'), findsNothing);
    expect(enabled(tester, 'Atualizar agora'), isFalse); // falta ciência

    await tester.tap(find.text('Estou ciente'));
    await tester.pump();
    expect(c.acknowledged, isTrue);
    expect(enabled(tester, 'Atualizar agora'), isTrue);
    await finish(tester, c);
  });

  testWidgets('critério recusado impede abrir sozinho e instalar',
      (tester) async {
    await publish('normal', autoOpen: true);
    var running = true;
    final c = controller(criteria: [
      UpdateCriterion(
        id: 'nada_rodando',
        label: 'Nenhuma tarefa rodando',
        check: () async => running
            ? Criterion.fail('pause ou conclua a tarefa')
            : Criterion.pass(),
      ),
    ]);
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    expect(c.hasUpdate, isTrue);
    expect(c.modalOpen, isFalse);

    c.openModal();
    await run(tester, c.download);
    expect(find.text('Nenhuma tarefa rodando: pause ou conclua a tarefa'),
        findsOneWidget);
    await run(tester, c.install);
    expect(launcher.launched, isEmpty);

    running = false;
    await run(tester, c.refreshBlockers);
    expect(enabled(tester, 'Atualizar agora'), isTrue);
    await finish(tester, c);
  });

  testWidgets('critério com erro ou sem resposta conta como recusado',
      (tester) async {
    await publish('normal');
    final c = controller(criteria: [
      UpdateCriterion(
        id: 'banco',
        label: 'Banco',
        check: () async => throw StateError('banco fechado'),
      ),
      UpdateCriterion(
        id: 'servidor',
        label: 'Servidor',
        timeout: const Duration(milliseconds: 20),
        check: () => Completer<CriterionResult>().future,
      ),
    ]);
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    c.openModal();
    await run(tester, c.download);
    expect(find.text('Banco: não foi possível verificar'), findsOneWidget);
    expect(find.text('Servidor: não respondeu a tempo'), findsOneWidget);
    expect(enabled(tester, 'Atualizar agora'), isFalse);
    // timeout de reavaliações disparadas no relógio falso do teste
    await tester.pump(const Duration(milliseconds: 50));
    await finish(tester, c);
  });

  testWidgets('ação automática roda sozinha; critério entra e sai em execução',
      (tester) async {
    await publish('normal');
    var synced = false;
    var fixes = 0;
    final c = controller(criteria: [
      UpdateCriterion(
        id: 'fila_vazia',
        label: 'Fila vazia',
        check: () async =>
            synced ? Criterion.pass() : Criterion.fail('pendente'),
        fix: CriterionAction('Sincronizar agora', () async {
          fixes++;
          synced = true;
        }, auto: true),
      ),
    ]);
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    c.openModal();
    await run(tester, c.download);
    expect(fixes, 1);
    expect(enabled(tester, 'Atualizar agora'), isTrue);

    c.addCriterion(UpdateCriterion(
      id: 'impressora',
      label: 'Impressora livre',
      check: () async => Criterion.fail('imprimindo'),
    ));
    await run(tester, c.refreshBlockers);
    expect(find.text('Impressora livre: imprimindo'), findsOneWidget);
    expect(enabled(tester, 'Atualizar agora'), isFalse);

    c.removeCriterion('impressora');
    await run(tester, c.refreshBlockers);
    expect(find.textContaining('Impressora'), findsNothing);
    expect(enabled(tester, 'Atualizar agora'), isTrue);
    await finish(tester, c);
  });

  test('id de critério repetido é recusado', () {
    UpdateCriterion criterion() => UpdateCriterion(
        id: 'a', label: 'A', check: () async => Criterion.pass());
    expect(
        () => UpdateController(
            storage: MemoryUpdateStorage(),
            criteria: [criterion(), criterion()]),
        throwsArgumentError);
  });

  testWidgets('textos lidos na hora acompanham a troca de idioma',
      (tester) async {
    await publish('normal');
    var lang = 'pt';
    String t(String pt, String en) => lang == 'pt' ? pt : en;
    final c = controller(criteria: [
      UpdateCriterion(
        id: 'fila_vazia',
        labelOf: () => t('Fila vazia', 'Empty queue'),
        check: () async => Criterion.fail(t('pendente', 'pending')),
        fix: CriterionAction.of(() => t('Sincronizar', 'Sync'), () async {}),
      ),
    ]);
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    c.openModal();
    await run(tester, c.download);
    expect(find.text('Fila vazia: pendente'), findsOneWidget);
    expect(find.text('Sincronizar'), findsOneWidget);

    lang = 'en';
    await run(tester, c.refreshBlockers);
    expect(find.text('Empty queue: pending'), findsOneWidget);
    expect(find.text('Sync'), findsOneWidget);
    expect(UpdateStep.of(() => t('Backup', 'Backup'), () async {}).label,
        'Backup');
    await finish(tester, c);
  });

  testWidgets('lembrar mais tarde fecha, grava e não reabre', (tester) async {
    await publish('normal', autoOpen: true);
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await tester.tap(find.text('Lembrar mais tarde'));
    await tester.pump();
    expect(c.modalOpen, isFalse);
    expect(storage.read('postpone'), isNotNull);
    await run(tester, c.checkNow);
    expect(c.modalOpen, isFalse);
    expect(c.hasUpdate, isTrue);
    await finish(tester, c);
  });

  testWidgets('urgente: o prazo de adiar começa quando o modal aparece',
      (tester) async {
    await publish('urgent');
    // Achada há tempo, mas o aviso nunca apareceu (ex.: download barrado).
    storage.values['postpone'] = {'version': '1.1.0', 'count': 0};
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await run(tester, () async {}); // download em segundo plano
    expect(c.state, isA<UpdateReady>());
    expect(c.modalOpen, isTrue);
    expect(c.canPostpone, isTrue);
    expect(find.text('Lembrar mais tarde'), findsOneWidget);
    expect(find.text(texts.subtitle), findsOneWidget);
    final saved = storage.read('postpone')! as Map;
    final first = DateTime.parse('${saved['first_prompt_at']}');
    expect(DateTime.now().difference(first).inMinutes, lessThan(1));
    await finish(tester, c);
  });

  testWidgets('urgente sem adiamentos: diz que o prazo acabou (não trava)',
      (tester) async {
    await publish('urgent');
    storage.values['postpone'] = {
      'version': '1.1.0',
      'first_prompt_at': DateTime.now()
          .subtract(const Duration(minutes: 31))
          .toUtc()
          .toIso8601String(),
      'count': 1,
    };
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await run(tester, () async {});
    expect(c.modalOpen, isTrue);
    expect(c.canPostpone, isFalse);
    expect(c.blocksNewWork, isFalse);
    expect(find.text('Lembrar mais tarde'), findsNothing);
    expect(find.text(texts.postponeExpiredSubtitle!), findsOneWidget);
    expect(find.text(texts.requiredSubtitle), findsNothing);
    await finish(tester, c);
  });

  test('textos sem postponeExpiredSubtitle (montados à mão) continuam valendo',
      () {
    final custom = UpdateTexts.pt().copyWith(title: 'X');
    expect(custom.postponeExpiredSubtitle,
        UpdateTexts.pt().postponeExpiredSubtitle);
    expect(UpdateTexts.en().postponeExpiredSubtitle, isNotNull);
  });

  testWidgets('crítica: baixa sozinha, não deixa adiar, trava trabalho e conta',
      (tester) async {
    await publish('critical');
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await run(tester, () async {}); // download em segundo plano
    expect(c.state, isA<UpdateReady>());
    expect(c.modalOpen, isTrue);
    expect(c.canPostpone, isFalse);
    expect(c.blocksNewWork, isTrue);
    expect(find.text('Lembrar mais tarde'), findsNothing);
    expect(find.text(texts.requiredSubtitle), findsOneWidget);
    expect(c.countdown, 60);
    expect(find.text('Instalando automaticamente em 60 s'), findsOneWidget);
    await finish(tester, c);
  });

  testWidgets('aviso "check" exige confirmação', (tester) async {
    await publish('normal', autoOpen: true, warnings: [
      {'level': 'check', 'text': 'Confira o leitor de código de barras'},
    ]);
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    await run(tester, c.download);
    expect(find.textContaining('Confira o leitor'), findsOneWidget);
    expect(find.text(texts.releaseCheck), findsOneWidget);
    expect(enabled(tester, 'Atualizar agora'), isFalse);
    await tester.tap(find.text('Estou ciente'));
    await tester.pump();
    expect(enabled(tester, 'Atualizar agora'), isTrue);
    await finish(tester, c);
  });

  testWidgets('manifesto adulterado: nada abre', (tester) async {
    await publish('critical');
    fetcher.signature = base64.encode(List.filled(64, 1));
    final c = controller();
    await pumpApp(tester, c);
    await run(tester, c.checkNow);
    expect(c.state, isA<UpdateFailed>());
    expect(c.hasUpdate, isFalse);
    expect(c.modalOpen, isFalse);
    await finish(tester, c);
  });

  group('rodapé', () {
    testWidgets('sem auto_open: não abre sozinho; botão pulsa e abre o modal',
        (tester) async {
      await publish('normal');
      final c = controller();
      await pumpApp(tester, c);
      expect(find.text('Verificar atualização'), findsOneWidget);
      expect(find.text('Versão 1.0.0+8'), findsOneWidget);

      await run(tester, c.checkNow);
      expect(c.modalOpen, isFalse);
      expect(find.text('Atualização disponível'), findsOneWidget);

      double scale() => tester
          .widget<Transform>(find
              .ancestor(
                  of: find.byKey(const ValueKey('update-footer-available')),
                  matching: find.byType(Transform))
              .first)
          .transform
          .getMaxScaleOnAxis();
      final before = scale();
      await tester.pump(const Duration(milliseconds: 375));
      expect(scale(), greaterThan(before));

      await tester.tap(find.text('Atualização disponível'));
      await tester.pump();
      expect(c.modalOpen, isTrue);
      await finish(tester, c);
    });

    testWidgets('o texto acompanha o download', (tester) async {
      await publish('normal');
      final c = controller();
      await pumpApp(tester, c);
      await run(tester, c.checkNow);
      await run(tester, c.download);
      expect(find.text('Pronta para instalar'), findsOneWidget);
      await finish(tester, c);
    });

    testWidgets('verificar: já está na última versão', (tester) async {
      await publish('normal', version: '1.0.0', build: 8);
      final c = controller();
      await pumpApp(tester, c);
      await run(tester, c.checkForUpdates);
      expect(c.manualCheck, ManualCheck.upToDate);
      expect(find.text('Você está na versão mais recente'), findsOneWidget);
      await finish(tester, c);
    });

    testWidgets('verificar: sem internet', (tester) async {
      fetcher.offline = true;
      final c = controller();
      await pumpApp(tester, c);
      await run(tester, c.checkForUpdates);
      expect(find.text('Não foi possível verificar'), findsOneWidget);
      await finish(tester, c);
    });

    testWidgets('verificar: achou versão nova abre o modal', (tester) async {
      await publish('normal');
      final c = controller();
      await pumpApp(tester, c);
      await run(tester, c.checkForUpdates);
      expect(c.modalOpen, isTrue);
      await finish(tester, c);
    });
  });

  group('novidades', () {
    testWidgets('grava antes de instalar e mostra ao reabrir na versão nova',
        (tester) async {
      await publish('normal', autoOpen: true);
      final old = controller();
      await pumpApp(tester, old);
      await run(tester, old.checkNow);
      await run(tester, old.download);
      await run(tester, old.install);
      expect(storage.read('whats_new'), {
        'version': '1.1.0',
        'build': 9,
        'notes': ['Correção na sincronização de tarefas'],
        'previous': '1.0.0',
      });
      await finish(tester, old);

      // o instalador reabriu o app já na 1.1.0+9
      await publish('normal', version: '1.1.0', build: 9);
      final updated = controller(version: '1.1.0', build: 9);
      await pumpApp(tester, updated);
      expect(find.text('Novidades da versão 1.1.0'), findsOneWidget);
      await tester.tap(find.text('Entendi'));
      await tester.pump();
      expect(find.text('Novidades da versão 1.1.0'), findsNothing);
      expect(storage.read('whats_new'), isNull);
      await finish(tester, updated);
    });

    testWidgets('versões puladas: modal recolhido, crítica e novidades',
        (tester) async {
      await publish('normal', autoOpen: true, history: [
        {
          'version': '1.0.5',
          'urgency': 'critical',
          'notes': ['Correção grave da 1.0.5'],
          'warnings': [
            {'level': 'check', 'text': 'Confira o leitor'},
          ],
        },
        {
          'version': '0.9.0',
          'urgency': 'normal',
          'notes': ['Já instalada'],
          'warnings': [],
        },
      ]);
      final old = controller();
      await pumpApp(tester, old);
      await run(tester, old.checkNow);
      expect(old.modalOpen, isTrue);
      expect(old.canPostpone, isFalse); // a 1.0.5 pulada era critical
      expect(find.text('Inclui uma correção crítica da versão 1.0.5'),
          findsOneWidget);
      expect(find.text('Versões anteriores (1)'), findsOneWidget);
      expect(find.text('Mudanças desde a versão 1.0.0'), findsOneWidget);
      expect(find.text('•  Correção grave da 1.0.5'), findsNothing);
      await tester.tap(find.text('Versões anteriores (1)'));
      await tester.pump();
      expect(find.text('•  Correção grave da 1.0.5'), findsOneWidget);
      expect(find.text('Crítica'), findsOneWidget);
      expect(find.textContaining('Já instalada'), findsNothing);

      // O check da pulada é só leitura: instala sem "Estou ciente".
      await run(tester, old.download);
      await run(tester, old.install);
      expect(launcher.launched, hasLength(1));
      expect((storage.read('whats_new') as Map)['history'], [
        {
          'version': '1.0.5',
          'notes': ['Correção grave da 1.0.5'],
        },
      ]);
      await finish(tester, old);

      await publish('normal', version: '1.1.0', build: 9);
      final updated = controller(version: '1.1.0', build: 9);
      await pumpApp(tester, updated);
      expect(find.text('Novidades da versão 1.1.0'), findsOneWidget);
      expect(find.text('Versões anteriores (1)'), findsOneWidget);
      await finish(tester, updated);
    });

    testWidgets('instalação falhou (reabriu na versão antiga): descarta',
        (tester) async {
      await storage.write('whats_new', {
        'version': '1.1.0',
        'build': 9,
        'notes': ['x'],
      });
      final c = controller();
      await pumpApp(tester, c);
      expect(c.whatsNew, isNull);
      expect(storage.read('whats_new'), isNull);
      await finish(tester, c);
    });

    testWidgets('instalação bloqueada não deixa registro', (tester) async {
      await publish('normal', autoOpen: true);
      var running = false;
      final c = controller(criteria: [
        UpdateCriterion(
          id: 'nada_rodando',
          label: 'Nada rodando',
          check: () async =>
              running ? Criterion.fail('rodando') : Criterion.pass(),
        ),
      ]);
      await pumpApp(tester, c);
      await run(tester, c.checkNow);
      await run(tester, c.download);
      running = true;
      await run(tester, c.install);
      expect(launcher.launched, isEmpty);
      expect(storage.read('whats_new'), isNull);
      await finish(tester, c);
    });
  });

  group('desligado', () {
    testWidgets('sem configuração: rodapé mostra só a versão', (tester) async {
      final c = UpdateController(storage: MemoryUpdateStorage());
      await tester.runAsync(() => c.start(UpdateSettings(
            appId: 'com.example.demo',
            dataFolder: 'Demo',
            distRepo: '',
            channel: 'stable',
            publicKeys: const [],
            version: '1.0.0',
            build: 8,
          )));
      await pumpApp(tester, c);
      expect(c.enabled, isFalse);
      expect(find.text('Versão 1.0.0+8'), findsOneWidget);
      expect(find.text('Verificar atualização'), findsNothing);
      await finish(tester, c);
    });
  });

  group('Android', () {
    const channel = MethodChannel('test/desktop_updater_flutter/android');
    const android = AndroidInstaller(channel);
    late bool canInstall;
    late List<String> answers;
    late List<String> calls;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      canInstall = false;
      answers = [];
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'canInstall' => canInstall,
          'openInstallSettings' => true,
          // o Kotlin responde permissionRequired sem a permissão
          'install' => canInstall ? answers.removeAt(0) : 'permissionRequired',
          _ => null,
        };
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 300 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    test(
        'crítica: sem contagem; Permitir, volta com permissão e instala; '
        'cancelar mantém o app aberto e não roda beforeExit', () async {
      await publish('critical');
      var closed = 0;
      final c = controller(
        using: const AndroidInstallerLauncher(android),
        android: android,
        steps: UpdateSteps(
            beforeExit: [UpdateStep('Fechar banco', () async => closed++)]),
      );
      await c.checkNow();
      await until(() => c.state is UpdateReady);
      expect(c.installRequiresUserConfirmation, isTrue);
      expect(c.policy!.autoInstallCountdown, isNull);
      expect(c.countdown, isNull);
      expect(c.canPostpone, isFalse);

      // 1ª tentativa: sem permissão
      await c.install();
      expect(c.installAttempt, LaunchResult.permissionRequired);
      var view = UpdateModalView.from(c, texts);
      expect(view.primary!.label, texts.allowInstall);
      expect(view.status.text, texts.installPermissionNeeded);
      expect(view.restartNotice, texts.reopenNotice);

      // Permitir: abre a tela do sistema; voltou sem dar a permissão
      view.primary!.onTap!();
      await until(() => calls.contains('openInstallSettings'));
      await c.recheckInstallPermission();
      expect(calls.where((m) => m == 'install'), hasLength(1));

      // voltou com a permissão: instala sozinho; o usuário cancela
      canInstall = true;
      answers.add('canceled');
      await c.recheckInstallPermission();
      expect(calls.where((m) => m == 'install'), hasLength(2));
      expect(c.installAttempt, LaunchResult.canceled);
      view = UpdateModalView.from(c, texts);
      expect(view.primary!.label, texts.updateNow);
      expect(view.status.text, texts.installCanceled);

      // já não espera a permissão: voltar ao app não instala de novo
      await c.recheckInstallPermission();
      expect(calls.where((m) => m == 'install'), hasLength(2));

      // tenta de novo e instala
      answers.add('installed');
      await c.install();
      expect(c.state, isA<UpdateInstalling>());
      expect(exits, 0, reason: 'o Android encerra o app, não o kit');
      expect(closed, 0, reason: 'beforeExit não roda no Android');
      c.dispose();
    });
  });
}
