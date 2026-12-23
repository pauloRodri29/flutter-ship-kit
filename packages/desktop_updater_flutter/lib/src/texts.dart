import 'package:desktop_updater/desktop_updater.dart';

import 'blocker_codes.dart';

/// Todos os textos da interface de atualização.
///
/// Use [UpdateTexts.pt] ou [UpdateTexts.en] e troque o que quiser com
/// [copyWith]; ou monte a partir do sistema de tradução do app (veja o
/// README: "Textos e tradução").
class UpdateTexts {
  final String title;
  final String subtitle;

  /// Subtítulo de `critical` (ou abaixo da versão mínima): não dá para adiar.
  final String requiredSubtitle;

  /// Subtítulo de `urgent` quando os adiamentos acabaram (vezes ou prazo):
  /// atualizar agora, mas o app não fica bloqueado como no `critical`.
  /// `null` (ex.: textos montados antes da 0.3.3): usa [requiredSubtitle].
  final String? postponeExpiredSubtitle;
  final String currentVersion;
  final String newVersion;
  final String releaseNotes;
  final String noReleaseNotes;
  final String warnings;
  final String checking;
  final String upToDate;
  final String downloading;
  final String downloaded;
  final String installing;
  final String restartNotice;
  final String download;
  final String updateNow;
  final String updateLater;
  final String close;
  final String retry;
  final String error;
  final String invalid;
  final String beforeUpdate;
  final String acknowledge;
  final String running;
  final String available;
  final String readyToInstall;
  final String checkUpdate;
  final String checkingShort;
  final String upToDateShort;
  final String checkFailed;
  final String whatsNewSubtitle;
  final String gotIt;
  final String newWorkBlocked;

  final String Function(int seconds) countdown;
  final String Function(int percent) downloadingPercent;
  final String Function(String version) whatsNewTitle;

  /// Texto da versão no rodapé. Recebe a versão já no formato de
  /// [formatVersion] (padrão `1.0.0+8`, o mesmo do modal).
  final String Function(String version) versionLabel;

  /// Formato da versão, o mesmo no modal e no rodapé. `null` = versão+build
  /// (ex.: `1.0.0+8`). Sem o build: `versionFormat: (v, _) => v`.
  final String Function(String version, int build)? versionFormat;

  // Histórico de versões (opcionais: o padrão é o português).

  /// Cabeçalho de uma versão nas notas ("Versão 1.1.0").
  final String Function(String version) versionNotesTitle;

  /// Bloco das versões puladas ("Versões anteriores (2)").
  final String Function(int count) previousVersionsTitle;

  /// "Mudanças desde a versão 1.0.0" (a versão que estava instalada).
  final String Function(String version) changesSince;

  /// Por que a urgência subiu: uma versão pulada era mais urgente
  /// ("Inclui uma correção crítica da versão 1.1.0").
  final String Function(UpdateUrgency urgency, String version) urgencyRaisedBy;

  /// Selo da urgência de uma versão. `null` = sem selo (`normal`).
  final String? Function(UpdateUrgency urgency) urgencyLabel;

  /// Uma etapa antes de instalar ([UpdateStep]) falhou.
  final String Function(String step) stepFailed;

  // Android (opcionais: o padrão é o português). A instalação depende de o
  // usuário tocar em "Instalar" na tela do sistema.

  /// Status enquanto a confirmação do Android está aberta (no lugar de
  /// [installing]).
  final String confirmInstall;

  /// Falta a permissão "Instalar apps desconhecidos".
  final String installPermissionNeeded;

  /// Botão que abre a tela da permissão.
  final String allowInstall;

  /// O usuário cancelou a confirmação do Android.
  final String installCanceled;

  /// No lugar de [restartNotice]: o Android não reabre o app.
  final String reopenNotice;

  /// Botão do `UpdateAccess.banner()` que abre o modal (opcional).
  final String openUpdate;

  // Motivos de bloqueio do motor (os critérios trazem o próprio texto).
  final String Function(int current, int required) lowBattery;
  final String metered;
  final String Function(int requiredMb) lowDisk;
  final String releaseCheck;

  /// Texto para motivos próprios do app (códigos que não são do kit).
  /// Devolva `null` para cair no código cru.
  final String? Function(UpdateBlocker blocker)? custom;

  const UpdateTexts({
    required this.title,
    required this.subtitle,
    required this.requiredSubtitle,
    this.postponeExpiredSubtitle,
    required this.currentVersion,
    required this.newVersion,
    required this.releaseNotes,
    required this.noReleaseNotes,
    required this.warnings,
    required this.checking,
    required this.upToDate,
    required this.downloading,
    required this.downloaded,
    required this.installing,
    required this.restartNotice,
    required this.download,
    required this.updateNow,
    required this.updateLater,
    required this.close,
    required this.retry,
    required this.error,
    required this.invalid,
    required this.beforeUpdate,
    required this.acknowledge,
    required this.running,
    required this.available,
    required this.readyToInstall,
    required this.checkUpdate,
    required this.checkingShort,
    required this.upToDateShort,
    required this.checkFailed,
    required this.whatsNewSubtitle,
    required this.gotIt,
    required this.newWorkBlocked,
    required this.countdown,
    required this.downloadingPercent,
    required this.whatsNewTitle,
    required this.versionLabel,
    this.versionFormat,
    this.versionNotesTitle = _ptVersionNotesTitle,
    this.previousVersionsTitle = _ptPreviousVersionsTitle,
    this.changesSince = _ptChangesSince,
    this.urgencyRaisedBy = _ptUrgencyRaisedBy,
    this.urgencyLabel = _ptUrgencyLabel,
    required this.stepFailed,
    this.confirmInstall = 'Confirme a instalação na tela do Android',
    this.installPermissionNeeded = 'Para instalar, permita que o aplicativo '
        'instale atualizações: toque em Permitir e ative "Permitir desta fonte"',
    this.allowInstall = 'Permitir',
    this.installCanceled =
        'Instalação cancelada. Toque em Atualizar agora para tentar de novo',
    this.reopenNotice = 'Depois de instalar, abra o aplicativo de novo',
    this.openUpdate = 'Ver',
    required this.lowBattery,
    required this.metered,
    required this.lowDisk,
    required this.releaseCheck,
    this.custom,
  });

  /// Português (Brasil). [appName] entra no título e em "Novidades".
  factory UpdateTexts.pt({String appName = 'o aplicativo'}) => UpdateTexts(
        title: 'Nova atualização do $appName',
        subtitle: 'Leia com atenção antes de atualizar',
        requiredSubtitle:
            'Esta atualização é obrigatória para continuar utilizando o sistema',
        postponeExpiredSubtitle: 'O prazo para adiar terminou. Atualize agora.',
        currentVersion: 'Versão atual',
        newVersion: 'Nova versão',
        releaseNotes: 'Novidades desta versão',
        noReleaseNotes: 'Nenhuma nota de atualização disponível',
        warnings: 'Avisos desta versão',
        checking: 'Verificando atualizações...',
        upToDate: 'Seu sistema já está atualizado',
        downloading: 'Baixando atualização...',
        downloaded: 'Atualização baixada e pronta para instalar',
        installing: 'Instalando atualização...',
        restartNotice: 'O aplicativo será reiniciado ao final da atualização',
        download: 'Baixar atualização',
        updateNow: 'Atualizar agora',
        updateLater: 'Lembrar mais tarde',
        close: 'Fechar',
        retry: 'Tentar novamente',
        error: 'Não foi possível concluir a atualização. Tente novamente.',
        invalid:
            'A atualização recebida não passou na verificação de segurança e foi ignorada',
        beforeUpdate: 'Antes de atualizar',
        acknowledge: 'Estou ciente',
        running: 'Executando...',
        available: 'Atualização disponível',
        readyToInstall: 'Pronta para instalar',
        checkUpdate: 'Verificar atualização',
        checkingShort: 'Verificando...',
        upToDateShort: 'Você está na versão mais recente',
        checkFailed: 'Não foi possível verificar',
        whatsNewSubtitle: '$appName foi atualizado. Veja o que mudou:',
        gotIt: 'Entendi',
        newWorkBlocked:
            'Há uma atualização obrigatória: atualize antes de iniciar um novo trabalho',
        countdown: (s) => 'Instalando automaticamente em $s s',
        downloadingPercent: (p) => 'Baixando $p%',
        whatsNewTitle: (v) => 'Novidades da versão $v',
        versionLabel: (v) => 'Versão $v',
        stepFailed: (step) =>
            'Não foi possível concluir "$step" antes de atualizar. Tente novamente.',
        lowBattery: (cur, req) =>
            'Bateria em $cur%: conecte o carregador (mínimo $req%)',
        metered:
            'Conexão limitada: a atualização será baixada quando houver Wi-Fi',
        lowDisk: (mb) =>
            'Espaço em disco insuficiente: libere pelo menos $mb MB',
        releaseCheck: 'Leia os avisos desta versão e confirme',
      );

  /// English.
  factory UpdateTexts.en({String appName = 'the app'}) => UpdateTexts(
        title: 'New $appName update',
        subtitle: 'Read carefully before updating',
        requiredSubtitle: 'This update is required to keep using the system',
        postponeExpiredSubtitle:
            'The time to postpone is over. Please update now.',
        currentVersion: 'Current version',
        newVersion: 'New version',
        releaseNotes: "What's new in this version",
        noReleaseNotes: 'No release notes available',
        warnings: 'Notices for this version',
        checking: 'Checking for updates...',
        upToDate: 'Your system is already up to date',
        downloading: 'Downloading update...',
        downloaded: 'Update downloaded and ready to install',
        installing: 'Installing update...',
        restartNotice: 'The application will restart when the update finishes',
        download: 'Download update',
        updateNow: 'Update now',
        updateLater: 'Remind me later',
        close: 'Close',
        retry: 'Try again',
        error: 'Unable to complete the update. Please try again.',
        invalid:
            'The update received failed the security check and was ignored',
        beforeUpdate: 'Before updating',
        acknowledge: 'I understand',
        running: 'Running...',
        available: 'Update available',
        readyToInstall: 'Ready to install',
        checkUpdate: 'Check for updates',
        checkingShort: 'Checking...',
        upToDateShort: "You're on the latest version",
        checkFailed: "Couldn't check for updates",
        whatsNewSubtitle: "$appName has been updated. Here's what changed:",
        gotIt: 'Got it',
        newWorkBlocked:
            'A required update is pending: update before starting new work',
        countdown: (s) => 'Installing automatically in $s s',
        downloadingPercent: (p) => 'Downloading $p%',
        whatsNewTitle: (v) => "What's new in version $v",
        versionLabel: (v) => 'Version $v',
        versionNotesTitle: (v) => 'Version $v',
        previousVersionsTitle: (n) => 'Previous versions ($n)',
        changesSince: (v) => 'Changes since version $v',
        urgencyRaisedBy: (u, v) => switch (u) {
          UpdateUrgency.critical => 'Includes a critical fix from version $v',
          _ => 'Includes an urgent fix from version $v',
        },
        urgencyLabel: (u) => switch (u) {
          UpdateUrgency.critical => 'Critical',
          UpdateUrgency.urgent => 'Urgent',
          UpdateUrgency.normal => null,
        },
        stepFailed: (step) =>
            'Could not complete "$step" before updating. Please try again.',
        confirmInstall: 'Confirm the installation on the Android screen',
        installPermissionNeeded: 'To install, allow the app to install '
            'updates: tap Allow and turn on "Allow from this source"',
        allowInstall: 'Allow',
        installCanceled: 'Installation canceled. Tap Update now to try again',
        reopenNotice: 'After installing, open the app again',
        openUpdate: 'View',
        lowBattery: (cur, req) =>
            'Battery at $cur%: plug in the charger (minimum $req%)',
        metered:
            'Metered connection: the update will download when Wi-Fi is available',
        lowDisk: (mb) => 'Not enough disk space: free at least $mb MB',
        releaseCheck: "Read this version's notices and confirm",
      );

  UpdateTexts copyWith({
    String? title,
    String? subtitle,
    String? postponeExpiredSubtitle,
    String? whatsNewSubtitle,
    String Function(String version)? versionLabel,
    String Function(String version, int build)? versionFormat,
    String Function(String version)? versionNotesTitle,
    String Function(int count)? previousVersionsTitle,
    String Function(String version)? changesSince,
    String Function(UpdateUrgency urgency, String version)? urgencyRaisedBy,
    String? Function(UpdateUrgency urgency)? urgencyLabel,
    String? Function(UpdateBlocker blocker)? custom,
    String? confirmInstall,
    String? installPermissionNeeded,
    String? allowInstall,
    String? installCanceled,
    String? reopenNotice,
    String? openUpdate,
  }) =>
      UpdateTexts(
        title: title ?? this.title,
        subtitle: subtitle ?? this.subtitle,
        requiredSubtitle: requiredSubtitle,
        postponeExpiredSubtitle:
            postponeExpiredSubtitle ?? this.postponeExpiredSubtitle,
        currentVersion: currentVersion,
        newVersion: newVersion,
        releaseNotes: releaseNotes,
        noReleaseNotes: noReleaseNotes,
        warnings: warnings,
        checking: checking,
        upToDate: upToDate,
        downloading: downloading,
        downloaded: downloaded,
        installing: installing,
        restartNotice: restartNotice,
        download: download,
        updateNow: updateNow,
        updateLater: updateLater,
        close: close,
        retry: retry,
        error: error,
        invalid: invalid,
        beforeUpdate: beforeUpdate,
        acknowledge: acknowledge,
        running: running,
        available: available,
        readyToInstall: readyToInstall,
        checkUpdate: checkUpdate,
        checkingShort: checkingShort,
        upToDateShort: upToDateShort,
        checkFailed: checkFailed,
        whatsNewSubtitle: whatsNewSubtitle ?? this.whatsNewSubtitle,
        gotIt: gotIt,
        newWorkBlocked: newWorkBlocked,
        countdown: countdown,
        downloadingPercent: downloadingPercent,
        whatsNewTitle: whatsNewTitle,
        versionLabel: versionLabel ?? this.versionLabel,
        versionFormat: versionFormat ?? this.versionFormat,
        versionNotesTitle: versionNotesTitle ?? this.versionNotesTitle,
        previousVersionsTitle:
            previousVersionsTitle ?? this.previousVersionsTitle,
        changesSince: changesSince ?? this.changesSince,
        urgencyRaisedBy: urgencyRaisedBy ?? this.urgencyRaisedBy,
        urgencyLabel: urgencyLabel ?? this.urgencyLabel,
        stepFailed: stepFailed,
        confirmInstall: confirmInstall ?? this.confirmInstall,
        installPermissionNeeded:
            installPermissionNeeded ?? this.installPermissionNeeded,
        allowInstall: allowInstall ?? this.allowInstall,
        installCanceled: installCanceled ?? this.installCanceled,
        reopenNotice: reopenNotice ?? this.reopenNotice,
        openUpdate: openUpdate ?? this.openUpdate,
        lowBattery: lowBattery,
        metered: metered,
        lowDisk: lowDisk,
        releaseCheck: releaseCheck,
        custom: custom ?? this.custom,
      );

  static String _ptVersionNotesTitle(String v) => 'Versão $v';
  static String _ptPreviousVersionsTitle(int n) => 'Versões anteriores ($n)';
  static String _ptChangesSince(String v) => 'Mudanças desde a versão $v';
  static String _ptUrgencyRaisedBy(UpdateUrgency u, String v) => switch (u) {
        UpdateUrgency.critical => 'Inclui uma correção crítica da versão $v',
        _ => 'Inclui uma correção urgente da versão $v',
      };
  static String? _ptUrgencyLabel(UpdateUrgency u) => switch (u) {
        UpdateUrgency.critical => 'Crítica',
        UpdateUrgency.urgent => 'Urgente',
        UpdateUrgency.normal => null,
      };

  /// A versão no formato de [versionFormat] (padrão `1.0.0+8`).
  String formatVersion(String version, int build) =>
      versionFormat?.call(version, build) ?? '$version+$build';

  /// Texto de um motivo (do kit ou do app).
  String blockerMessage(UpdateBlocker b) {
    final own = custom?.call(b);
    if (own != null) return own;
    int number(String key) => (b.data[key] as num?)?.toInt() ?? 0;
    return switch (b.code) {
      KitBlockerCodes.criterion => _criterionText(b),
      BlockerCodes.lowBattery =>
        lowBattery(number('current'), number('required')),
      BlockerCodes.meteredConnection => metered,
      BlockerCodes.lowDiskSpace =>
        lowDisk((number('required') / (1024 * 1024)).ceil()),
      BlockerCodes.releaseWarningCheck => releaseCheck,
      _ => b.code,
    };
  }

  static String _criterionText(UpdateBlocker b) {
    final label = '${b.data['label'] ?? b.data['id'] ?? ''}';
    final message = '${b.data['message'] ?? ''}';
    return message.isEmpty ? label : '$label: $message';
  }
}
