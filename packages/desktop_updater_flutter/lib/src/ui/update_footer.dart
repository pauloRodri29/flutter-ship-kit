import 'package:flutter/material.dart';

import '../controller.dart';
import 'parts.dart';
import 'scope.dart';
import 'views.dart';

/// Versão instalada + acesso à atualização (para rodapé ou barra lateral):
/// - sem versão nova: "Verificar atualização" (e o resultado por alguns
///   segundos);
/// - com versão nova: botão "Atualização disponível" pulsando, que abre o
///   modal (o texto acompanha o download).
///
/// Atualização desligada (ex.: `flutter run` sem `--dart-define`): só a
/// versão. Precisa de um [UpdateOverlay] acima (ou de um [UpdateScope]).
///
/// Desenho próprio: [builder] aqui (vale só para esta instância, ex.: um
/// rodapé na barra inferior e outro no menu lateral) ou `footerBuilder` no
/// `UpdateOverlay` (vale para todos).
class UpdateFooter extends StatelessWidget {
  /// Mostra "Versão X" ao lado.
  final bool showVersion;

  /// Rodapé desenhado do zero só nesta instância. Vence o `footerBuilder`
  /// do `UpdateOverlay`.
  final UpdateFooterBuilder? builder;

  const UpdateFooter({super.key, this.showVersion = true, this.builder});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :footerBuilder) =
        UpdateScope.of(context);
    final custom = builder ?? footerBuilder;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final view = UpdateFooterView.from(controller, texts);
        return custom?.call(context, view, showVersion: showVersion) ??
            DefaultUpdateFooter(view, showVersion: showVersion);
      },
    );
  }
}

/// O rodapé padrão, a partir da visão. Use num `footerBuilder` para
/// embrulhar ou complementar o padrão. Precisa de um `UpdateScope` acima
/// (estilo e peças).
class DefaultUpdateFooter extends StatelessWidget {
  final UpdateFooterView view;
  final bool showVersion;
  const DefaultUpdateFooter(this.view,
      {super.key, this.showVersion = true});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final c = updateComponentsOf(context);
    final version = c.footerVersion.apply(context, view.versionText,
        Text(view.versionText, style: s.footerVersionStyle));
    final Widget action;
    switch (view.action) {
      case UpdateFooterHidden():
        // Desligada: só a versão.
        return showVersion ? version : const SizedBox.shrink();
      case final UpdateFooterAvailable a:
        action = c.footerUpdateButton.apply(context, a, _UpdateButton(a));
      case final UpdateFooterManualCheck m:
        action = c.footerManualCheck.apply(context, m, _ManualCheck(m));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      action,
      if (showVersion) ...[const SizedBox(width: 12), version],
    ]);
  }
}

class _ManualCheck extends StatelessWidget {
  final UpdateFooterManualCheck view;
  const _ManualCheck(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final color = s.tone(view.tone);
    final small = s.footerLinkStyle.copyWith(color: color);

    Widget status(Widget icon) => ConstrainedBox(
          key: const ValueKey('update-footer-status'),
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            const SizedBox(width: 6),
            Text(view.text, style: small),
          ]),
        );

    return switch (view.check) {
      ManualCheck.checking => status(SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
              strokeWidth: 2, valueColor: AlwaysStoppedAnimation(color)),
        )),
      ManualCheck.upToDate =>
        status(Icon(s.icons.pass, size: 16, color: color)),
      ManualCheck.failed => status(Icon(s.icons.error, size: 16, color: color)),
      ManualCheck.idle => Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('update-footer-check'),
            onTap: view.onCheck,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(s.icons.refresh, size: 16, color: color),
                  const SizedBox(width: 6),
                  Text(view.text,
                      style:
                          small.copyWith(decoration: TextDecoration.underline)),
                ]),
              ),
            ),
          ),
        ),
    };
  }
}

/// Botão destacado que pulsa (escala + brilho) até o usuário abrir o modal.
class _UpdateButton extends StatelessWidget {
  final UpdateFooterAvailable view;
  const _UpdateButton(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final radius = BorderRadius.circular(s.footerButtonRadius);
    final button = Material(
      key: const ValueKey('update-footer-available'),
      color: s.accent,
      borderRadius: radius,
      child: InkWell(
        onTap: view.onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s.icons.footerUpdate, size: 18, color: s.onAccent),
              const SizedBox(width: 8),
              Text(view.label, style: s.footerButtonStyle),
            ]),
          ),
        ),
      ),
    );

    // Área de toque de 48 px (tablet), com o botão centralizado.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(
        widthFactor: 1,
        child: UpdatePulse(
            active: view.pulsing, borderRadius: radius, child: button),
      ),
    );
  }
}
