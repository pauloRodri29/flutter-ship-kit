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
// Padrão: só desenha o que a visão manda.
// ---------------------------------------------------------------------------

Color _toneColor(BuildContext context, UpdateTone tone) {
  final style = UpdateScope.of(context).style;
  return switch (tone) {
    UpdateTone.neutral => Theme.of(context).hintColor,
    UpdateTone.info => style.accentOf(context),
    UpdateTone.success => style.success,
    UpdateTone.warning => style.warning,
    UpdateTone.danger => style.danger,
  };
}

IconData _iconOf(UpdateIconKind kind) => switch (kind) {
      UpdateIconKind.pass => Icons.check_circle_outline,
      UpdateIconKind.fail => Icons.cancel_outlined,
      UpdateIconKind.acknowledge => Icons.info_outline,
      UpdateIconKind.blocked => Icons.block,
      UpdateIconKind.info => Icons.info_outline,
      UpdateIconKind.warning => Icons.warning_amber_rounded,
      UpdateIconKind.check => Icons.fact_check_outlined,
      UpdateIconKind.error => Icons.error_outline,
      UpdateIconKind.downloaded => Icons.download_done,
    };

class _Frame extends StatelessWidget {
  final List<Widget> children;
  const _Frame({required this.children});

  @override
  Widget build(BuildContext context) {
    final style = UpdateScope.of(context).style;
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ModalBarrier(color: style.barrier),
          Center(
            child: Container(
              constraints:
                  BoxConstraints(maxWidth: style.maxWidth, maxHeight: 720),
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(style.radius),
                border: Border.all(color: theme.dividerColor),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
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
    final style = UpdateScope.of(context).style;
    final text = Theme.of(context).textTheme;
    return _Frame(children: [
      Icon(Icons.celebration_outlined,
          size: 40, color: style.accentOf(context)),
      const SizedBox(height: 12),
      Text(view.title, style: text.headlineSmall),
      const SizedBox(height: 8),
      Text(view.subtitle, style: text.bodyMedium),
      const SizedBox(height: 20),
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
    final style = UpdateScope.of(context).style;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final v = view;

    return _Frame(children: [
      Text(v.title, style: text.headlineSmall),
      const SizedBox(height: 8),
      Text(v.subtitle, style: text.bodyMedium),
      if (v.current != null && v.next != null) ...[
        const SizedBox(height: 20),
        Row(children: [_Version(v.current!), _Version(v.next!)]),
      ],
      if (v.releaseNotes != null) ...[
        const SizedBox(height: 20),
        _ReleaseNotes(v.releaseNotes!),
      ],
      const SizedBox(height: 20),
      _Status(v.status),
      if (v.checklist != null) ...[
        const SizedBox(height: 20),
        _Checklist(v.checklist!),
      ],
      if (v.countdown != null) ...[
        const SizedBox(height: 16),
        Text(v.countdown!,
            style: text.titleSmall?.copyWith(color: style.warning)),
      ],
      const SizedBox(height: 16),
      Text(v.restartNotice,
          style: text.bodySmall?.copyWith(color: theme.hintColor)),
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
    final theme = Theme.of(context);
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.label,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
        const SizedBox(height: 4),
        Text(view.value, style: theme.textTheme.titleMedium),
      ]),
    );
  }
}

class _ReleaseNotes extends StatelessWidget {
  final UpdateReleaseNotesView view;
  const _ReleaseNotes(this.view);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(view.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (view.notes.isEmpty)
        Text(view.emptyText,
            style:
                theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
      for (final note in view.notes)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('•  $note', style: theme.textTheme.bodyMedium),
        ),
      if (view.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(view.warningsTitle, style: theme.textTheme.titleSmall),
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
    final style = UpdateScope.of(context).style;
    final theme = Theme.of(context);

    Widget spinner(String text) => Row(children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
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
          Text(text, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              color: style.accentOf(context),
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
    final style = UpdateScope.of(context).style;
    final theme = Theme.of(context);
    final ack = view.acknowledge;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(style.radius / 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.title, style: theme.textTheme.titleSmall),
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
                  onChanged: (v) => ack.onChanged(v ?? false),
                ),
                Expanded(
                    child: Text(ack.text, style: theme.textTheme.bodyMedium)),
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
    final accent = UpdateScope.of(context).style.accentOf(context);
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (action.loading) ...[
        const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 10),
      ],
      Flexible(child: Text(action.label, textAlign: TextAlign.center)),
    ]);
    const size = Size.fromHeight(48);
    return action.primary
        ? FilledButton(
            onPressed: action.onTap,
            style: FilledButton.styleFrom(
                minimumSize: size, backgroundColor: accent),
            child: child)
        : OutlinedButton(
            onPressed: action.onTap,
            style: OutlinedButton.styleFrom(minimumSize: size),
            child: child);
  }
}

class _Line extends StatelessWidget {
  final UpdateLineView line;
  const _Line(this.line);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_iconOf(line.icon), size: 20, color: _toneColor(context, line.tone)),
        const SizedBox(width: 10),
        Expanded(
            child: Text(line.text,
                style: Theme.of(context).textTheme.bodyMedium)),
      ]),
    );
  }
}
