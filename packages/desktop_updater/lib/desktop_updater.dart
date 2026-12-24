/// Atualização interna para apps Windows (`.exe`) e Android (`.apk`).
///
/// Peças:
/// - [UpdaterConfig]: o que muda por app (app_id, URLs, chaves públicas).
/// - [DesktopUpdater]: checar → validar → bloqueios → baixar → instalar.
/// - [UpdateCheckScheduler]: quando checar (eventos + reserva).
/// - [ReleaseHintListener]: aviso em tempo real pelo Firebase RTDB.
/// - [UpdateState]: estados para o modal de cada app.
library;

export 'src/blocker.dart';
export 'src/check_scheduler.dart';
export 'src/config.dart';
export 'src/device_conditions.dart';
export 'src/downloader.dart';
export 'src/file_check.dart';
export 'src/manifest.dart';
export 'src/manifest_fetcher.dart';
export 'src/release_hint_listener.dart';
export 'src/signature.dart';
export 'src/update_state.dart';
export 'src/updater.dart';
export 'src/urgency_policy.dart';
export 'src/validator.dart';
