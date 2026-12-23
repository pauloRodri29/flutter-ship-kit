/// Visões da interface: o que mostrar, já decidido, sem nenhum widget.
///
/// Toda regra de negócio da interface (qual botão, habilitado ou não, qual
/// status, qual texto) mora aqui, nos construtores `from(...)`. Os widgets
/// padrão e os personalizados só desenham o que a visão manda. Guia:
/// docs/13-interface-personalizada.md do kit.
library;

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/foundation.dart';

import '../blocker_codes.dart';
import '../controller.dart';
import '../criteria.dart';
import '../texts.dart';

/// Tom semântico de uma linha ou status. A cor real vem do estilo:
/// `neutral` → muted, `info` → accent, `success`, `warning`, `danger`.
enum UpdateTone { neutral, info, success, warning, danger }

/// Ícone semântico. O ícone real vem do estilo (`UpdateStyle.icons`).
enum UpdateIconKind {
  /// Aceito / em dia / nota do "Novidades".
  pass,

  /// Critério recusado.
  fail,

  /// Critério que pede "Estou ciente".
  acknowledge,

  /// Motivo do motor que impede seguir.
  blocked,

  /// Informação (aviso `info`, motivo que não bloqueia).
  info,

  /// Aviso que pede ação (`action_required`).
  warning,

  /// Aviso que exige confirmação (`check`).
  check,

  /// Erro.
  error,

  /// Instalador baixado.
  downloaded,
}

/// Uma ação (botão). `onTap == null` = desabilitada.
@immutable
class UpdateAction {
  final String label;
  final VoidCallback? onTap;
  final bool loading;

  /// Principal (destaque) ou secundária.
  final bool primary;

  const UpdateAction({
    required this.label,
    this.onTap,
    this.loading = false,
    this.primary = true,
  });

  bool get enabled => onTap != null && !loading;
}

/// Linha com ícone semântico.
@immutable
class UpdateLineView {
  final String text;
  final UpdateTone tone;
  final UpdateIconKind icon;
  const UpdateLineView(
      {required this.text, required this.tone, required this.icon});
}

/// Rótulo e valor de uma versão ("Versão atual", "1.0.0+8").
@immutable
class UpdateVersionView {
  final String label;
  final String value;
  const UpdateVersionView({required this.label, required this.value});
}

// ---------------------------------------------------------------------------
// Modal
// ---------------------------------------------------------------------------

/// Tudo o que o modal de atualização mostra.
@immutable
class UpdateModalView {
  final String title;

  /// `texts.subtitle` ou, quando não dá para adiar, `texts.requiredSubtitle`.
  final String subtitle;

  /// Não dá para adiar (`!controller.canPostpone`).
  final bool required;

  /// `null` quando não há versão nova.
  final UpdateVersionView? current;
  final UpdateVersionView? next;
  final UpdateReleaseNotesView? releaseNotes;
  final UpdateStatusView status;

  /// "Antes de atualizar". `null` = sem motivos de bloqueio.
  final UpdateChecklistView? checklist;

  /// Contagem regressiva, texto pronto. `null` = sem contagem.
  final String? countdown;
  final String restartNotice;
  final UpdateAction? primary;
  final UpdateAction? secondary;

  const UpdateModalView({
    required this.title,
    required this.subtitle,
    required this.required,
    this.current,
    this.next,
    this.releaseNotes,
    required this.status,
    this.checklist,
    this.countdown,
    required this.restartNotice,
    this.primary,
    this.secondary,
  });

  factory UpdateModalView.from(UpdateController c, UpdateTexts t) {
    final state = c.state;
    final candidate = c.candidate;
    final busy = c.installing || state is UpdateInstalling;
    final countdown = c.countdown;
    final primary = _primaryAction(c, t, state, busy);
    final showLater = c.canPostpone && !busy;

    return UpdateModalView(
      title: t.title,
      subtitle: c.canPostpone ? t.subtitle : _requiredSubtitle(c, t),
      required: !c.canPostpone,
      current: candidate == null
          ? null
          : UpdateVersionView(
              label: t.currentVersion,
              value: t.formatVersion(c.installedVersion, c.installedBuild)),
      next: candidate == null
          ? null
          : UpdateVersionView(
              label: t.newVersion,
              value: t.formatVersion(
                  '${candidate.version}', candidate.manifest.build)),
      releaseNotes: candidate == null
          ? null
          : UpdateReleaseNotesView.fromCandidate(candidate, t,
              installedVersion: c.installedVersion),
      status: UpdateStatusView.from(c, t),
      checklist: state is HasBlockers && state.blockers.isNotEmpty
          ? UpdateChecklistView.from(c, t, state.blockers)
          : null,
      countdown: countdown == null ? null : t.countdown(countdown),
      restartNotice:
          c.installRequiresUserConfirmation ? t.reopenNotice : t.restartNotice,
      primary: primary,
      secondary: showLater
          ? UpdateAction(
              label: state is UpdateUpToDate ? t.close : t.updateLater,
              onTap: c.postpone,
              primary: false,
            )
          : null,
    );
  }

  /// Sem "Lembrar mais tarde": `critical` (nunca pôde adiar) diz que é
  /// obrigatória; `urgent` que esgotou os adiamentos diz que o prazo acabou.
  static String _requiredSubtitle(UpdateController c, UpdateTexts t) {
    final neverPostponable = (c.policy?.maxPostpones ?? 0) == 0;
    if (neverPostponable) return t.requiredSubtitle;
    return t.postponeExpiredSubtitle ?? t.requiredSubtitle;
  }

  static UpdateAction? _primaryAction(
      UpdateController c, UpdateTexts t, UpdateState state, bool busy) {
    if (busy) return null;
    if (c.lastError != null) {
      return UpdateAction(label: t.retry, onTap: c.retry);
    }
    return switch (state) {
      UpdateAvailable(:final blockers) => UpdateAction(
          label: t.download,
          // Rede limitada ou disco cheio impedem até de baixar.
          onTap: blockers.any((b) =>
                  b.blocking &&
                  (b.code == BlockerCodes.meteredConnection ||
                      b.code == BlockerCodes.lowDiskSpace))
              ? null
              : c.download,
        ),
      // Android: falta a permissão de instalar; "Permitir" abre a tela do
      // sistema e a instalação continua ao voltar.
      UpdateReady(lastAttempt: LaunchResult.permissionRequired) =>
        UpdateAction(label: t.allowInstall, onTap: c.allowInstall),
      UpdateReady(:final isBlocked, :final needsAcknowledgement) =>
        UpdateAction(
          label: t.updateNow,
          onTap: isBlocked || (needsAcknowledgement && !c.acknowledged)
              ? null
              : c.install,
        ),
      UpdateFailed() => UpdateAction(label: t.retry, onTap: c.retry),
      _ => null,
    };
  }
}

/// Notas e avisos da versão nova e, quando o usuário pulou versões, das
/// anteriores (só exibição: o que se instala é sempre a versão nova).
@immutable
class UpdateReleaseNotesView {
  /// `texts.releaseNotes`.
  final String title;

  /// Notas da versão nova (o mesmo que `versions.first.notes`).
  final List<String> notes;

  /// Mostrado quando [notes] está vazia (`texts.noReleaseNotes`).
  final String emptyText;

  /// `texts.warnings`.
  final String warningsTitle;

  /// Avisos da versão nova. Tom e ícone já resolvidos pelo nível do aviso.
  final List<UpdateLineView> warnings;

  /// A versão nova primeiro, depois as puladas, da mais nova para a mais
  /// antiga. Sempre tem pelo menos a nova. Use para montar o histórico do
  /// seu jeito (lista, card expansível, outro modal...).
  final List<UpdateVersionNotesView> versions;

  /// `texts.previousVersionsTitle(n)`; `null` sem versões puladas.
  final String? previousTitle;

  /// `texts.changesSince(instalada)`; `null` sem versões puladas.
  final String? changesSince;

  /// Por que a urgência é maior que a da versão nova ("Inclui uma correção
  /// crítica da versão 1.1.0"); `null` quando vale a da versão nova.
  final UpdateLineView? urgencyNotice;

  const UpdateReleaseNotesView({
    required this.title,
    required this.notes,
    required this.emptyText,
    required this.warningsTitle,
    required this.warnings,
    this.versions = const [],
    this.previousTitle,
    this.changesSince,
    this.urgencyNotice,
  });

  /// As versões puladas (sem a nova).
  Iterable<UpdateVersionNotesView> get previous => versions.skip(1);

  /// Notas de [m]. Com [skipped] (de `UpdateCandidate.skipped`), monta
  /// também o histórico; [installedVersion] entra no [changesSince].
  factory UpdateReleaseNotesView.from(
    UpdateManifest m,
    UpdateTexts t, {
    List<ReleaseHistoryEntry> skipped = const [],
    ReleaseHistoryEntry? urgencyRaisedBy,
    String? installedVersion,
  }) {
    final latest = UpdateVersionNotesView(
      version: '${m.version}',
      title: t.versionNotesTitle('${m.version}'),
      notes: List.unmodifiable(m.notes),
      warnings: List.unmodifiable(m.warnings.map(_warningLine)),
      urgency: m.urgency,
      urgencyLabel: t.urgencyLabel(m.urgency),
      tone: _urgencyTone(m.urgency),
      isNew: true,
    );
    final raised = urgencyRaisedBy;
    return UpdateReleaseNotesView(
      title: t.releaseNotes,
      notes: latest.notes,
      emptyText: t.noReleaseNotes,
      warningsTitle: t.warnings,
      warnings: latest.warnings,
      versions: List.unmodifiable([
        latest,
        for (final e in skipped)
          UpdateVersionNotesView(
            version: '${e.version}',
            title: t.versionNotesTitle('${e.version}'),
            notes: List.unmodifiable(e.notes),
            warnings: List.unmodifiable(
                e.warnings.map((w) => _warningLine(w, readOnly: true))),
            urgency: e.urgency,
            urgencyLabel: t.urgencyLabel(e.urgency),
            tone: _urgencyTone(e.urgency),
            isNew: false,
          ),
      ]),
      previousTitle:
          skipped.isEmpty ? null : t.previousVersionsTitle(skipped.length),
      changesSince: skipped.isEmpty || installedVersion == null
          ? null
          : t.changesSince(installedVersion),
      urgencyNotice: raised == null
          ? null
          : UpdateLineView(
              text: t.urgencyRaisedBy(raised.urgency, '${raised.version}'),
              tone: _urgencyTone(raised.urgency),
              icon: UpdateIconKind.warning,
            ),
    );
  }

  /// Notas da versão do [candidate], com as versões puladas.
  factory UpdateReleaseNotesView.fromCandidate(
          UpdateCandidate candidate, UpdateTexts t,
          {String? installedVersion}) =>
      UpdateReleaseNotesView.from(
        candidate.manifest,
        t,
        skipped: candidate.skipped,
        urgencyRaisedBy: candidate.urgencyRaisedBy,
        installedVersion: installedVersion,
      );

  /// Nas versões puladas o aviso é só leitura: `check` vira `warning`
  /// (quem pede "Estou ciente" é só a versão nova).
  static UpdateLineView _warningLine(ReleaseWarning w,
          {bool readOnly = false}) =>
      UpdateLineView(
        text: w.text,
        tone:
            w.level == WarningLevel.info ? UpdateTone.info : UpdateTone.warning,
        icon: switch (w.level) {
          WarningLevel.info => UpdateIconKind.info,
          WarningLevel.actionRequired => UpdateIconKind.warning,
          WarningLevel.check =>
            readOnly ? UpdateIconKind.warning : UpdateIconKind.check,
        },
      );

  static UpdateTone _urgencyTone(UpdateUrgency u) => switch (u) {
        UpdateUrgency.critical => UpdateTone.danger,
        UpdateUrgency.urgent => UpdateTone.warning,
        UpdateUrgency.normal => UpdateTone.neutral,
      };
}

/// Uma versão nas notas: a nova (a que será instalada) ou uma pulada.
@immutable
class UpdateVersionNotesView {
  /// `X.Y.Z`.
  final String version;

  /// `texts.versionNotesTitle(version)`.
  final String title;
  final List<String> notes;

  /// Nas versões puladas é só leitura: `check` aparece como `warning`.
  final List<UpdateLineView> warnings;

  /// `null` no "Novidades" (o que fica salvo são só as notas).
  final UpdateUrgency? urgency;

  /// `texts.urgencyLabel(urgency)`; `null` em `normal`.
  final String? urgencyLabel;

  /// `critical` → danger, `urgent` → warning, `normal` → neutral.
  final UpdateTone tone;

  /// É a versão que será (ou foi) instalada: a primeira da lista.
  final bool isNew;

  const UpdateVersionNotesView({
    required this.version,
    required this.title,
    required this.notes,
    this.warnings = const [],
    this.urgency,
    this.urgencyLabel,
    this.tone = UpdateTone.neutral,
    required this.isNew,
  });
}

/// Status do modal. Selado: faça um `switch` exaustivo, sem caso genérico,
/// para que um status novo do kit vire erro de compilação no projeto.
@immutable
sealed class UpdateStatusView {
  /// Texto pronto para mostrar (vazio em [UpdateStatusNone]).
  final String text;
  const UpdateStatusView(this.text);

  /// Ordem: instalando > erro do controlador > estado do motor.
  factory UpdateStatusView.from(UpdateController c, UpdateTexts t) {
    final state = c.state;
    if (c.installing || state is UpdateInstalling) {
      return UpdateStatusInstalling(
          c.installRequiresUserConfirmation ? t.confirmInstall : t.installing);
    }
    if (c.lastError != null) {
      final step = c.failedStep;
      return UpdateStatusError(
        step == null ? t.error : t.stepFailed(step),
        rejected: false,
        failedStep: step,
      );
    }
    return switch (state) {
      UpdateIdle() || UpdateChecking() => UpdateStatusChecking(t.checking),
      UpdateUpToDate() => UpdateStatusUpToDate(t.upToDate),
      UpdateDownloading(:final progress) =>
        UpdateStatusDownloading.of(t, progress.fraction),
      UpdateReady(:final lastAttempt) => UpdateStatusReady(
          switch (lastAttempt) {
            LaunchResult.permissionRequired => t.installPermissionNeeded,
            LaunchResult.canceled => t.installCanceled,
            _ => t.downloaded,
          },
          attempt: lastAttempt),
      UpdateFailed(:final kind) => kind == UpdateErrorKind.rejected
          ? UpdateStatusError(t.invalid, rejected: true)
          : UpdateStatusError(t.error, rejected: false),
      // Disponível (o instalando já saiu acima): os botões dizem o resto.
      // Coringa porque o mixin HasBlockers impede o switch exaustivo.
      _ => const UpdateStatusNone(),
    };
  }
}

/// Procurando versão nova.
final class UpdateStatusChecking extends UpdateStatusView {
  const UpdateStatusChecking(super.text);
}

/// O instalador foi iniciado.
final class UpdateStatusInstalling extends UpdateStatusView {
  const UpdateStatusInstalling(super.text);
}

/// Já está na última versão.
final class UpdateStatusUpToDate extends UpdateStatusView {
  const UpdateStatusUpToDate(super.text);
}

/// Baixando. [text] já traz a porcentagem.
final class UpdateStatusDownloading extends UpdateStatusView {
  /// 0..1.
  final double fraction;

  /// `floor(fraction * 100)`.
  final int percent;

  const UpdateStatusDownloading(super.text,
      {required this.fraction, required this.percent});

  factory UpdateStatusDownloading.of(UpdateTexts t, double fraction) {
    final percent = (fraction * 100).floor();
    return UpdateStatusDownloading('${t.downloading} $percent%',
        fraction: fraction, percent: percent);
  }
}

/// Instalador baixado e conferido.
final class UpdateStatusReady extends UpdateStatusView {
  /// Android: por que a última tentativa não terminou
  /// ([LaunchResult.canceled] ou [LaunchResult.permissionRequired]); o
  /// [text] já explica. `null`: ainda não tentou.
  final LaunchResult? attempt;

  const UpdateStatusReady(super.text, {this.attempt});
}

/// Falhou.
final class UpdateStatusError extends UpdateStatusView {
  /// Assinatura ou manifesto inválido (nada foi baixado).
  final bool rejected;

  /// Etapa do projeto que falhou, se foi uma.
  final String? failedStep;

  const UpdateStatusError(super.text,
      {required this.rejected, this.failedStep});
}

/// Versão disponível, nada a dizer além dos botões.
final class UpdateStatusNone extends UpdateStatusView {
  const UpdateStatusNone() : super('');
}

/// "Antes de atualizar": critérios do projeto, motivos do motor e "Estou
/// ciente".
@immutable
class UpdateChecklistView {
  /// `texts.beforeUpdate`.
  final String title;
  final List<UpdateCriterionView> criteria;

  /// Motivos do motor (bateria, disco, rede...).
  final List<UpdateLineView> engine;

  /// `null` = não precisa confirmar.
  final UpdateAcknowledgeView? acknowledge;

  const UpdateChecklistView({
    required this.title,
    required this.criteria,
    required this.engine,
    this.acknowledge,
  });

  factory UpdateChecklistView.from(
      UpdateController c, UpdateTexts t, List<UpdateBlocker> blockers) {
    final needsAck = blockers.any((b) => !b.blocking);
    return UpdateChecklistView(
      title: t.beforeUpdate,
      criteria: List.unmodifiable([
        for (final s in c.criteriaStates) UpdateCriterionView.from(c, t, s)
      ]),
      // Os critérios já aparecem acima, cada um com a sua linha.
      engine: List.unmodifiable([
        for (final b in blockers)
          if (b.code != KitBlockerCodes.criterion)
            UpdateLineView(
              text: t.blockerMessage(b),
              tone: b.blocking ? UpdateTone.danger : UpdateTone.warning,
              icon: b.blocking ? UpdateIconKind.blocked : UpdateIconKind.info,
            ),
      ]),
      acknowledge: needsAck
          ? UpdateAcknowledgeView(
              text: t.acknowledge,
              value: c.acknowledged,
              onChanged: c.setAcknowledged,
            )
          : null,
    );
  }
}

/// Um critério do projeto no checklist.
@immutable
class UpdateCriterionView {
  final String id;
  final String label;
  final String? message;
  final CriterionStatus status;

  /// Texto ("label" ou "label: message"), tom e ícone já resolvidos.
  final UpdateLineView line;

  /// Botão de correção. `null` quando não há correção ou o critério não
  /// bloqueia.
  final UpdateAction? fix;

  const UpdateCriterionView({
    required this.id,
    required this.label,
    this.message,
    required this.status,
    required this.line,
    this.fix,
  });

  factory UpdateCriterionView.from(
      UpdateController c, UpdateTexts t, CriterionState s) {
    final CriterionState(:criterion, :result) = s;
    final message = result.message;
    final fix = criterion.fix;
    final fixing = c.isFixing(criterion.id);
    final (tone, icon) = switch (result.status) {
      CriterionStatus.pass => (UpdateTone.success, UpdateIconKind.pass),
      CriterionStatus.fail => (UpdateTone.danger, UpdateIconKind.fail),
      CriterionStatus.acknowledge => (
          UpdateTone.warning,
          UpdateIconKind.acknowledge
        ),
    };
    final label = criterion.label;
    return UpdateCriterionView(
      id: criterion.id,
      label: label,
      message: message,
      status: result.status,
      line: UpdateLineView(
        text: message == null || message.isEmpty || result.passed
            ? label
            : '$label: $message',
        tone: tone,
        icon: icon,
      ),
      fix: fix != null && result.blocks
          ? UpdateAction(
              label: fixing ? t.running : fix.label,
              loading: fixing,
              onTap: fixing ? null : () => c.runFix(criterion.id),
            )
          : null,
    );
  }
}

/// Caixa "Estou ciente".
@immutable
class UpdateAcknowledgeView {
  /// `texts.acknowledge`.
  final String text;
  final bool value;
  final ValueChanged<bool> onChanged;
  const UpdateAcknowledgeView(
      {required this.text, required this.value, required this.onChanged});
}

// ---------------------------------------------------------------------------
// Ponto de acesso (UpdateAccess; até a 0.5.x, "rodapé")
// ---------------------------------------------------------------------------

/// Tudo o que o ponto de acesso mostra, em qualquer desenho (rodapé, ícone,
/// item de menu, faixa).
@immutable
class UpdateAccessView {
  /// `texts.versionLabel(texts.formatVersion(version, build))`: o mesmo
  /// formato de versão do modal.
  final String versionText;

  /// Versão e build instalados, para quem monta o próprio texto.
  final String version;
  final int build;
  final UpdateAccessAction action;

  const UpdateAccessView({
    required this.versionText,
    this.version = '',
    this.build = 0,
    required this.action,
  });

  factory UpdateAccessView.from(UpdateController c, UpdateTexts t) {
    UpdateAccessView view(UpdateAccessAction action) => UpdateAccessView(
          versionText: t.versionLabel(
              t.formatVersion(c.installedVersion, c.installedBuild)),
          version: c.installedVersion,
          build: c.installedBuild,
          action: action,
        );
    if (!c.enabled) return view(const UpdateAccessHidden());
    if (c.hasUpdate) {
      final state = c.state;
      final percent = state is UpdateDownloading
          ? (state.progress.fraction * 100).floor()
          : null;
      return view(
        UpdateAccessAvailable(
          label: switch (state) {
            UpdateDownloading() => t.downloadingPercent(percent!),
            UpdateReady() => t.readyToInstall,
            _ => t.available,
          },
          pulsing: !c.modalOpen,
          percent: percent,
          onTap: c.openModal,
        ),
      );
    }
    final check = c.manualCheck;
    return view(
      UpdateAccessManualCheck(
        check: check,
        text: switch (check) {
          ManualCheck.idle => t.checkUpdate,
          ManualCheck.checking => t.checkingShort,
          ManualCheck.upToDate => t.upToDateShort,
          ManualCheck.failed => t.checkFailed,
        },
        tone: switch (check) {
          ManualCheck.idle || ManualCheck.checking => UpdateTone.neutral,
          ManualCheck.upToDate => UpdateTone.success,
          ManualCheck.failed => UpdateTone.danger,
        },
        onCheck: check == ManualCheck.idle ? c.checkForUpdates : null,
      ),
    );
  }
}

// Nomes de até a 0.5.x (o "rodapé"): continuam funcionando.
typedef UpdateFooterView = UpdateAccessView;
typedef UpdateFooterAction = UpdateAccessAction;
typedef UpdateFooterHidden = UpdateAccessHidden;
typedef UpdateFooterAvailable = UpdateAccessAvailable;
typedef UpdateFooterManualCheck = UpdateAccessManualCheck;

/// O que o ponto de acesso mostra. Selado: `switch` exaustivo.
@immutable
sealed class UpdateAccessAction {
  const UpdateAccessAction();
}

/// Atualização desligada (ex.: `flutter run` sem `--dart-define`): só a
/// versão.
final class UpdateAccessHidden extends UpdateAccessAction {
  const UpdateAccessHidden();
}

/// Há versão nova: botão de destaque que abre o modal.
final class UpdateAccessAvailable extends UpdateAccessAction {
  /// `available`, `downloadingPercent` ou `readyToInstall`.
  final String label;

  /// Pulsa enquanto o modal está fechado.
  final bool pulsing;

  /// Durante o download.
  final int? percent;
  final VoidCallback onTap;

  const UpdateAccessAvailable({
    required this.label,
    required this.pulsing,
    this.percent,
    required this.onTap,
  });
}

/// Sem versão nova: "Verificar atualização" e o resultado.
final class UpdateAccessManualCheck extends UpdateAccessAction {
  final ManualCheck check;

  /// `checkUpdate`, `checkingShort`, `upToDateShort` ou `checkFailed`.
  final String text;
  final UpdateTone tone;

  /// Só em [ManualCheck.idle].
  final VoidCallback? onCheck;

  const UpdateAccessManualCheck({
    required this.check,
    required this.text,
    required this.tone,
    this.onCheck,
  });
}

// ---------------------------------------------------------------------------
// Novidades
// ---------------------------------------------------------------------------

/// O "Novidades da versão X".
@immutable
class WhatsNewView {
  /// `texts.whatsNewTitle(version)`.
  final String title;
  final String subtitle;
  final String version;

  /// Notas da versão instalada (o mesmo que `versions.first.notes`).
  final List<String> notes;

  /// A versão instalada primeiro, depois as que foram puladas para chegar
  /// nela, da mais nova para a mais antiga.
  final List<UpdateVersionNotesView> versions;

  /// `texts.previousVersionsTitle(n)`; `null` sem versões puladas.
  final String? previousTitle;

  /// `texts.changesSince(anterior)`; `null` sem versões puladas.
  final String? changesSince;

  /// `texts.gotIt`.
  final UpdateAction close;

  const WhatsNewView({
    required this.title,
    required this.subtitle,
    required this.version,
    required this.notes,
    this.versions = const [],
    this.previousTitle,
    this.changesSince,
    required this.close,
  });

  /// As versões puladas (sem a instalada).
  Iterable<UpdateVersionNotesView> get previous => versions.skip(1);

  factory WhatsNewView.from(WhatsNew w, UpdateTexts t, VoidCallback onClose) {
    final previous = w.previousVersion;
    return WhatsNewView(
      title: t.whatsNewTitle(w.version),
      subtitle: t.whatsNewSubtitle,
      version: w.version,
      notes: List.unmodifiable(w.notes),
      versions: List.unmodifiable([
        UpdateVersionNotesView(
          version: w.version,
          title: t.versionNotesTitle(w.version),
          notes: List.unmodifiable(w.notes),
          isNew: true,
        ),
        for (final e in w.history)
          UpdateVersionNotesView(
            version: e.version,
            title: t.versionNotesTitle(e.version),
            notes: List.unmodifiable(e.notes),
            isNew: false,
          ),
      ]),
      previousTitle:
          w.history.isEmpty ? null : t.previousVersionsTitle(w.history.length),
      changesSince: w.history.isEmpty || previous == null
          ? null
          : t.changesSince(previous),
      close: UpdateAction(label: t.gotIt, onTap: onClose),
    );
  }
}
