import 'package:flutter/material.dart';

import '../controller.dart';
import 'parts.dart';
import 'scope.dart';
import 'views.dart';

/// O ponto de acesso à atualização: onde o usuário vê a versão, verifica se
/// há uma nova e abre o modal. Não tem lugar fixo: coloque quantos quiser,
/// onde quiser (rodapé, AppBar, menu lateral, configurações).
///
/// Presets prontos, todos com os textos, as cores e os ícones do kit
/// (`UpdateTexts`, `UpdateStyle`, `UpdateIcons`):
///
/// | Preset | Para | Com versão nova |
/// |---|---|---|
/// | `UpdateAccess()` | rodapé, barra inferior | botão "Atualização disponível" pulsando, com o download |
/// | `UpdateAccess.icon()` | AppBar, barra de ferramentas | ícone com ponto de aviso e anel de progresso |
/// | `UpdateAccess.tile()` | menu lateral, configurações, "Sobre" | `ListTile` com o status e o progresso |
/// | `UpdateAccess.banner()` | topo de uma tela | faixa com o botão "Ver" (sem versão nova, não aparece) |
///
/// Atualização desligada (ex.: `flutter run` sem `--dart-define`): só a
/// versão (ou nada, no ícone e na faixa). Precisa de um [UpdateOverlay]
/// acima (ou de um [UpdateScope]).
///
/// Desenho próprio (nível 3): [builder] aqui (vale só para esta instância)
/// ou `accessBuilder` no `UpdateOverlay` (vale para todo `UpdateAccess()`
/// sem `builder`; os presets não usam).
class UpdateAccess extends StatelessWidget {
  /// Mostra "Versão X" (no `UpdateAccess()` e no `.tile()`).
  final bool showVersion;

  /// Desenho do zero só nesta instância. Vence o `accessBuilder` do
  /// `UpdateOverlay`.
  final UpdateAccessBuilder? builder;

  final _UpdateAccessPreset _preset;

  /// Versão e "Verificar atualização" / "Atualização disponível" lado a
  /// lado (o "rodapé" de até a 0.5.x).
  const UpdateAccess({super.key, this.showVersion = true, this.builder})
      : _preset = _UpdateAccessPreset.footer;

  /// Só o ícone, para AppBar e barras de ferramentas. A dica (tooltip) traz o
  /// texto do status.
  const UpdateAccess.icon({super.key})
      : showVersion = false,
        builder = null,
        _preset = _UpdateAccessPreset.icon;

  /// Um `ListTile`, para menu lateral, configurações ou "Sobre".
  const UpdateAccess.tile({super.key, this.showVersion = true})
      : builder = null,
        _preset = _UpdateAccessPreset.tile;

  /// Faixa no topo de uma tela, só quando há versão nova (some com o modal
  /// aberto).
  const UpdateAccess.banner({super.key})
      : showVersion = false,
        builder = null,
        _preset = _UpdateAccessPreset.banner;

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :accessBuilder) =
        UpdateScope.of(context);
    final custom = builder ??
        (_preset == _UpdateAccessPreset.footer ? accessBuilder : null);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final view = UpdateAccessView.from(controller, texts);
        if (custom != null) {
          return custom(context, view, showVersion: showVersion);
        }
        return switch (_preset) {
          _UpdateAccessPreset.footer =>
            DefaultUpdateAccess(view, showVersion: showVersion),
          _UpdateAccessPreset.icon => _AccessIcon(view),
          _UpdateAccessPreset.tile =>
            _AccessTile(view, showVersion: showVersion),
          _UpdateAccessPreset.banner =>
            _AccessBanner(view, openLabel: texts.openUpdate),
        };
      },
    );
  }
}

enum _UpdateAccessPreset { footer, icon, tile, banner }

/// Nome de até a 0.5.x: o mesmo widget (`UpdateFooter()` = `UpdateAccess()`).
typedef UpdateFooter = UpdateAccess;

/// Nome de até a 0.5.x de [DefaultUpdateAccess].
typedef DefaultUpdateFooter = DefaultUpdateAccess;

/// O `UpdateAccess()` padrão (o "rodapé"), a partir da visão. Use num
/// `accessBuilder` para embrulhar ou complementar o padrão. Precisa de um `UpdateScope` acima
/// (estilo e peças).
class DefaultUpdateAccess extends StatelessWidget {
  final UpdateAccessView view;
  final bool showVersion;
  const DefaultUpdateAccess(this.view, {super.key, this.showVersion = true});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final c = updateComponentsOf(context);
    final version = c.footerVersion.apply(context, view.versionText,
        Text(view.versionText, style: s.footerVersionStyle));
    final Widget action;
    switch (view.action) {
      case UpdateAccessHidden():
        // Desligada: só a versão.
        return showVersion ? version : const SizedBox.shrink();
      case final UpdateAccessAvailable a:
        action = c.footerUpdateButton.apply(context, a, _UpdateButton(a));
      case final UpdateAccessManualCheck m:
        action = c.footerManualCheck.apply(context, m, _ManualCheck(m));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      action,
      if (showVersion) ...[const SizedBox(width: 12), version],
    ]);
  }
}

class _ManualCheck extends StatelessWidget {
  final UpdateAccessManualCheck view;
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
  final UpdateAccessAvailable view;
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
      // heightFactor: sem ele o Center ocupa toda a altura que recebe (no
      // bottomNavigationBar do Scaffold, a tela inteira).
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: UpdatePulse(
            active: view.pulsing, borderRadius: radius, child: button),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Presets
// ---------------------------------------------------------------------------

/// Ícone de status do "Verificar atualização" (girando, ok, erro ou o de
/// atualizar), na cor do tom.
Widget _checkIcon(ResolvedUpdateStyle s, UpdateAccessManualCheck m,
    {double size = 20}) {
  final color = s.tone(m.tone);
  return switch (m.check) {
    ManualCheck.checking => SizedBox(
        width: size * 0.8,
        height: size * 0.8,
        child: CircularProgressIndicator(
            strokeWidth: 2, valueColor: AlwaysStoppedAnimation(color)),
      ),
    ManualCheck.upToDate => Icon(s.icons.pass, size: size, color: color),
    ManualCheck.failed => Icon(s.icons.error, size: size, color: color),
    ManualCheck.idle => Icon(s.icons.refresh, size: size),
  };
}

/// Ícone de "Atualização disponível": ponto de aviso e, no download, anel de
/// progresso em volta.
Widget _availableIcon(ResolvedUpdateStyle s, UpdateAccessAvailable a,
    {double size = 24}) {
  final ring = size + 12;
  return SizedBox(
    width: ring,
    height: ring,
    child: Stack(alignment: Alignment.center, children: [
      if (a.percent != null)
        SizedBox(
          width: ring,
          height: ring,
          child: CircularProgressIndicator(
            key: const ValueKey('update-access-progress'),
            value: a.percent! / 100,
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation(s.accent),
            backgroundColor: s.accent.withValues(alpha: 0.15),
          ),
        ),
      Icon(s.icons.footerUpdate, size: size, color: s.accent),
      Positioned(
        top: 4,
        right: 4,
        child: Container(
          key: const ValueKey('update-access-badge'),
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: s.accent,
            shape: BoxShape.circle,
            border: Border.all(color: s.surface, width: 1.5),
          ),
        ),
      ),
    ]),
  );
}

class _AccessIcon extends StatelessWidget {
  final UpdateAccessView view;
  const _AccessIcon(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return switch (view.action) {
      UpdateAccessHidden() => const SizedBox.shrink(),
      final UpdateAccessManualCheck m => IconButton(
          key: const ValueKey('update-access-icon'),
          tooltip: '${m.text}\n${view.versionText}',
          onPressed: m.onCheck,
          icon: _checkIcon(s, m, size: 24),
        ),
      final UpdateAccessAvailable a => UpdatePulse(
          active: a.pulsing,
          borderRadius: BorderRadius.circular(48),
          child: IconButton(
            key: const ValueKey('update-access-icon'),
            tooltip: a.label,
            onPressed: a.onTap,
            padding: EdgeInsets.zero,
            icon: _availableIcon(s, a),
          ),
        ),
    };
  }
}

class _AccessTile extends StatelessWidget {
  final UpdateAccessView view;
  final bool showVersion;
  const _AccessTile(this.view, {required this.showVersion});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final version = showVersion ? Text(view.versionText) : null;
    return switch (view.action) {
      UpdateAccessHidden() => showVersion
          ? ListTile(
              key: const ValueKey('update-access-tile'),
              leading: Icon(s.icons.info),
              title: Text(view.versionText),
            )
          : const SizedBox.shrink(),
      final UpdateAccessManualCheck m => ListTile(
          key: const ValueKey('update-access-tile'),
          leading: SizedBox(
              width: 24, height: 24, child: Center(child: _checkIcon(s, m))),
          title: Text(m.text,
              style: m.tone == UpdateTone.neutral
                  ? null
                  : TextStyle(color: s.tone(m.tone))),
          subtitle: version,
          onTap: m.onCheck,
        ),
      final UpdateAccessAvailable a => ListTile(
          key: const ValueKey('update-access-tile'),
          leading: UpdatePulse(
            active: a.pulsing,
            borderRadius: BorderRadius.circular(24),
            child: Icon(s.icons.footerUpdate, color: s.accent),
          ),
          title: Text(a.label,
              style: TextStyle(color: s.accent, fontWeight: FontWeight.w600)),
          subtitle: version,
          trailing: a.percent != null
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    key: const ValueKey('update-access-progress'),
                    value: a.percent! / 100,
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation(s.accent),
                  ),
                )
              : const Icon(Icons.chevron_right),
          onTap: a.onTap,
        ),
    };
  }
}

class _AccessBanner extends StatelessWidget {
  final UpdateAccessView view;
  final String openLabel;
  const _AccessBanner(this.view, {required this.openLabel});

  @override
  Widget build(BuildContext context) {
    final action = view.action;
    // Só com versão nova e com o modal fechado (aberto, ele já mostra tudo).
    if (action is! UpdateAccessAvailable || !action.pulsing) {
      return const SizedBox.shrink();
    }
    final s = updateStyleOf(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('update-access-banner'),
      color: scheme.primaryContainer,
      child: SafeArea(
        bottom: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(children: [
              Icon(s.icons.footerUpdate, color: scheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(action.label,
                    style: TextStyle(color: scheme.onPrimaryContainer)),
              ),
              TextButton(
                key: const ValueKey('update-access-banner-open'),
                onPressed: action.onTap,
                child: Text(openLabel),
              ),
            ]),
          ),
          if (action.percent != null)
            LinearProgressIndicator(
              key: const ValueKey('update-access-progress'),
              value: action.percent! / 100,
              minHeight: 3,
            ),
        ]),
      ),
    );
  }
}
