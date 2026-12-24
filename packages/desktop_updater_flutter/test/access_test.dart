// UpdateAccess: os quatro presets, o builder e os nomes de até a 0.5.x.
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_controller.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');

  Future<void> pump(WidgetTester tester, FakeController c, Widget access,
      {UpdateAccessBuilder? accessBuilder}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UpdateOverlay(
          controller: c,
          texts: t,
          accessBuilder: accessBuilder,
          child: Align(alignment: Alignment.topLeft, child: access),
        ),
      ),
    ));
  }

  FakeController available({int? percent, bool modalOpen = false}) =>
      FakeController()
        ..hasUpdate = true
        ..modalOpen = modalOpen
        ..candidate = fakeCandidate()
        ..state = percent == null
            ? UpdateAvailable(fakeCandidate(), const [])
            : UpdateDownloading(
                fakeCandidate(), DownloadProgress(percent, 100));

  testWidgets(
      'UpdateAccess() no bottomNavigationBar: só a altura do botão, não '
      'cobre a tela', (tester) async {
    for (final c in [available(), available(percent: 30), FakeController()]) {
      await tester.pumpWidget(MaterialApp(
        home: UpdateOverlay(
          controller: c,
          texts: t,
          child: const Scaffold(
            body: Text('corpo'),
            bottomNavigationBar: UpdateAccess(),
          ),
        ),
      ));
      expect(tester.getSize(find.byType(UpdateAccess)).height,
          lessThanOrEqualTo(56));
    }
  });

  group('UpdateAccess.icon()', () {
    testWidgets('desligada: nada', (tester) async {
      await pump(
          tester, FakeController()..enabled = false, const UpdateAccess.icon());
      expect(find.byKey(const ValueKey('update-access-icon')), findsNothing);
    });

    testWidgets('sem versão nova: verifica ao tocar, dica com a versão',
        (tester) async {
      final c = FakeController();
      await pump(tester, c, const UpdateAccess.icon());
      final button = tester
          .widget<IconButton>(find.byKey(const ValueKey('update-access-icon')));
      expect(button.tooltip, '${t.checkUpdate}\nVersão 1.0.0+8');
      await tester.tap(find.byKey(const ValueKey('update-access-icon')));
      expect(c.calls, ['check']);

      c
        ..manualCheck = ManualCheck.checking
        ..notifyWidgets();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
          tester
              .widget<IconButton>(
                  find.byKey(const ValueKey('update-access-icon')))
              .onPressed,
          isNull);
    });

    testWidgets('versão nova: ponto de aviso, abre o modal; anel no download',
        (tester) async {
      final c = available();
      await pump(tester, c, const UpdateAccess.icon());
      expect(find.byKey(const ValueKey('update-access-badge')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('update-access-progress')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('update-access-icon')));
      expect(c.calls, ['openModal']);

      await pump(tester, available(percent: 42), const UpdateAccess.icon());
      final ring = tester.widget<CircularProgressIndicator>(
          find.byKey(const ValueKey('update-access-progress')));
      expect(ring.value, closeTo(0.42, 0.001));
      expect(
          tester
              .widget<IconButton>(
                  find.byKey(const ValueKey('update-access-icon')))
              .tooltip,
          t.downloadingPercent(42));
    });
  });

  group('UpdateAccess.tile()', () {
    testWidgets('desligada: só a versão (ou nada sem showVersion)',
        (tester) async {
      final c = FakeController()..enabled = false;
      await pump(tester, c, const UpdateAccess.tile());
      expect(find.text('Versão 1.0.0+8'), findsOneWidget);
      await pump(tester, c, const UpdateAccess.tile(showVersion: false));
      expect(find.byKey(const ValueKey('update-access-tile')), findsNothing);
    });

    testWidgets('sem versão nova: "Verificar atualização" com a versão',
        (tester) async {
      final c = FakeController();
      await pump(tester, c, const UpdateAccess.tile());
      expect(find.text(t.checkUpdate), findsOneWidget);
      expect(find.text('Versão 1.0.0+8'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-access-tile')));
      expect(c.calls, ['check']);
    });

    testWidgets('versão nova: status, abre o modal; progresso no download',
        (tester) async {
      final c = available();
      await pump(tester, c, const UpdateAccess.tile());
      expect(find.text(t.available), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-access-tile')));
      expect(c.calls, ['openModal']);

      await pump(tester, available(percent: 30), const UpdateAccess.tile());
      expect(find.text(t.downloadingPercent(30)), findsOneWidget);
      expect(
          find.byKey(const ValueKey('update-access-progress')), findsOneWidget);
    });
  });

  group('UpdateAccess.banner()', () {
    testWidgets('sem versão nova ou desligada: não aparece', (tester) async {
      await pump(tester, FakeController(), const UpdateAccess.banner());
      expect(find.byKey(const ValueKey('update-access-banner')), findsNothing);
      await pump(tester, FakeController()..enabled = false,
          const UpdateAccess.banner());
      expect(find.byKey(const ValueKey('update-access-banner')), findsNothing);
    });

    testWidgets('versão nova: faixa com "Ver"; some com o modal aberto',
        (tester) async {
      final c = available(percent: 10);
      await pump(tester, c, const UpdateAccess.banner());
      expect(
          find.byKey(const ValueKey('update-access-banner')), findsOneWidget);
      expect(find.text(t.downloadingPercent(10)), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-access-banner-open')));
      expect(c.calls, ['openModal']);

      c
        ..modalOpen = true
        ..notifyWidgets();
      await tester.pump();
      expect(find.byKey(const ValueKey('update-access-banner')), findsNothing);
    });

    testWidgets('texto do botão vem de UpdateTexts.openUpdate', (tester) async {
      expect(t.openUpdate, 'Ver');
      expect(UpdateTexts.en().openUpdate, 'View');
      expect(t.copyWith(openUpdate: 'Abrir').openUpdate, 'Abrir');
    });
  });

  group('builder e nomes de até a 0.5.x', () {
    testWidgets('accessBuilder vale para UpdateAccess(), não para os presets',
        (tester) async {
      Widget custom(BuildContext context, UpdateAccessView v,
              {required bool showVersion}) =>
          const Text('meu acesso');
      await pump(tester, FakeController(), const UpdateAccess(),
          accessBuilder: custom);
      expect(find.text('meu acesso'), findsOneWidget);
      await pump(tester, FakeController(), const UpdateAccess.tile(),
          accessBuilder: custom);
      expect(find.text('meu acesso'), findsNothing);
      expect(find.text(t.checkUpdate), findsOneWidget);
    });

    testWidgets('UpdateFooter, footerBuilder e os tipos antigos',
        (tester) async {
      String? got;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UpdateOverlay(
            controller: FakeController(),
            texts: t,
            footerBuilder: (context, UpdateFooterView v,
                    {required showVersion}) =>
                switch (v.action) {
              UpdateFooterHidden() => const Text('desligada'),
              UpdateFooterAvailable(:final label) => Text(label),
              UpdateFooterManualCheck(:final text) => Text(got = text),
            },
            child: const UpdateFooter(),
          ),
        ),
      ));
      expect(got, t.checkUpdate);
      expect(const UpdateFooter(), isA<UpdateAccess>());
    });
  });
}
