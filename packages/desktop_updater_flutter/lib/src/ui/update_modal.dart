import 'package:flutter/material.dart';

import '../controller.dart';
import '../texts.dart';
import 'scope.dart';
import 'views.dart';

/// Camada do modal de atualização e do "Novidades". Coloque no topo do app:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => UpdateOverlay(
///     controller: appUpdate,
///     texts: UpdateTexts.pt(appName: 'Meu App'),
///     child: child!,
///   ),
/// )
/// ```
///
/// Aparece em qualquer tela, inclusive antes do login.
class UpdateOverlay extends StatelessWidget {
  final UpdateController controller;
  final UpdateTexts texts;
  final UpdateStyle style;
  final Widget child;

  const UpdateOverlay({
    super.key,
    required this.controller,
    required this.texts,
    this.style = const UpdateStyle(),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return UpdateScope(
      controller: controller,
      texts: texts,
      style: style,
      child: ListenableBuilder(
        listenable: controller,
        child: child,
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            child!,
            // A atualização tem prioridade (ex.: crítica logo depois de outra).
            if (controller.modalOpen)
              const UpdateModal()
            else if (controller.whatsNew != null)
              WhatsNewModal(
                whatsNew: controller.whatsNew!,
                onClose: controller.dismissWhatsNew,
              ),
          ],
        ),
      ),
    );
  }
}

/// "Novidades da versão X": aparece logo que o app reabre atualizado.
class WhatsNewModal extends StatelessWidget {
  final WhatsNew whatsNew;
  final VoidCallback onClose;
  const WhatsNewModal(
      {super.key, required this.whatsNew, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final texts = UpdateScope.of(context).texts;
    return _DefaultWhatsNew(WhatsNewView.from(whatsNew, texts, onClose));
  }
}

/// O modal da atualização (versões, notas, status, motivos e botões).
class UpdateModal extends StatelessWidget {
  const UpdateModal({super.key});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts) = UpdateScope.of(context);
    // Escuta por conta própria: como `const`, o pai não o reconstrói.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) =>
          _DefaultModal(UpdateModalView.from(controller, texts)),
    );
  }
}

// ---------------------------------------------------------------------------
// Padrão: só desenha o que a visão manda, com os tokens resolvidos.
// ---------------------------------------------------------------------------

ResolvedUpdateStyle _style(BuildContext context) =>
    UpdateScope.of(context).style.resolve(context);

class _Frame extends StatelessWidget {
  final List<Widget> children;
  const _Frame({required this.children});

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ModalBarrier(color: s.barrier),
          Center(
            child: Container(
              constraints: BoxConstraints(
                  maxWidth: s.maxWidth, maxHeight: s.maxHeight),
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: s.surface,
                borderRadius: BorderRadius.circular(s.radius),
                border: Border.all(color: s.border),
              ),
              child: SingleChildScrollView(
                padding: s.padding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DefaultWhatsNew extends StatelessWidget {
  final WhatsNewView view;
  const _DefaultWhatsNew(this.view);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    return _Frame(children: [
      Icon(s.icons.whatsNew, size: 40, color: s.accent),
      const SizedBox(height: 12),
      Text(view.title, style: s.titleStyle),
      const SizedBox(height: 8),
      Text(view.subtitle, style: s.subtitleStyle),
      SizedBox(height: s.gap),
      for (final note in view.notes)
        _Line(UpdateLineView(
            text: note, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
      const SizedBox(height: 24),
      _Button(view.close),
    ]);
  }
}

class _DefaultModal extends StatelessWidget {
  final UpdateModalView view;
  const _DefaultModal(this.view);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final v = view;
    final gap = SizedBox(height: s.gap);

    return _Frame(children: [
      Text(v.title, style: s.titleStyle),
      const SizedBox(height: 8),
      Text(v.subtitle, style: s.subtitleStyle),
      if (v.current != null && v.next != null) ...[
        gap,
        Row(children: [_Version(v.current!), _Version(v.next!)]),
      ],
      if (v.releaseNotes != null) ...[gap, _ReleaseNotes(v.releaseNotes!)],
      gap,
      _Status(v.status),
      if (v.checklist != null) ...[gap, _Checklist(v.checklist!)],
      if (v.countdown != null) ...[
        const SizedBox(height: 16),
        Text(v.countdown!, style: s.countdownStyle),
      ],
      const SizedBox(height: 16),
      Text(v.restartNotice, style: s.captionStyle),
      const SizedBox(height: 24),
      _Actions(primary: v.primary, secondary: v.secondary),
    ]);
  }
}

class _Version extends StatelessWidget {
  final UpdateVersionView view;
  const _Version(this.view);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.label, style: s.captionStyle),
        const SizedBox(height: 4),
        Text(view.value, style: s.versionValueStyle),
      ]),
    );
  }
}

class _ReleaseNotes extends StatelessWidget {
  final UpdateReleaseNotesView view;
  const _ReleaseNotes(this.view);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(view.title, style: s.sectionStyle),
      const SizedBox(height: 8),
      if (view.notes.isEmpty)
        Text(view.emptyText, style: s.bodyStyle.copyWith(color: s.muted)),
      for (final note in view.notes)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('•  $note', style: s.bodyStyle),
        ),
      if (view.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(view.warningsTitle, style: s.sectionStyle),
        const SizedBox(height: 8),
        for (final w in view.warnings) _Line(w),
      ],
    ]);
  }
}

class _Status extends StatelessWidget {
  final UpdateStatusView status;
  const _Status(this.status);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);

    Widget spinner(String text) => Row(children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: s.accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: s.bodyStyle)),
        ]);

    Widget line(String text, UpdateTone tone, UpdateIconKind icon) =>
        _Line(UpdateLineView(text: text, tone: tone, icon: icon));

    return switch (status) {
      UpdateStatusChecking(:final text) ||
      UpdateStatusInstalling(:final text) =>
        spinner(text),
      UpdateStatusUpToDate(:final text) =>
        line(text, UpdateTone.success, UpdateIconKind.pass),
      UpdateStatusDownloading(:final text, :final fraction) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: s.bodyStyle),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              color: s.accent,
            ),
          ),
        ]),
      UpdateStatusReady(:final text) =>
        line(text, UpdateTone.success, UpdateIconKind.downloaded),
      UpdateStatusError(:final text) =>
        line(text, UpdateTone.danger, UpdateIconKind.error),
      UpdateStatusNone() => const SizedBox.shrink(),
    };
  }
}

/// "Antes de atualizar": os critérios do projeto como checklist (✓ aceito,
/// ✗ recusado com a ação de correção, ! pede "Estou ciente") e os motivos do
/// motor (bateria, disco, conexão...).
class _Checklist extends StatelessWidget {
  final UpdateChecklistView view;
  const _Checklist(this.view);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final ack = view.acknowledge;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: s.panel,
        borderRadius: BorderRadius.circular(s.radius / 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.title, style: s.sectionStyle),
        const SizedBox(height: 10),
        for (final c in view.criteria) _CriterionRow(c),
        for (final line in view.engine) _Line(line),
        if (ack != null) ...[
          const SizedBox(height: 8),
          InkWell(
            onTap: () => ack.onChanged(!ack.value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Checkbox(
                  value: ack.value,
                  activeColor: s.accent,
                  checkColor: s.onAccent,
                  onChanged: (v) => ack.onChanged(v ?? false),
                ),
                Expanded(child: Text(ack.text, style: s.bodyStyle)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class _CriterionRow extends StatelessWidget {
  final UpdateCriterionView view;
  const _CriterionRow(this.view);

  @override
  Widget build(BuildContext context) {
    final fix = view.fix;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Line(view.line),
      if (fix != null) ...[
        _Button(fix),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _Actions extends StatelessWidget {
  final UpdateAction? primary;
  final UpdateAction? secondary;
  const _Actions({this.primary, this.secondary});

  @override
  Widget build(BuildContext context) {
    // Um embaixo do outro, largura cheia: cabe em qualquer idioma.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (primary != null) _Button(primary!),
      if (primary != null && secondary != null) const SizedBox(height: 12),
      if (secondary != null) _Button(secondary!),
    ]);
  }
}

class _Button extends StatelessWidget {
  final UpdateAction action;
  const _Button(this.action);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (action.loading) ...[
        SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: s.accent)),
        const SizedBox(width: 10),
      ],
      Flexible(child: Text(action.label, textAlign: TextAlign.center)),
    ]);
    final size = Size.fromHeight(s.buttonHeight);
    final border = s.secondaryBorder;
    return action.primary
        ? FilledButton(
            onPressed: action.onTap,
            style: FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: s.accent,
              foregroundColor: s.onAccent,
              textStyle: s.buttonTextStyle,
            ),
            child: child)
        : OutlinedButton(
            onPressed: action.onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              foregroundColor: s.accent,
              textStyle: s.buttonTextStyle,
              side: border == null ? null : BorderSide(color: border),
            ),
            child: child);
  }
}

class _Line extends StatelessWidget {
  final UpdateLineView line;
  const _Line(this.line);

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(s.icons.of(line.icon), size: 20, color: s.tone(line.tone)),
        const SizedBox(width: 10),
        Expanded(child: Text(line.text, style: s.bodyStyle)),
      ]),
    );
  }
}
