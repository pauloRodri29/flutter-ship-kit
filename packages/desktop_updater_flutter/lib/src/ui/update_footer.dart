import 'package:flutter/material.dart';

import '../controller.dart';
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
class UpdateFooter extends StatelessWidget {
  /// Mostra "Versão X" ao lado.
  final bool showVersion;
  const UpdateFooter({super.key, this.showVersion = true});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts) = UpdateScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _DefaultFooter(
          UpdateFooterView.from(controller, texts),
          showVersion: showVersion),
    );
  }
}

ResolvedUpdateStyle _style(BuildContext context) =>
    UpdateScope.of(context).style.resolve(context);

class _DefaultFooter extends StatelessWidget {
  final UpdateFooterView view;
  final bool showVersion;
  const _DefaultFooter(this.view, {required this.showVersion});

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final version = Text(view.versionText, style: s.footerVersionStyle);
    final Widget action = switch (view.action) {
      // Desligada: só a versão.
      UpdateFooterHidden() =>
        showVersion ? version : const SizedBox.shrink(),
      UpdateFooterAvailable(:final label, :final pulsing, :final onTap) =>
        _PulsingUpdateButton(label: label, pulsing: pulsing, onTap: onTap),
      final UpdateFooterManualCheck m => _ManualCheck(m),
    };
    if (view.action is UpdateFooterHidden) return action;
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
    final s = _style(context);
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
      ManualCheck.failed =>
        status(Icon(s.icons.error, size: 16, color: color)),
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
                      style: small.copyWith(
                          decoration: TextDecoration.underline)),
                ]),
              ),
            ),
          ),
        ),
    };
  }
}

/// Botão destacado que pulsa (escala + brilho) até o usuário abrir o modal.
class _PulsingUpdateButton extends StatefulWidget {
  final String label;
  final bool pulsing;
  final VoidCallback onTap;
  const _PulsingUpdateButton(
      {required this.label, required this.pulsing, required this.onTap});

  @override
  State<_PulsingUpdateButton> createState() => _PulsingUpdateButtonState();
}

class _PulsingUpdateButtonState extends State<_PulsingUpdateButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Duração vem do estilo (UpdateScope), que pode mudar.
    final duration = _style(context).pulseDuration;
    if (_pulse.duration != duration) {
      _pulse.duration = duration;
      _apply();
    }
  }

  @override
  void didUpdateWidget(covariant _PulsingUpdateButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulsing != widget.pulsing) _apply();
  }

  void _apply() {
    if (widget.pulsing) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final accent = s.accent;
    final radius = BorderRadius.circular(s.footerButtonRadius);
    final button = Material(
      key: const ValueKey('update-footer-available'),
      color: accent,
      borderRadius: radius,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s.icons.footerUpdate, size: 18, color: s.onAccent),
              const SizedBox(width: 8),
              Text(widget.label, style: s.footerButtonStyle),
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
        child: AnimatedBuilder(
          animation: _pulse,
          child: button,
          builder: (context, child) {
            final t = Curves.easeInOut.transform(_pulse.value);
            return Transform.scale(
              scale: 1 + s.pulseScale * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.45 * t),
                      blurRadius: 6 + 10 * t,
                      spreadRadius: 1 + 3 * t,
                    ),
                  ],
                ),
                child: child,
              ),
            );
          },
        ),
      ),
    );
  }
}
