import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_controller.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');
  const news = WhatsNew(version: '1.1.0', build: 9, notes: ['a', 'b']);

  /// App com o UpdateOverlay de verdade e um rodapé na tela.
  Future<void> pump(
    WidgetTester tester,
    FakeController c, {
    UpdateModalBuilder? modalBuilder,
    WhatsNewBuilder? whatsNewBuilder,
    UpdateFooterBuilder? footerBuilder,
    Widget footer = const UpdateFooter(),
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UpdateOverlay(
          controller: c,
          texts: t,
          modalBuilder: modalBuilder,
          whatsNewBuilder: whatsNewBuilder,
          footerBuilder: footerBuilder,
          child: Align(alignment: Alignment.bottomLeft, child: footer),
        ),
      ),
    ));
  }

  Finder barriers() => find.descendant(
      of: find.byType(UpdateOverlay), matching: find.byType(ModalBarrier));

  group('modalBuilder', () {
    testWidgets('substitui o modal; a barreira fica e não fecha',
        (tester) async {
      final c = FakeController()
        ..modalOpen = true
        ..state = UpdateAvailable(fakeCandidate(), const []);
      UpdateModalView? got;
      await pump(tester, c, modalBuilder: (context, v) {
        got = v;
        return Center(
          child: TextButton(
            onPressed: v.primary!.onTap,
            child: Text('meu ${v.primary!.label}'),
          ),
        );
      });

      expect(got!.title, t.title);
      expect(find.text(t.subtitle), findsNothing); // o padrão saiu
      expect(barriers(), findsOneWidget);
      expect(tester.widget<ModalBarrier>(barriers()).dismissible, isFalse);

      await tester.tapAt(const Offset(5, 5)); // na barreira
      await tester.pump();
      expect(find.text('meu ${t.download}'), findsOneWidget);
      expect(c.calls, isEmpty);

      await tester.tap(find.text('meu ${t.download}'));
      expect(c.calls, ['download']);
    });

    testWidgets('visão nova a cada notificação do controlador', (tester) async {
      final c = FakeController()
        ..modalOpen = true
        ..state = UpdateAvailable(fakeCandidate(), const []);
      await pump(tester, c,
          modalBuilder: (context, v) => Center(child: Text(v.status.text)));
      expect(find.text(''), findsOneWidget); // disponível: sem status

      c
        ..state = const UpdateChecking()
        ..notifyWidgets();
      await tester.pump();
      expect(find.text(t.checking), findsOneWidget);
    });

    testWidgets('pode embrulhar o DefaultUpdateModal sem barreira dupla',
        (tester) async {
      final c = FakeController()
        ..modalOpen = true
        ..state = UpdateAvailable(fakeCandidate(), const []);
      await pump(tester, c,
          modalBuilder: (context, v) => Stack(children: [
                DefaultUpdateModal(v),
                const Positioned(top: 0, child: Text('faixa do projeto')),
              ]));
      expect(find.text('faixa do projeto'), findsOneWidget);
      expect(find.text(t.title), findsOneWidget);
      expect(find.widgetWithText(FilledButton, t.download), findsOneWidget);
      expect(barriers(), findsOneWidget);
    });

    testWidgets('modal tem prioridade sobre o whatsNewBuilder', (tester) async {
      final c = FakeController()
        ..modalOpen = true
        ..whatsNew = news;
      await pump(
        tester,
        c,
        modalBuilder: (context, v) => const Text('modal'),
        whatsNewBuilder: (context, v) => const Text('novidades'),
      );
      expect(find.text('modal'), findsOneWidget);
      expect(find.text('novidades'), findsNothing);

      c
        ..modalOpen = false
        ..notifyWidgets();
      await tester.pump();
      expect(find.text('modal'), findsNothing);
      expect(find.text('novidades'), findsOneWidget);
    });
  });

  testWidgets('whatsNewBuilder recebe a visão e fecha pelo kit',
      (tester) async {
    final c = FakeController()..whatsNew = news;
    await pump(tester, c,
        whatsNewBuilder: (context, v) => Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(v.title),
                for (final n in v.notes) Text('* $n'),
                TextButton(
                    onPressed: v.close.onTap, child: Text(v.close.label)),
              ]),
            ));
    expect(find.text(t.whatsNewTitle('1.1.0')), findsOneWidget);
    expect(find.text('* b'), findsOneWidget);
    expect(barriers(), findsOneWidget);
    await tester.tap(find.text(t.gotIt));
    expect(c.calls, ['dismissWhatsNew']);
  });

  group('footerBuilder', () {
    testWidgets('do scope vale para o UpdateFooter e recebe showVersion',
        (tester) async {
      final c = FakeController();
      await pump(
        tester,
        c,
        footer: const UpdateFooter(showVersion: false),
        footerBuilder: (context, v, {required showVersion}) =>
            switch (v.action) {
          UpdateFooterManualCheck(:final text, :final onCheck) => TextButton(
              onPressed: onCheck,
              child: Text('$text / versão: $showVersion'),
            ),
          UpdateFooterAvailable(:final label) => Text(label),
          UpdateFooterHidden() => Text(v.versionText),
        },
      );
      expect(find.text('${t.checkUpdate} / versão: false'), findsOneWidget);
      await tester.tap(find.byType(TextButton));
      expect(c.calls, ['check']);
      expect(find.byKey(const ValueKey('update-footer-check')), findsNothing);
    });

    testWidgets('UpdateFooter(builder:) vence o do scope', (tester) async {
      await pump(
        tester,
        FakeController(),
        footerBuilder: (context, v, {required showVersion}) =>
            const Text('do scope'),
        footer: UpdateFooter(
          builder: (context, v, {required showVersion}) =>
              const Text('da instância'),
        ),
      );
      expect(find.text('da instância'), findsOneWidget);
      expect(find.text('do scope'), findsNothing);
    });

    testWidgets('pode embrulhar o DefaultUpdateFooter', (tester) async {
      await pump(
        tester,
        FakeController(),
        footerBuilder: (context, v, {required showVersion}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('>> '),
            DefaultUpdateFooter(v, showVersion: showVersion),
          ],
        ),
      );
      expect(find.text('>> '), findsOneWidget);
      expect(find.byKey(const ValueKey('update-footer-check')), findsOneWidget);
      expect(find.text(t.versionLabel('1.0.0+8')), findsOneWidget);
    });
  });

  testWidgets('sem builders: o padrão de sempre', (tester) async {
    final c = FakeController()
      ..modalOpen = true
      ..state = UpdateAvailable(fakeCandidate(), const []);
    await pump(tester, c);
    expect(find.text(t.title), findsOneWidget);
    expect(barriers(), findsOneWidget);
  });

  // O exemplo de "Testar a sua interface" do doc 13: um projeto testa o
  // próprio builder com uma visão montada à mão e um controlador nunca
  // iniciado (só para o UpdateScope).
  testWidgets('visão montada à mão (como no doc 13)', (tester) async {
    var baixou = false;
    final view = UpdateModalView(
      title: 'Atualização disponível',
      subtitle: 'Versão nova',
      required: false,
      status: const UpdateStatusDownloading('Baixando 40%',
          fraction: 0.4, percent: 40),
      restartNotice: 'O app reinicia',
      primary: UpdateAction(label: 'Baixar', onTap: () => baixou = true),
    );
    Widget meuModal(BuildContext context, UpdateModalView v) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(v.title),
            if (v.primary case final a?)
              TextButton(onPressed: a.onTap, child: Text(a.label)),
          ]),
        );

    await tester.pumpWidget(MaterialApp(
      home: UpdateScope(
        controller: UpdateController(),
        texts: UpdateTexts.pt(appName: 'Demo'),
        child: Builder(builder: (context) => meuModal(context, view)),
      ),
    ));
    await tester.tap(find.text('Baixar'));
    expect(baixou, isTrue);

    // O padrão também aceita a visão feita à mão.
    await tester.pumpWidget(MaterialApp(
      home: UpdateScope(
        controller: UpdateController(),
        texts: UpdateTexts.pt(appName: 'Demo'),
        child: Material(child: DefaultUpdateModal(view)),
      ),
    ));
    expect(find.text('Baixando 40%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
