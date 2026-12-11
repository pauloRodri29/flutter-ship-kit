import 'dart:io';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_controller.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');

  Future<void> pump(WidgetTester tester, FakeController c,
      UpdateComponents components, Widget child) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UpdateScope(
          controller: c,
          texts: t,
          components: components,
          child: child,
        ),
      ),
    ));
  }

  /// Pronto para instalar, com critério recusado (com correção), motivo do
  /// motor, aviso que pede ciência e contagem.
  FakeController busyModal() {
    final cand = fakeCandidate(warnings: [
      {'level': 'check', 'text': 'Confira o backup'},
    ]);
    return FakeController()
      ..candidate = cand
      ..countdown = 10
      ..state = UpdateReady(cand, File('x.exe'), const [
        UpdateBlocker(KitBlockerCodes.criterion),
        UpdateBlocker(BlockerCodes.lowBattery,
            data: {'current': 10, 'required': 30}),
        UpdateBlocker(BlockerCodes.releaseWarningCheck, blocking: false),
      ])
      ..criteriaStates = [
        CriterionState(
            fakeCriterion('fila',
                fix: CriterionAction('Sincronizar', () async {})),
            Criterion.fail('3 envios')),
      ];
  }

  group('button', () {
    testWidgets('vale para todos os botões; devolver fallback = padrão',
        (tester) async {
      final labels = <String>[];
      await pump(
        tester,
        busyModal(),
        UpdateComponents(button: (context, action, fallback) {
          labels.add('${action.label}|${action.primary}|${action.enabled}');
          return fallback;
        }),
        const UpdateModal(),
      );
      expect(labels, [
        'Sincronizar|true|true', // correção do critério
        '${t.updateNow}|true|false', // bloqueado
        '${t.updateLater}|false|true',
      ]);
      expect(find.byType(FilledButton), findsNWidgets(2));
      expect(find.byType(OutlinedButton), findsOneWidget);
    });

    testWidgets('substitui o botão do "Novidades"', (tester) async {
      var closed = 0;
      await pump(
        tester,
        FakeController(),
        UpdateComponents(
          button: (context, action, _) => TextButton(
            onPressed: action.onTap,
            child: Text('meu ${action.label}'),
          ),
        ),
        WhatsNewModal(
          whatsNew: const WhatsNew(version: '1.1.0', build: 9, notes: ['a']),
          onClose: () => closed++,
        ),
      );
      expect(find.byType(FilledButton), findsNothing);
      await tester.tap(find.text('meu ${t.gotIt}'));
      expect(closed, 1);
    });
  });

  testWidgets('line vale para avisos, critérios, motivos e status',
      (tester) async {
    final lines = <String>[];
    final c = busyModal();
    await pump(
      tester,
      c,
      UpdateComponents(line: (context, line, fallback) {
        lines.add(line.text);
        return fallback;
      }),
      const UpdateModal(),
    );
    expect(
        lines,
        containsAll([
          'Confira o backup', // aviso das notas
          t.downloaded, // status
          'Rótulo fila: 3 envios', // critério
          t.blockerMessage(const UpdateBlocker(BlockerCodes.lowBattery,
              data: {'current': 10, 'required': 30})), // motor
        ]));
  });

  testWidgets('cada peça do modal recebe os dados da visão', (tester) async {
    final got = <String, Object?>{};
    Widget record(String name, Object? data, Widget fallback) {
      got[name] = data;
      return fallback;
    }

    await pump(
      tester,
      busyModal(),
      UpdateComponents(
        frame: (c, d, f) => record('frame', d.isWhatsNew, f),
        header: (c, d, f) => record('header', d.title, f),
        versions: (c, d, f) => record('versions', (d.$1.value, d.$2.value), f),
        releaseNotes: (c, d, f) => record('releaseNotes', d.notes, f),
        status: (c, d, f) => record('status', d.runtimeType, f),
        checklist: (c, d, f) => record('checklist', d.criteria.length, f),
        criterion: (c, d, f) => record('criterion', d.id, f),
        acknowledge: (c, d, f) => record('acknowledge', d.value, f),
        countdown: (c, d, f) => record('countdown', d, f),
        restartNotice: (c, d, f) => record('restartNotice', d, f),
        actions: (c, d, f) => record('actions', (d.$1?.label, d.$2?.label), f),
      ),
      const UpdateModal(),
    );
    expect(got, {
      'frame': false,
      'header': t.title,
      'versions': ('1.0.0+8', '1.1.0+9'),
      'releaseNotes': ['Nota 1'],
      'status': UpdateStatusReady,
      'checklist': 1,
      'criterion': 'fila',
      'acknowledge': false,
      'countdown': t.countdown(10),
      'restartNotice': t.restartNotice,
      'actions': (t.updateNow, t.updateLater),
    });
    // Padrão devolvido: o modal continua inteiro.
    expect(find.text(t.title), findsOneWidget);
  });

  testWidgets('acknowledge substituído continua marcando no controlador',
      (tester) async {
    final c = busyModal();
    await pump(
      tester,
      c,
      UpdateComponents(
        acknowledge: (context, ack, _) => Switch(
          key: const ValueKey('meu-ack'),
          value: ack.value,
          onChanged: ack.onChanged,
        ),
      ),
      const UpdateModal(),
    );
    expect(find.byType(Checkbox), findsNothing);
    final ack = find.byKey(const ValueKey('meu-ack'));
    await tester.ensureVisible(ack);
    await tester.pumpAndSettle();
    await tester.tap(ack);
    expect(c.calls, ['ack:true']);
  });

  testWidgets('frame substitui o cartão; a barreira fica e não fecha',
      (tester) async {
    await pump(
      tester,
      FakeController(),
      UpdateComponents(
        frame: (context, data, _) => Align(
          alignment: Alignment.bottomCenter,
          child: Card(
            key: const ValueKey('meu-cartao'),
            child:
                Column(mainAxisSize: MainAxisSize.min, children: data.children),
          ),
        ),
        whatsNewHeader: (context, view, _) => Text('Oba! ${view.version}'),
      ),
      WhatsNewModal(
        whatsNew: const WhatsNew(version: '1.1.0', build: 9, notes: ['a']),
        onClose: () {},
      ),
    );
    expect(find.byKey(const ValueKey('meu-cartao')), findsOneWidget);
    expect(find.text('Oba! 1.1.0'), findsOneWidget);
    expect(find.text(t.whatsNewTitle('1.1.0')), findsNothing);
    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.dismissible, isFalse);
  });

  group('rodapé', () {
    testWidgets('versão e verificação manual', (tester) async {
      final c = FakeController();
      await pump(
        tester,
        c,
        UpdateComponents(
          footerVersion: (context, text, _) => Text('[$text]'),
          footerManualCheck: (context, m, _) =>
              TextButton(onPressed: m.onCheck, child: Text('-> ${m.text}')),
        ),
        const UpdateFooter(),
      );
      expect(find.text('[${t.versionLabel('1.0.0+8')}]'), findsOneWidget);
      await tester.tap(find.text('-> ${t.checkUpdate}'));
      expect(c.calls, ['check']);
      // As Keys ficam no padrão, que foi substituído.
      expect(find.byKey(const ValueKey('update-footer-check')), findsNothing);
    });

    testWidgets('versão substituída também com a atualização desligada',
        (tester) async {
      await pump(
        tester,
        FakeController()..enabled = false,
        UpdateComponents(footerVersion: (context, text, _) => Text('[$text]')),
        const UpdateFooter(),
      );
      expect(find.text('[${t.versionLabel('1.0.0+8')}]'), findsOneWidget);
    });

    testWidgets('botão de atualização próprio com UpdatePulse', (tester) async {
      final c = FakeController()
        ..hasUpdate = true
        ..state = UpdateAvailable(fakeCandidate(), const []);
      UpdateFooterAvailable? got;
      await pump(
        tester,
        c,
        UpdateComponents(
          footerUpdateButton: (context, data, _) {
            got = data;
            return UpdatePulse(
              active: data.pulsing,
              child: TextButton(onPressed: data.onTap, child: Text(data.label)),
            );
          },
        ),
        const UpdateFooter(),
      );
      expect(got!.pulsing, isTrue);
      expect(
          find.byKey(const ValueKey('update-footer-available')), findsNothing);
      await tester.tap(find.text(t.available));
      expect(c.calls, ['openModal']);
      // Pulsando: para o teste não esperar a animação infinita.
      c
        ..modalOpen = true
        ..notifyWidgets();
      await tester.pumpAndSettle();
      expect(got!.pulsing, isFalse);
    });
  });

  group('UpdatePulse', () {
    double scaleOf(WidgetTester tester) => tester
        .widget<Transform>(find.descendant(
            of: find.byType(UpdatePulse), matching: find.byType(Transform)))
        .transform
        .getMaxScaleOnAxis();

    Future<void> pulse(WidgetTester tester, bool active) =>
        tester.pumpWidget(MaterialApp(
          home: UpdatePulse(active: active, child: const Text('x')),
        ));

    testWidgets('parado com active: false', (tester) async {
      await pulse(tester, false);
      await tester.pump(const Duration(milliseconds: 375));
      expect(scaleOf(tester), 1);
    });

    testWidgets('cresce com active: true e para ao desligar', (tester) async {
      await pulse(tester, true);
      await tester.pump(const Duration(milliseconds: 375));
      expect(scaleOf(tester), greaterThan(1));
      await pulse(tester, false);
      await tester.pump();
      expect(scaleOf(tester), 1);
    });
  });

  test('UpdateComponents compara por valor', () {
    Widget b(BuildContext c, UpdateAction a, Widget f) => f;
    expect(UpdateComponents(button: b), UpdateComponents(button: b));
    expect(UpdateComponents(button: b), isNot(const UpdateComponents()));
  });
}
