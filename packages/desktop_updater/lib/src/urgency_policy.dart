import 'manifest.dart';

/// Comportamento por urgência (seção 5.2 do plano). Cada app pode trocar
/// os valores passando outro [UrgencyPolicies] ao `DesktopUpdater`.
class UrgencyPolicy {
  /// Baixa sozinho ao detectar (sem esperar o clique).
  final bool downloadInBackground;

  /// Pode baixar em conexão limitada (4G, hotspot).
  final bool allowMeteredDownload;

  /// Bateria mínima para instalar quando NÃO está carregando.
  final int minBatteryPercent;

  /// Quantas vezes pode adiar. `null` = sem limite.
  final int? maxPostpones;

  /// Por quanto tempo, desde o primeiro aviso, ainda pode adiar.
  /// `null` = sem limite.
  final Duration? postponeWindow;

  /// Contagem antes de instalar sozinho. `null` = só instala no clique.
  final Duration? autoInstallCountdown;

  /// O app deve impedir novas tarefas até atualizar.
  final bool blockNewWork;

  const UrgencyPolicy({
    required this.downloadInBackground,
    required this.allowMeteredDownload,
    required this.minBatteryPercent,
    this.maxPostpones,
    this.postponeWindow,
    this.autoInstallCountdown,
    this.blockNewWork = false,
  });

  /// A mesma política sem [autoInstallCountdown]: usada quando a instalação
  /// depende de o usuário confirmar (Android), onde contar não adianta.
  UrgencyPolicy withoutCountdown() => autoInstallCountdown == null
      ? this
      : UrgencyPolicy(
          downloadInBackground: downloadInBackground,
          allowMeteredDownload: allowMeteredDownload,
          minBatteryPercent: minBatteryPercent,
          maxPostpones: maxPostpones,
          postponeWindow: postponeWindow,
          blockNewWork: blockNewWork,
        );
}

class UrgencyPolicies {
  final UrgencyPolicy normal;
  final UrgencyPolicy urgent;
  final UrgencyPolicy critical;

  const UrgencyPolicies({
    this.normal = const UrgencyPolicy(
      downloadInBackground: false,
      allowMeteredDownload: false,
      minBatteryPercent: 30,
    ),
    this.urgent = const UrgencyPolicy(
      downloadInBackground: true,
      allowMeteredDownload: true,
      minBatteryPercent: 30,
      maxPostpones: 2,
      postponeWindow: Duration(minutes: 30),
    ),
    this.critical = const UrgencyPolicy(
      downloadInBackground: true,
      allowMeteredDownload: true,
      minBatteryPercent: 15,
      maxPostpones: 0,
      postponeWindow: Duration.zero,
      autoInstallCountdown: Duration(seconds: 60),
      blockNewWork: true,
    ),
  });

  /// [belowMinimum] (versão instalada abaixo de `min_supported_version`)
  /// é tratado como `critical`.
  UrgencyPolicy of(UpdateUrgency urgency, {bool belowMinimum = false}) {
    if (belowMinimum) return critical;
    return switch (urgency) {
      UpdateUrgency.normal => normal,
      UpdateUrgency.urgent => urgent,
      UpdateUrgency.critical => critical,
    };
  }
}

/// Controla o "Adiar" de uma versão. O app persiste com [toJson] para que
/// reiniciar o app não zere o limite.
class PostponeTracker {
  final String version;

  /// Primeira vez que o aviso desta versão apareceu na tela. O prazo
  /// ([UrgencyPolicy.postponeWindow]) conta daqui. `null`: ainda não
  /// apareceu (ex.: download em andamento ou barrado pela bateria), e o
  /// prazo não começou.
  final DateTime? firstPromptAt;
  final int count;

  const PostponeTracker._(this.version, this.firstPromptAt, this.count);

  /// Começa a contar para [version] com o aviso já na tela em [now], ou
  /// continua [previous] se for a mesma versão.
  factory PostponeTracker.forVersion(String version, DateTime now,
      {PostponeTracker? previous}) {
    if (previous != null && previous.version == version) return previous;
    return PostponeTracker._(version, now, 0);
  }

  /// Versão encontrada, mas o aviso ainda não apareceu: o prazo só começa
  /// em [prompted]. Continua [previous] se for a mesma versão.
  factory PostponeTracker.pending(String version, {PostponeTracker? previous}) {
    if (previous != null && previous.version == version) return previous;
    return PostponeTracker._(version, null, 0);
  }

  /// O aviso apareceu em [now]: começa o prazo, se ainda não tinha começado.
  PostponeTracker prompted(DateTime now) =>
      firstPromptAt != null ? this : PostponeTracker._(version, now, count);

  bool canPostpone(UrgencyPolicy policy, DateTime now) {
    final max = policy.maxPostpones;
    if (max != null && count >= max) return false;
    final window = policy.postponeWindow;
    final first = firstPromptAt;
    if (window != null && first != null && now.difference(first) >= window) {
      return false;
    }
    return true;
  }

  PostponeTracker postponed() =>
      PostponeTracker._(version, firstPromptAt, count + 1);

  Map<String, Object> toJson() => {
        'version': version,
        if (firstPromptAt case final first?)
          'first_prompt_at': first.toUtc().toIso8601String(),
        'count': count,
      };

  static PostponeTracker? fromJson(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    final raw = json['first_prompt_at'];
    final first = raw == null ? null : DateTime.tryParse('$raw');
    final count = json['count'];
    if (version is! String || count is! int) return null;
    if (raw != null && first == null) return null; // data ilegível
    return PostponeTracker._(version, first, count);
  }
}
