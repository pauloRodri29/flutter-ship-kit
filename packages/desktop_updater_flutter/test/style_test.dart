import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_controller.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');
  final baseTheme = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
  );

  /// Tema como o widget enxerga (Theme.of: já com a tipografia localizada).
  late ThemeData theme;

  /// Monta [child] com o scope e devolve o estilo resolvido nesse context.
  Future<ResolvedUpdateStyle> pump(WidgetTester tester, FakeController c,
      UpdateStyle style, Widget child) async {
    late ResolvedUpdateStyle resolved;
    await tester.pumpWidget(MaterialApp(
      theme: baseTheme,
      home: Scaffold(
        body: UpdateScope(
          controller: c,
          texts: t,
          style: style,
          child: Builder(builder: (context) {
            theme = Theme.of(context);
            resolved = style.resolve(context);
            return child;
          }),
        ),
      ),
    ));
    return resolved;
  }

  TextStyle? styleOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style;

  group('UpdateStyle', () {
    test('== e hashCode por valor; copyWith', () {
      const a = UpdateStyle(gap: 12, titleStyle: TextStyle(fontSize: 30));
      const b = UpdateStyle(gap: 12, titleStyle: TextStyle(fontSize: 30));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(const UpdateStyle()));
      expect(a.copyWith(gap: 8).gap, 8);
      expect(a.copyWith(gap: 8).titleStyle, a.titleStyle);
      expect(const UpdateStyle(icons: UpdateIcons(refresh: Icons.sync)),
          isNot(const UpdateStyle()));
    });

    testWidgets('sem tokens: os valores do tema de hoje', (tester) async {
      final s = await pump(
          tester, FakeController(), const UpdateStyle(), const SizedBox());
      final text = theme.textTheme;
      expect(s.accent, theme.colorScheme.primary);
      expect(s.onAccent, theme.colorScheme.onPrimary);
      expect(s.surface, theme.colorScheme.surface);
      expect(s.border, theme.dividerColor);
      expect(s.secondaryBorder, isNull);
      expect(s.panel, theme.colorScheme.surfaceContainerHighest);
      expect(s.muted, theme.hintColor);
      expect(s.titleStyle, text.headlineSmall);
      expect(s.bodyStyle, text.bodyMedium);
      expect(s.captionStyle, text.bodySmall!.copyWith(color: theme.hintColor));
      expect(s.countdownStyle,
          text.titleSmall!.copyWith(color: const UpdateStyle().warning));
      expect(s.padding, const EdgeInsets.all(32));
      expect((s.gap, s.buttonHeight, s.maxHeight, s.footerButtonRadius),
          (20.0, 48.0, 720.0, 24.0));
      expect(s.pulseDuration, const Duration(milliseconds: 750));
      expect(s.tone(UpdateTone.neutral), theme.hintColor);
      expect(s.tone(UpdateTone.info), theme.colorScheme.primary);
    });
  });

  group('modal só com tokens', () {
    const title = TextStyle(fontSize: 31, color: Color(0xFF123456));
    const body = TextStyle(fontSize: 13, color: Color(0xFF654321));
    const caption = TextStyle(fontSize: 11, color: Color(0xFF111111));
    const surface = Color(0xFFFAFAF0);
    const border = Color(0xFF00AA00);
    const accent = Color(0xFFAA00AA);

    testWidgets('textos, cores, medidas e ícones vêm dos tokens',
        (tester) async {
      final c = FakeController()
        ..candidate = fakeCandidate()
        ..state = const UpdateFailed(UpdateErrorKind.network, 'x');
      await pump(
        tester,
        c,
        const UpdateStyle(
          accent: accent,
          titleStyle: title,
          bodyStyle: body,
          captionStyle: caption,
          surface: surface,
          border: border,
          padding: EdgeInsets.all(10),
          buttonHeight: 60,
          icons: UpdateIcons(error: Icons.bug_report),
        ),
        const UpdateModal(),
      );

      expect(styleOf(tester, t.title), title);
      expect(styleOf(tester, t.error), body); // linha de status
      expect(styleOf(tester, t.restartNotice), caption);
      expect(styleOf(tester, t.currentVersion), caption);
      expect(find.byIcon(Icons.bug_report), findsOneWidget);

      final box = tester
          .widgetList<Container>(find.byType(Container))
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color == surface);
      expect(box.border, Border.all(color: border));
      expect(
          tester
              .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
              .padding,
          const EdgeInsets.all(10));

      // Botões: altura e cor do token; o secundário com o contorno da borda.
      final retry = find.widgetWithText(FilledButton, t.retry);
      expect(tester.getSize(retry).height, 60);
      final filled = tester.widget<FilledButton>(retry).style!;
      expect(filled.backgroundColor!.resolve({}), accent);
      final outlined = tester
          .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, t.updateLater))
          .style!;
      expect(outlined.side!.resolve({})!.color, border);
      expect(outlined.foregroundColor!.resolve({}), accent);
    });

    testWidgets('sem token: Text usa o textTheme como hoje', (tester) async {
      await pump(
          tester, FakeController(), const UpdateStyle(), const UpdateModal());
      expect(styleOf(tester, t.title), theme.textTheme.headlineSmall);
      expect(styleOf(tester, t.checking), theme.textTheme.bodyMedium);
    });
  });

  group('rodapé com tokens', () {
    testWidgets('versão, link e ícone de verificar', (tester) async {
      const version = TextStyle(fontSize: 9, color: Color(0xFF0000FF));
      const link = TextStyle(fontSize: 10);
      const muted = Color(0xFF777777);
      await pump(
        tester,
        FakeController(),
        const UpdateStyle(
          footerVersionStyle: version,
          footerLinkStyle: link,
          muted: muted,
          icons: UpdateIcons(refresh: Icons.sync),
        ),
        const UpdateFooter(),
      );
      expect(styleOf(tester, t.versionLabel('1.0.0+8')), version);
      expect(styleOf(tester, t.checkUpdate),
          link.copyWith(color: muted, decoration: TextDecoration.underline));
      expect(find.byIcon(Icons.sync), findsOneWidget);
    });

    testWidgets('botão disponível: raio, estilo e ícone', (tester) async {
      const button = TextStyle(fontSize: 17, color: Color(0xFFFFFF00));
      final c = FakeController()
        ..hasUpdate = true
        ..modalOpen = true // sem pulso: o teste não fica animando
        ..state = UpdateAvailable(fakeCandidate(), const []);
      await pump(
        tester,
        c,
        const UpdateStyle(
          footerButtonStyle: button,
          footerButtonRadius: 4,
          icons: UpdateIcons(footerUpdate: Icons.upgrade),
        ),
        const UpdateFooter(),
      );
      expect(styleOf(tester, t.available), button);
      expect(find.byIcon(Icons.upgrade), findsOneWidget);
      final material = tester.widget<Material>(
          find.byKey(const ValueKey('update-footer-available')));
      expect(material.borderRadius, BorderRadius.circular(4));
    });
  });
}
