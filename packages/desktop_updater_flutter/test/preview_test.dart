// Pré-visualização: cada cenário monta o modal, o "Novidades" e o ponto de
// acesso com a interface do projeto, e as ações mudam o cenário.
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');

  Widget overlay(BuildContext context, UpdateController c, Widget? child) =>
      UpdateOverlay(controller: c, texts: t, child: child!);

  Future<void> pumpPage(WidgetTester tester,
      {List<UpdateCriterion> criteria = const [], UpdateSteps? steps}) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: UpdatePreviewPage(
        overlay: overlay,
        criteria: criteria,
        steps: steps,
        version: '1.2.0',
        build: 14,
      ),
    ));
    await tester.pump();
  }

  Future<void> choose(WidgetTester tester, UpdatePreviewScenario s) async {
    await tester.tap(find.byKey(const ValueKey('update-preview-scenario')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.label).last);
    await tester.pumpAndSettle();
  }

  UpdatePreviewController controllerOf(WidgetTester tester) =>
      UpdateScope.of(tester.element(find.byType(UpdateAccess).first)).controller
          as UpdatePreviewController;

  testWidgets('todos os cenários montam, no Windows e no Android',
      (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    for (final platform in UpdatePreviewPlatform.values) {
      c.platform = platform;
      for (final s in UpdatePreviewScenario.values) {
        if (s.androidOnly && platform == UpdatePreviewPlatform.windows) {
          continue;
        }
        c.show(s);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$platform $s');
        // Com o modal fechado, o ponto de acesso também monta.
        c.modalOpen = false;
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$platform $s fechado');
      }
    }
    c.show(UpdatePreviewScenario.noUpdate);
    await tester.pumpAndSettle();
  });

  testWidgets('modal aberto conforme o cenário; a faixa só com ele fechado',
      (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    expect(c.scenario, UpdatePreviewScenario.available);
    expect(find.text(t.download), findsOneWidget);
    expect(find.byKey(const ValueKey('update-access-banner')), findsNothing);

    c.modalOpen = false;
    await tester.pump();
    expect(find.text(t.download), findsNothing);
    expect(find.byKey(const ValueKey('update-access-banner')), findsOneWidget);

    // Escolhe pelo menu, que fica fora do modal (clicável com ele aberto).
    c.modalOpen = true;
    await tester.pump();
    await choose(tester, UpdatePreviewScenario.noUpdate);
    expect(c.scenario, UpdatePreviewScenario.noUpdate);
    expect(find.byKey(const ValueKey('update-access-banner')), findsNothing);
    expect(find.text(t.checkUpdate), findsWidgets);
  });

  testWidgets('ações: baixar vai para o download; lembrar mais tarde fecha',
      (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    await tester.tap(find.text(t.download));
    await tester.pump();
    expect(c.scenario, UpdatePreviewScenario.downloading);
    expect(c.modalOpen, isTrue);
    expect(find.text(t.downloadingPercent(42)), findsWidgets);

    await tester.tap(find.text(t.updateLater));
    await tester.pump();
    expect(c.modalOpen, isFalse);
    expect(c.scenario, UpdatePreviewScenario.downloading);
  });

  testWidgets('verificar manualmente: verificando e depois atualizado',
      (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.noUpdate);
    await tester.pump();
    await c.checkForUpdates();
    expect(c.manualCheck, ManualCheck.checking);
    await tester.pump(const Duration(seconds: 2));
    expect(c.scenario, UpdatePreviewScenario.upToDate);
    expect(c.manualCheck, ManualCheck.upToDate);
  });

  testWidgets('bloqueada: critérios do projeto, com a correção',
      (tester) async {
    var fixed = 0;
    await pumpPage(tester, criteria: [
      UpdateCriterion(
        id: 'fila',
        label: 'Fila de envio vazia',
        check: () async => Criterion.pass(),
        fix: CriterionAction('Enviar agora', () async => fixed++),
      ),
      UpdateCriterion(
          id: 'guardados',
          label: 'Itens guardados',
          check: () async => Criterion.pass()),
    ]);
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.blocked);
    await tester.pump();
    expect(find.textContaining('Fila de envio vazia'), findsOneWidget);
    expect(find.textContaining('Itens guardados'), findsOneWidget);
    expect(c.criteriaStates.map((s) => s.result.status), [
      CriterionStatus.fail,
      CriterionStatus.acknowledge,
    ]);

    await c.runFix('fila');
    await tester.pump();
    expect(c.criteriaStates.first.result.passed, isTrue);
    // A pré-visualização não roda a ação do projeto.
    expect(fixed, 0);
  });

  testWidgets('etapa que falhou usa o nome da etapa do projeto',
      (tester) async {
    await pumpPage(tester,
        steps: UpdateSteps(beforeInstall: [
          UpdateStep('Backup do banco', () async {}),
        ]));
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.stepFailed);
    await tester.pump();
    expect(c.failedStep, 'Backup do banco');
    expect(find.text(t.stepFailed('Backup do banco')), findsOneWidget);
  });

  testWidgets('crítica: contagem só no Windows', (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.critical);
    expect(c.countdown, isNotNull);
    expect(c.canPostpone, isFalse);
    c.platform = UpdatePreviewPlatform.android;
    expect(c.scenario, UpdatePreviewScenario.critical);
    expect(c.countdown, isNull);
    expect(c.policy!.autoInstallCountdown, isNull);
  });

  testWidgets('Android: cenários de permissão e cancelamento só lá',
      (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    await tester.tap(find.byKey(const ValueKey('update-preview-scenario')));
    await tester.pumpAndSettle();
    expect(find.text(UpdatePreviewScenario.permission.label), findsNothing);
    await tester.tapAt(Offset.zero); // fecha o menu
    await tester.pumpAndSettle();

    // Com o modal aberto: os controles ficam fora dele.
    await tester.tap(find.text('Android'));
    await tester.pump();
    expect(c.platform, UpdatePreviewPlatform.android);
    expect(c.candidate!.architecture, androidArchitecture);

    await choose(tester, UpdatePreviewScenario.permission);
    expect(find.text(t.allowInstall), findsOneWidget);
    expect(find.text(t.installPermissionNeeded), findsOneWidget);

    await tester.tap(find.text(t.allowInstall));
    await tester.pump();
    expect(c.scenario, UpdatePreviewScenario.ready);

    c.show(UpdatePreviewScenario.canceled);
    await tester.pump();
    expect(find.text(t.installCanceled), findsOneWidget);

    // De volta ao Windows, o cenário só do Android vira "Pronta".
    c.platform = UpdatePreviewPlatform.windows;
    expect(c.scenario, UpdatePreviewScenario.ready);
  });

  testWidgets('"Novidades": aparece e fecha', (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.whatsNew);
    await tester.pump();
    expect(find.text(t.whatsNewTitle('1.2.0')), findsOneWidget);
    await tester.tap(find.text(t.gotIt));
    await tester.pump();
    expect(c.whatsNew, isNull);
  });

  testWidgets('versões puladas: o modal lista as anteriores', (tester) async {
    await pumpPage(tester);
    final c = controllerOf(tester);
    c.show(UpdatePreviewScenario.skippedVersions);
    await tester.pump();
    expect(c.candidate!.skipped, hasLength(2));
    expect(c.candidate!.manifest.version.toString(), '1.3.0');
  });
}
