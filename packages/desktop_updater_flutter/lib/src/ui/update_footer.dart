import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/material.dart';

import '../controller.dart';
import 'scope.dart';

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
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final version = Text(
          texts.versionLabel(controller.installedVersion),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
        );
        if (!controller.enabled) {
          return showVersion ? version : const SizedBox.shrink();
        }

        final Widget action = controller.hasUpdate
            ? _PulsingUpdateButton(
                label: switch (controller.state) {
                  UpdateDownloading(:final progress) =>
                    texts.downloadingPercent((progress.fraction * 100).floor()),
                  UpdateReady() => texts.readyToInstall,
                  _ => texts.available,
                },
                pulsing: !controller.modalOpen,
                onTap: controller.openModal,
              )
            : _ManualCheck(check: controller.manualCheck);

        return Row(mainAxisSize: MainAxisSize.min, children: [
          action,
          if (showVersion) ...[const SizedBox(width: 12), version],
        ]);
      },
    );
  }
}

class _ManualCheck extends StatelessWidget {
  final ManualCheck check;
  const _ManualCheck({required this.check});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :style) = UpdateScope.of(context);
    final theme = Theme.of(context);
    final hint = theme.hintColor;
    final small = theme.textTheme.bodySmall;

    Widget status(Widget icon, String text, Color color) => ConstrainedBox(
          key: const ValueKey('update-footer-status'),
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            const SizedBox(width: 6),
            Text(text, style: small?.copyWith(color: color)),
          ]),
        );

    return switch (check) {
      ManualCheck.checking => status(
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
                strokeWidth: 2, valueColor: AlwaysStoppedAnimation(hint)),
          ),
          texts.checkingShort,
          hint),
      ManualCheck.upToDate => status(
          Icon(Icons.check_circle_outline, size: 16, color: style.success),
          texts.upToDateShort,
          style.success),
      ManualCheck.failed => status(
          Icon(Icons.error_outline, size: 16, color: style.danger),
          texts.checkFailed,
          style.danger),
      ManualCheck.idle => Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('update-footer-check'),
            onTap: controller.checkForUpdates,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.refresh, size: 16, color: hint),
                  const SizedBox(width: 6),
                  Text(texts.checkUpdate,
                      style: small?.copyWith(
                          color: hint, decoration: TextDecoration.underline)),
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
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void initState() {
    super.initState();
    _apply();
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
    final accent = UpdateScope.of(context).style.accentOf(context);
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    final button = Material(
      key: const ValueKey('update-footer-available'),
      color: accent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.system_update_alt, size: 18, color: onAccent),
              const SizedBox(width: 8),
              Text(widget.label,
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: onAccent, fontWeight: FontWeight.bold)),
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
              scale: 1 + 0.06 * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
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
