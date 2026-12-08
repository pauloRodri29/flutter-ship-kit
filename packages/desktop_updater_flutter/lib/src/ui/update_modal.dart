import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/material.dart';

import '../blocker_codes.dart';
import '../controller.dart';
import '../criteria.dart';
import '../texts.dart';
import 'scope.dart';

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

/// "Novidades da versão X": aparece logo que o app reabre atualizado.
class WhatsNewModal extends StatelessWidget {
  final WhatsNew whatsNew;
  final VoidCallback onClose;
  const WhatsNewModal(
      {super.key, required this.whatsNew, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:texts, :style) = UpdateScope.of(context);
    final text = Theme.of(context).textTheme;
    return _Frame(children: [
      Icon(Icons.celebration_outlined,
          size: 40, color: style.accentOf(context)),
      const SizedBox(height: 12),
      Text(texts.whatsNewTitle(whatsNew.version), style: text.headlineSmall),
      const SizedBox(height: 8),
      Text(texts.whatsNewSubtitle, style: text.bodyMedium),
      const SizedBox(height: 20),
      for (final note in whatsNew.notes)
        _Line(
            icon: Icons.check_circle_outline, color: style.success, text: note),
      const SizedBox(height: 24),
      _Button.primary(label: texts.gotIt, onTap: onClose),
    ]);
  }
}

/// O modal da atualização (versões, notas, status, motivos e botões).
class UpdateModal extends StatelessWidget {
  const UpdateModal({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = UpdateScope.of(context).controller;
    // Escuta por conta própria: como `const`, o pai não o reconstrói.
    return ListenableBuilder(
        listenable: controller, builder: (context, _) => _build(context));
  }

  Widget _build(BuildContext context) {
    final UpdateScope(:controller, :texts, :style) = UpdateScope.of(context);
    final text = Theme.of(context).textTheme;
    final state = controller.state;
    final candidate = controller.candidate;

    return _Frame(children: [
      Text(texts.title, style: text.headlineSmall),
      const SizedBox(height: 8),
      Text(controller.canPostpone ? texts.subtitle : texts.requiredSubtitle,
          style: text.bodyMedium),
      if (candidate != null) ...[
        const SizedBox(height: 20),
        Row(children: [
          _Version(texts.currentVersion,
              '${controller.installedVersion}+${controller.installedBuild}'),
          _Version(texts.newVersion,
              '${candidate.version}+${candidate.manifest.build}'),
        ]),
        const SizedBox(height: 20),
        _ReleaseNotes(manifest: candidate.manifest),
      ],
      const SizedBox(height: 20),
      _Status(state: state),
      if (state is HasBlockers && state.blockers.isNotEmpty) ...[
        const SizedBox(height: 20),
        _Blockers(blockers: state.blockers),
      ],
      if (controller.countdown != null) ...[
        const SizedBox(height: 16),
        Text(texts.countdown(controller.countdown!),
            style: text.titleSmall?.copyWith(color: style.warning)),
      ],
      const SizedBox(height: 16),
      Text(texts.restartNotice,
          style: text.bodySmall?.copyWith(color: Theme.of(context).hintColor)),
      const SizedBox(height: 24),
      _Actions(state: state),
    ]);
  }
}

class _Version extends StatelessWidget {
  final String label;
  final String value;
  const _Version(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.titleMedium),
      ]),
    );
  }
}

class _ReleaseNotes extends StatelessWidget {
  final UpdateManifest manifest;
  const _ReleaseNotes({required this.manifest});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:texts, :style) = UpdateScope.of(context);
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(texts.releaseNotes, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (manifest.notes.isEmpty)
        Text(texts.noReleaseNotes,
            style:
                theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
      for (final note in manifest.notes)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('•  $note', style: theme.textTheme.bodyMedium),
        ),
      if (manifest.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(texts.warnings, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final w in manifest.warnings)
          _Line(
            icon: switch (w.level) {
              WarningLevel.info => Icons.info_outline,
              WarningLevel.actionRequired => Icons.warning_amber_rounded,
              WarningLevel.check => Icons.fact_check_outlined,
            },
            color: w.level == WarningLevel.info
                ? style.accentOf(context)
                : style.warning,
            text: w.text,
          ),
      ],
    ]);
  }
}

class _Status extends StatelessWidget {
  final UpdateState state;
  const _Status({required this.state});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :style) = UpdateScope.of(context);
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

    if (controller.installing || state is UpdateInstalling) {
      return spinner(texts.installing);
    }
    if (controller.lastError != null) {
      final step = controller.failedStep;
      return _Line(
          icon: Icons.error_outline,
          color: style.danger,
          text: step == null ? texts.error : texts.stepFailed(step));
    }
    return switch (state) {
      UpdateIdle() || UpdateChecking() => spinner(texts.checking),
      UpdateUpToDate() => _Line(
          icon: Icons.check_circle_outline,
          color: style.success,
          text: texts.upToDate),
      UpdateDownloading(:final progress) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${texts.downloading} ${(progress.fraction * 100).floor()}%',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 8,
              color: style.accentOf(context),
            ),
          ),
        ]),
      UpdateReady() => _Line(
          icon: Icons.download_done,
          color: style.success,
          text: texts.downloaded),
      UpdateFailed(:final kind) => _Line(
          icon: Icons.error_outline,
          color: style.danger,
          text: kind == UpdateErrorKind.rejected ? texts.invalid : texts.error),
      _ => const SizedBox.shrink(), // disponível: os botões dizem o resto
    };
  }
}

/// "Antes de atualizar": os critérios do projeto como checklist (✓ aceito,
/// ✗ recusado com a ação de correção, ! pede "Estou ciente") e os motivos do
/// motor (bateria, disco, conexão...).
class _Blockers extends StatelessWidget {
  final List<UpdateBlocker> blockers;
  const _Blockers({required this.blockers});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :style) = UpdateScope.of(context);
    final theme = Theme.of(context);
    final needsAck = blockers.any((b) => !b.blocking);
    final engine = blockers.where((b) => b.code != KitBlockerCodes.criterion);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(style.radius / 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(texts.beforeUpdate, style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        for (final st in controller.criteriaStates) _CriterionRow(state: st),
        for (final b in engine)
          _Line(
            icon: b.blocking ? Icons.block : Icons.info_outline,
            color: b.blocking ? style.danger : style.warning,
            text: texts.blockerMessage(b),
          ),
        if (needsAck) ...[
          const SizedBox(height: 8),
          InkWell(
            onTap: () => controller.setAcknowledged(!controller.acknowledged),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Checkbox(
                  value: controller.acknowledged,
                  onChanged: (v) => controller.setAcknowledged(v ?? false),
                ),
                Expanded(
                    child: Text(texts.acknowledge,
                        style: theme.textTheme.bodyMedium)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class _CriterionRow extends StatelessWidget {
  final CriterionState state;
  const _CriterionRow({required this.state});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :style) = UpdateScope.of(context);
    final CriterionState(:criterion, :result) = state;
    final (icon, color) = switch (result.status) {
      CriterionStatus.pass => (Icons.check_circle_outline, style.success),
      CriterionStatus.fail => (Icons.cancel_outlined, style.danger),
      CriterionStatus.acknowledge => (Icons.info_outline, style.warning),
    };
    final message = result.message;
    final fix = criterion.fix;
    final fixing = controller.isFixing(criterion.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Line(
        icon: icon,
        color: color,
        text: message == null || message.isEmpty || result.passed
            ? criterion.label
            : '${criterion.label}: $message',
      ),
      if (fix != null && result.blocks) ...[
        _Button.primary(
          label: fixing ? texts.running : fix.label,
          loading: fixing,
          onTap: fixing ? null : () => controller.runFix(criterion.id),
        ),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _Actions extends StatelessWidget {
  final UpdateState state;
  const _Actions({required this.state});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts) = UpdateScope.of(context);
    final busy = controller.installing || state is UpdateInstalling;
    final _Button? primary = switch (state) {
      _ when busy => null,
      _ when controller.lastError != null =>
        _Button.primary(label: texts.retry, onTap: controller.retry),
      UpdateAvailable(:final blockers) => _Button.primary(
          label: texts.download,
          onTap: blockers.any((b) =>
                  b.blocking &&
                  (b.code == BlockerCodes.meteredConnection ||
                      b.code == BlockerCodes.lowDiskSpace))
              ? null
              : controller.download),
      UpdateReady(:final isBlocked, :final needsAcknowledgement) =>
        _Button.primary(
            label: texts.updateNow,
            onTap:
                isBlocked || (needsAcknowledgement && !controller.acknowledged)
                    ? null
                    : controller.install),
      UpdateFailed() =>
        _Button.primary(label: texts.retry, onTap: controller.retry),
      _ => null,
    };
    final showLater = controller.canPostpone && !busy;

    // Um embaixo do outro, largura cheia: cabe em qualquer idioma.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (primary != null) primary,
      if (showLater && primary != null) const SizedBox(height: 12),
      if (showLater)
        _Button.secondary(
          label: state is UpdateUpToDate ? texts.close : texts.updateLater,
          onTap: controller.postpone,
        ),
    ]);
  }
}

class _Button extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool loading;
  const _Button.primary({required this.label, this.onTap, this.loading = false})
      : primary = true;
  const _Button.secondary({required this.label, this.onTap})
      : primary = false,
        loading = false;

  @override
  Widget build(BuildContext context) {
    final accent = UpdateScope.of(context).style.accentOf(context);
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (loading) ...[
        const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 10),
      ],
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ]);
    const size = Size.fromHeight(48);
    return primary
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
                minimumSize: size, backgroundColor: accent),
            child: child)
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(minimumSize: size),
            child: child);
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Line({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ]),
    );
  }
}
