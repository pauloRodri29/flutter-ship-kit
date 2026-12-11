import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'views.dart';

/// Tokens da interface (nível 1 do doc 13). Todo campo opcional: `null` =
/// o valor de sempre, lido do `Theme` do app. Para um sistema de design
/// próprio, informe os textos e as cores e o modal não depende mais do tema.
///
/// ```dart
/// UpdateStyle appUpdateStyle(BuildContext context) {
///   final t = Theme.of(context).extension<MeuTema>()!;
///   return UpdateStyle(accent: t.primaria, titleStyle: meuTexto(20));
/// }
/// ```
@immutable
class UpdateStyle {
  // --- cores principais ---
  /// Destaque (botão principal, barra de progresso). `null` = `primary`.
  final Color? accent;
  final Color success;
  final Color warning;
  final Color danger;

  /// Fundo atrás do modal.
  final Color barrier;
  final double radius;
  final double maxWidth;

  // --- textos (null = textTheme do app) ---
  /// Título do modal e do "Novidades" (`headlineSmall`).
  final TextStyle? titleStyle;

  /// Subtítulo (`bodyMedium`).
  final TextStyle? subtitleStyle;

  /// Títulos de seção: Notas, Avisos, Antes de atualizar (`titleSmall`).
  final TextStyle? sectionStyle;

  /// Notas, linhas e status (`bodyMedium`).
  final TextStyle? bodyStyle;

  /// Rótulo de versão e aviso de reinício (`bodySmall` + [muted]).
  final TextStyle? captionStyle;

  /// Valor da versão (`titleMedium`).
  final TextStyle? versionValueStyle;

  /// Contagem regressiva (`titleSmall` + [warning]).
  final TextStyle? countdownStyle;

  /// Texto dos botões do modal (`labelLarge`; a cor vem do botão).
  final TextStyle? buttonTextStyle;

  /// "Versão X" no rodapé (`bodySmall` + [muted]).
  final TextStyle? footerVersionStyle;

  /// Botão "Atualização disponível" (`labelLarge` negrito + [onAccent]).
  final TextStyle? footerButtonStyle;

  /// "Verificar atualização" e o resultado (`bodySmall`; a cor vem do tom).
  final TextStyle? footerLinkStyle;

  // --- cores de superfície (null = colorScheme/hintColor) ---
  /// Fundo do modal (`colorScheme.surface`).
  final Color? surface;

  /// Borda do modal (`dividerColor`). Informada, vale também para o
  /// contorno do botão secundário.
  final Color? border;

  /// Fundo do "Antes de atualizar" (`surfaceContainerHighest`).
  final Color? panel;

  /// Texto e ícone sobre o [accent] (`onPrimary`).
  final Color? onAccent;

  /// Texto secundário (`hintColor`).
  final Color? muted;

  // --- medidas ---
  /// Respiro interno do modal.
  final EdgeInsets padding;

  /// Espaço entre os blocos do modal.
  final double gap;
  final double buttonHeight;
  final double maxHeight;
  final double footerButtonRadius;

  // --- ícones e animação ---
  final UpdateIcons icons;
  final Duration pulseDuration;

  /// Quanto o botão do rodapé cresce no pulso (0.06 = 6%).
  final double pulseScale;

  const UpdateStyle({
    this.accent,
    this.success = const Color(0xFF2E7D32),
    this.warning = const Color(0xFFEF6C00),
    this.danger = const Color(0xFFC62828),
    this.barrier = const Color(0x99000000),
    this.radius = 16,
    this.maxWidth = 640,
    this.titleStyle,
    this.subtitleStyle,
    this.sectionStyle,
    this.bodyStyle,
    this.captionStyle,
    this.versionValueStyle,
    this.countdownStyle,
    this.buttonTextStyle,
    this.footerVersionStyle,
    this.footerButtonStyle,
    this.footerLinkStyle,
    this.surface,
    this.border,
    this.panel,
    this.onAccent,
    this.muted,
    this.padding = const EdgeInsets.all(32),
    this.gap = 20,
    this.buttonHeight = 48,
    this.maxHeight = 720,
    this.footerButtonRadius = 24,
    this.icons = const UpdateIcons(),
    this.pulseDuration = const Duration(milliseconds: 750),
    this.pulseScale = 0.06,
  });

  Color accentOf(BuildContext context) =>
      accent ?? Theme.of(context).colorScheme.primary;

  /// Todos os valores prontos: os tokens informados ou, sem eles, o tema.
  ResolvedUpdateStyle resolve(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final muted = this.muted ?? theme.hintColor;
    final accent = this.accent ?? scheme.primary;
    final onAccent = this.onAccent ?? scheme.onPrimary;
    const none = TextStyle();
    return ResolvedUpdateStyle._(
      style: this,
      accent: accent,
      onAccent: onAccent,
      muted: muted,
      surface: surface ?? scheme.surface,
      border: border ?? theme.dividerColor,
      secondaryBorder: border,
      panel: panel ?? scheme.surfaceContainerHighest,
      titleStyle: titleStyle ?? text.headlineSmall ?? none,
      subtitleStyle: subtitleStyle ?? text.bodyMedium ?? none,
      sectionStyle: sectionStyle ?? text.titleSmall ?? none,
      bodyStyle: bodyStyle ?? text.bodyMedium ?? none,
      captionStyle:
          captionStyle ?? (text.bodySmall ?? none).copyWith(color: muted),
      versionValueStyle: versionValueStyle ?? text.titleMedium ?? none,
      countdownStyle:
          countdownStyle ?? (text.titleSmall ?? none).copyWith(color: warning),
      buttonTextStyle: buttonTextStyle ?? text.labelLarge ?? none,
      footerVersionStyle:
          footerVersionStyle ?? (text.bodySmall ?? none).copyWith(color: muted),
      footerButtonStyle: footerButtonStyle ??
          (text.labelLarge ?? none)
              .copyWith(color: onAccent, fontWeight: FontWeight.bold),
      footerLinkStyle: footerLinkStyle ?? text.bodySmall ?? none,
    );
  }

  UpdateStyle copyWith({
    Color? accent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? barrier,
    double? radius,
    double? maxWidth,
    TextStyle? titleStyle,
    TextStyle? subtitleStyle,
    TextStyle? sectionStyle,
    TextStyle? bodyStyle,
    TextStyle? captionStyle,
    TextStyle? versionValueStyle,
    TextStyle? countdownStyle,
    TextStyle? buttonTextStyle,
    TextStyle? footerVersionStyle,
    TextStyle? footerButtonStyle,
    TextStyle? footerLinkStyle,
    Color? surface,
    Color? border,
    Color? panel,
    Color? onAccent,
    Color? muted,
    EdgeInsets? padding,
    double? gap,
    double? buttonHeight,
    double? maxHeight,
    double? footerButtonRadius,
    UpdateIcons? icons,
    Duration? pulseDuration,
    double? pulseScale,
  }) =>
      UpdateStyle(
        accent: accent ?? this.accent,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
        barrier: barrier ?? this.barrier,
        radius: radius ?? this.radius,
        maxWidth: maxWidth ?? this.maxWidth,
        titleStyle: titleStyle ?? this.titleStyle,
        subtitleStyle: subtitleStyle ?? this.subtitleStyle,
        sectionStyle: sectionStyle ?? this.sectionStyle,
        bodyStyle: bodyStyle ?? this.bodyStyle,
        captionStyle: captionStyle ?? this.captionStyle,
        versionValueStyle: versionValueStyle ?? this.versionValueStyle,
        countdownStyle: countdownStyle ?? this.countdownStyle,
        buttonTextStyle: buttonTextStyle ?? this.buttonTextStyle,
        footerVersionStyle: footerVersionStyle ?? this.footerVersionStyle,
        footerButtonStyle: footerButtonStyle ?? this.footerButtonStyle,
        footerLinkStyle: footerLinkStyle ?? this.footerLinkStyle,
        surface: surface ?? this.surface,
        border: border ?? this.border,
        panel: panel ?? this.panel,
        onAccent: onAccent ?? this.onAccent,
        muted: muted ?? this.muted,
        padding: padding ?? this.padding,
        gap: gap ?? this.gap,
        buttonHeight: buttonHeight ?? this.buttonHeight,
        maxHeight: maxHeight ?? this.maxHeight,
        footerButtonRadius: footerButtonRadius ?? this.footerButtonRadius,
        icons: icons ?? this.icons,
        pulseDuration: pulseDuration ?? this.pulseDuration,
        pulseScale: pulseScale ?? this.pulseScale,
      );

  List<Object?> get _props => [
        accent,
        success,
        warning,
        danger,
        barrier,
        radius,
        maxWidth,
        titleStyle,
        subtitleStyle,
        sectionStyle,
        bodyStyle,
        captionStyle,
        versionValueStyle,
        countdownStyle,
        buttonTextStyle,
        footerVersionStyle,
        footerButtonStyle,
        footerLinkStyle,
        surface,
        border,
        panel,
        onAccent,
        muted,
        padding,
        gap,
        buttonHeight,
        maxHeight,
        footerButtonRadius,
        icons,
        pulseDuration,
        pulseScale,
      ];

  // Por valor: o estilo costuma ser montado a cada build e o UpdateScope
  // compara o estilo para decidir se reconstrói.
  @override
  bool operator ==(Object other) =>
      other is UpdateStyle && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}

/// Os ícones da interface. Troque só os que quiser:
/// `UpdateIcons(refresh: Icons.sync)`.
@immutable
class UpdateIcons {
  final IconData pass;
  final IconData fail;
  final IconData acknowledge;
  final IconData blocked;
  final IconData info;
  final IconData warning;
  final IconData check;
  final IconData error;
  final IconData downloaded;

  /// Topo do "Novidades".
  final IconData whatsNew;

  /// Botão "Atualização disponível" do rodapé.
  final IconData footerUpdate;

  /// "Verificar atualização" do rodapé.
  final IconData refresh;

  /// Seta do bloco "Versões anteriores" (gira ao abrir).
  final IconData expand;

  const UpdateIcons({
    this.pass = Icons.check_circle_outline,
    this.fail = Icons.cancel_outlined,
    this.acknowledge = Icons.info_outline,
    this.blocked = Icons.block,
    this.info = Icons.info_outline,
    this.warning = Icons.warning_amber_rounded,
    this.check = Icons.fact_check_outlined,
    this.error = Icons.error_outline,
    this.downloaded = Icons.download_done,
    this.whatsNew = Icons.celebration_outlined,
    this.footerUpdate = Icons.system_update_alt,
    this.refresh = Icons.refresh,
    this.expand = Icons.expand_more,
  });

  IconData of(UpdateIconKind kind) => switch (kind) {
        UpdateIconKind.pass => pass,
        UpdateIconKind.fail => fail,
        UpdateIconKind.acknowledge => acknowledge,
        UpdateIconKind.blocked => blocked,
        UpdateIconKind.info => info,
        UpdateIconKind.warning => warning,
        UpdateIconKind.check => check,
        UpdateIconKind.error => error,
        UpdateIconKind.downloaded => downloaded,
      };

  List<Object> get _props => [
        pass,
        fail,
        acknowledge,
        blocked,
        info,
        warning,
        check,
        error,
        downloaded,
        whatsNew,
        footerUpdate,
        refresh,
      ];

  @override
  bool operator ==(Object other) =>
      other is UpdateIcons && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}

/// [UpdateStyle] com tudo resolvido (nada nulo). Os widgets padrão só leem
/// daqui; quem monta a própria interface também pode usar
/// (`UpdateScope.of(context).style.resolve(context)`).
@immutable
class ResolvedUpdateStyle {
  final UpdateStyle _style;

  final Color accent;
  final Color onAccent;
  final Color muted;
  final Color surface;
  final Color border;

  /// Contorno do botão secundário: só quando o projeto informa `border`
  /// (`null` = o contorno padrão do `OutlinedButton`).
  final Color? secondaryBorder;
  final Color panel;

  final TextStyle titleStyle;
  final TextStyle subtitleStyle;
  final TextStyle sectionStyle;
  final TextStyle bodyStyle;
  final TextStyle captionStyle;
  final TextStyle versionValueStyle;
  final TextStyle countdownStyle;
  final TextStyle buttonTextStyle;
  final TextStyle footerVersionStyle;
  final TextStyle footerButtonStyle;
  final TextStyle footerLinkStyle;

  const ResolvedUpdateStyle._({
    required UpdateStyle style,
    required this.accent,
    required this.onAccent,
    required this.muted,
    required this.surface,
    required this.border,
    required this.secondaryBorder,
    required this.panel,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.sectionStyle,
    required this.bodyStyle,
    required this.captionStyle,
    required this.versionValueStyle,
    required this.countdownStyle,
    required this.buttonTextStyle,
    required this.footerVersionStyle,
    required this.footerButtonStyle,
    required this.footerLinkStyle,
  }) : _style = style;

  Color get success => _style.success;
  Color get warning => _style.warning;
  Color get danger => _style.danger;
  Color get barrier => _style.barrier;
  double get radius => _style.radius;
  double get maxWidth => _style.maxWidth;
  EdgeInsets get padding => _style.padding;
  double get gap => _style.gap;
  double get buttonHeight => _style.buttonHeight;
  double get maxHeight => _style.maxHeight;
  double get footerButtonRadius => _style.footerButtonRadius;
  UpdateIcons get icons => _style.icons;
  Duration get pulseDuration => _style.pulseDuration;
  double get pulseScale => _style.pulseScale;

  /// Cor de cada tom (doc 13, seção 3: "Tom → cor").
  Color tone(UpdateTone tone) => switch (tone) {
        UpdateTone.neutral => muted,
        UpdateTone.info => accent,
        UpdateTone.success => success,
        UpdateTone.warning => warning,
        UpdateTone.danger => danger,
      };
}
