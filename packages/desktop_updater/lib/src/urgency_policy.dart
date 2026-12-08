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
  final DateTime firstPromptAt;
  final int count;

  const PostponeTracker._(this.version, this.firstPromptAt, this.count);

  /// Começa a contar para [version], ou continua [previous] se for a mesma.
  factory PostponeTracker.forVersion(String version, DateTime now,
      {PostponeTracker? previous}) {
    if (previous != null && previous.version == version) return previous;
    return PostponeTracker._(version, now, 0);
  }

  bool canPostpone(UrgencyPolicy policy, DateTime now) {
    final max = policy.maxPostpones;
    if (max != null && count >= max) return false;
    final window = policy.postponeWindow;
    if (window != null && now.difference(firstPromptAt) >= window) return false;
    return true;
  }

  PostponeTracker postponed() =>
      PostponeTracker._(version, firstPromptAt, count + 1);

  Map<String, Object> toJson() => {
        'version': version,
        'first_prompt_at': firstPromptAt.toUtc().toIso8601String(),
        'count': count,
      };

  static PostponeTracker? fromJson(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    final first = DateTime.tryParse('${json['first_prompt_at']}');
    final count = json['count'];
    if (version is! String || first == null || count is! int) return null;
    return PostponeTracker._(version, first, count);
  }
}
