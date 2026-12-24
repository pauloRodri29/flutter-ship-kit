import 'dart:async';
import 'dart:io';

import 'blocker.dart';
import 'config.dart';
import 'device_conditions.dart';
import 'downloader.dart';
import 'file_check.dart';
import 'manifest_fetcher.dart';
import 'update_state.dart';
import 'urgency_policy.dart';
import 'validator.dart';

/// Motivos do app (pendências, tarefa em andamento...). Chamado sempre que
/// os bloqueios são reavaliados.
typedef AppBlockers = Future<List<UpdateBlocker>> Function(
    UpdateCandidate candidate);

/// O que aconteceu ao entregar o instalador ao sistema.
///
/// Falhas não são um resultado: o launcher lança a exceção e o estado vira
/// `UpdateFailed(install)` seguido de `UpdateReady`.
enum LaunchResult {
  /// O instalador foi iniciado à parte (Windows). O app sai para ele
  /// substituir os arquivos.
  started,

  /// O sistema instalou a versão nova (Android). Em geral o app é encerrado
  /// pelo sistema antes de receber este resultado.
  installed,

  /// O usuário cancelou a confirmação do sistema. O app continua aberto e o
  /// instalador baixado continua valendo.
  canceled,

  /// Falta a permissão para instalar (Android: "Instalar apps
  /// desconhecidos"). O app pede a permissão e tenta de novo.
  permissionRequired,
}

/// Entrega o instalador ao sistema.
///
/// Padrão (Windows): inicia o `.exe` desacoplado do app e responde
/// [LaunchResult.started]. Outras plataformas sobrescrevem [run].
class InstallerLauncher {
  const InstallerLauncher();

  /// A instalação depende de o usuário confirmar numa tela do sistema
  /// (Android). Com `true`, a urgência crítica não tem contagem regressiva
  /// (`UrgencyPolicy.autoInstallCountdown` vira `null`).
  bool get requiresUserConfirmation => false;

  /// Inicia o instalador desacoplado do app (Windows).
  Future<void> launch(File installer, List<String> arguments) async {
    await Process.start(installer.path, arguments,
        mode: ProcessStartMode.detached);
  }

  /// Entrega o instalador e diz o que aconteceu. Padrão: [launch] e
  /// [LaunchResult.started], o que mantém compatíveis os launchers que só
  /// sobrescrevem [launch].
  Future<LaunchResult> run(File installer, List<String> arguments) async {
    await launch(installer, arguments);
    return LaunchResult.started;
  }
}

class UpdateBlockedException implements Exception {
  final List<UpdateBlocker> blockers;
  const UpdateBlockedException(this.blockers);
  @override
  String toString() => 'UpdateBlockedException($blockers)';
}

/// Orquestra checar → validar → bloqueios → baixar → instalar.
///
/// Não tem interface: o app escuta [states] e monta o modal. Também não
/// decide quando checar: use o `UpdateCheckScheduler` e chame [check].
class DesktopUpdater {
  final UpdaterConfig config;
  final UrgencyPolicies policies;
  final DeviceProbe device;
  final AppBlockers? appBlockers;
  final InstallerDownloader _downloader;
  final ManifestFetcher _fetcher;
  final InstallerLauncher _launcher;
  final void Function() _exitApp;
  final DateTime Function() _now;

  final _states = StreamController<UpdateState>.broadcast();
  UpdateState _state = const UpdateIdle();
  UpdateCandidate? _candidate;
  Future<UpdateState>? _checking;
  Future<void>? _downloading;
  CancelToken? _cancel;
  bool _installBusy = false;

  DesktopUpdater({
    required this.config,
    this.policies = const UrgencyPolicies(),
    this.device = const DeviceProbe(),
    this.appBlockers,
    InstallerDownloader? downloader,
    ManifestFetcher? fetcher,
    InstallerLauncher launcher = const InstallerLauncher(),
    void Function()? exitApp,
    DateTime Function()? now,
  })  : _downloader = downloader ??
            InstallerDownloader(
                allowHttpForTesting: config.allowHttpForTesting),
        _fetcher = fetcher ?? ManifestFetcher(),
        _launcher = launcher,
        _exitApp = exitApp ?? (() => exit(0)),
        _now = now ?? DateTime.now;

  Stream<UpdateState> get states => _states.stream;
  UpdateState get state => _state;
  UpdateCandidate? get candidate => _candidate;

  /// Política da versão encontrada (`null` sem versão nova). Sem contagem
  /// regressiva quando a instalação depende do usuário
  /// ([InstallerLauncher.requiresUserConfirmation]).
  UrgencyPolicy? get policy {
    final c = _candidate;
    if (c == null) return null;
    final p = policies.of(c.urgency, belowMinimum: c.belowMinimum);
    return _launcher.requiresUserConfirmation ? p.withoutCountdown() : p;
  }

  /// A instalação depende de o usuário confirmar numa tela do sistema
  /// (Android): o app não sai sozinho e pode continuar depois de cancelar.
  bool get installRequiresUserConfirmation =>
      _launcher.requiresUserConfirmation;

  /// Busca e valida o manifesto. Não interrompe download nem instalação.
  Future<UpdateState> check() => _checking ??= _check().whenComplete(() {
        _checking = null;
      });

  /// Download ou instalação em andamento: a checagem não mexe no estado.
  bool get _busy =>
      _installBusy || _state is UpdateDownloading || _state is UpdateInstalling;

  Future<UpdateState> _check() async {
    if (_busy) return _state;
    if (_candidate == null) _emit(const UpdateChecking());

    final UpdateCandidate? found;
    try {
      final fetched = await _fetcher.fetch(config);
      found = await validateManifest(
        manifestBytes: fetched.manifest,
        signature: fetched.signature,
        config: config,
      );
    } on UpdateRejectedException catch (e) {
      if (_busy) return _state;
      return _emit(UpdateFailed(UpdateErrorKind.rejected, e.toString(),
          candidate: _candidate));
    } on Object catch (e) {
      if (_busy) return _state;
      return _emit(
          UpdateFailed(UpdateErrorKind.network, '$e', candidate: _candidate));
    }
    // Começou a baixar ou a instalar enquanto buscava (ex.: a confirmação do
    // Android aberta): não sobrescreve.
    if (_busy) return _state;

    if (found == null) {
      _candidate = null;
      await _cleanupDownloads(keep: null);
      return _emit(UpdateUpToDate(_now()));
    }

    _candidate = found;
    final target = _targetFile(found);
    await _cleanupDownloads(keep: target);

    if (await fileMatches(
        target, found.installer.size, found.installer.sha256)) {
      return _emit(UpdateReady(found, target, await _blockers(found, target)));
    }
    final available =
        _emit(UpdateAvailable(found, await _blockers(found, null)))
            as UpdateAvailable;
    // Só rede limitada/espaço impedem baixar; pendências e bateria só
    // impedem instalar.
    if (policy!.downloadInBackground &&
        !available.blockers.any((b) => b.blocking && _isDownloadBlocker(b))) {
      unawaited(download());
    }
    return available;
  }

  /// Reavalia os motivos (ex.: depois de sincronizar ou ligar o carregador).
  Future<UpdateState> refreshBlockers() async {
    final c = _candidate;
    final before = _state;
    if (c == null || (before is! UpdateAvailable && before is! UpdateReady)) {
      return before;
    }
    final file = before is UpdateReady ? before.installer : null;
    final blockers = await _blockers(c, file);

    // O estado pode ter mudado enquanto lia os motivos (ex.: o download
    // terminou). Só grava se continua o mesmo tipo e a mesma versão.
    final now = _state;
    if (!identical(_candidate, c)) return now;
    if (now is UpdateAvailable && file == null) {
      return _emit(UpdateAvailable(c, blockers));
    }
    if (now is UpdateReady && file != null) {
      return _emit(UpdateReady(c, now.installer, blockers,
          lastAttempt: now.lastAttempt));
    }
    return now;
  }

  /// Baixa o instalador. Não faz nada se já estiver baixando.
  Future<void> download() => _downloading ??= _download().whenComplete(() {
        _downloading = null;
      });

  Future<void> _download() async {
    final c = _candidate;
    if (c == null) return;
    final pre = await _blockers(c, null);
    if (pre.any((b) => b.blocking && _isDownloadBlocker(b))) {
      _emit(UpdateAvailable(c, pre));
      return;
    }

    final cancel = _cancel = CancelToken();
    var lastPercent = -1;
    _emit(UpdateDownloading(c, DownloadProgress(0, c.installer.size)));
    try {
      final file = await _downloader.download(
        c.installer,
        _targetFile(c),
        cancel: cancel,
        onProgress: (p) {
          final percent = (p.fraction * 100).floor();
          if (percent == lastPercent) return;
          lastPercent = percent;
          _emit(UpdateDownloading(c, p));
        },
      );
      _emit(UpdateReady(c, file, await _blockers(c, file)));
    } on DownloadCancelledException {
      _emit(UpdateAvailable(c, await _blockers(c, null)));
    } on Object catch (e) {
      _emit(UpdateFailed(UpdateErrorKind.download, '$e', candidate: c));
    } finally {
      _cancel = null;
    }
  }

  /// Para o download. O parcial fica guardado para retomar.
  void cancelDownload() => _cancel?.cancel();

  /// Instala: reavalia os bloqueios, confere o hash de novo, roda
  /// [beforeLaunch] (fechar o Hive, backup) e entrega o instalador ao
  /// sistema. [acknowledged] = o operador confirmou os avisos "Estou ciente".
  ///
  /// Depois, conforme o [LaunchResult]:
  /// - `started` (Windows): encerra o app;
  /// - `installed`: fica em `UpdateInstalling` (o sistema encerra o app);
  /// - `canceled` / `permissionRequired`: volta para `UpdateReady` com
  ///   `lastAttempt`, e o app continua.
  ///
  /// Lança [UpdateBlockedException] se algo impede. Se [beforeLaunch]
  /// falhar, nada é executado e o estado volta a `UpdateReady`.
  Future<LaunchResult> install({
    bool acknowledged = false,
    Future<void> Function()? beforeLaunch,
  }) async {
    if (_installBusy) throw StateError('instalação já em andamento');
    _installBusy = true;
    try {
      return await _install(acknowledged, beforeLaunch);
    } finally {
      _installBusy = false;
    }
  }

  Future<LaunchResult> _install(
      bool acknowledged, Future<void> Function()? beforeLaunch) async {
    final ready = await refreshBlockers();
    if (ready is! UpdateReady) {
      throw StateError('nada pronto para instalar (${ready.runtimeType})');
    }
    if (ready.isBlocked || (ready.needsAcknowledgement && !acknowledged)) {
      throw UpdateBlockedException(ready.blockers);
    }

    final c = ready.candidate;
    final file = ready.installer;
    if (!await fileMatches(file, c.installer.size, c.installer.sha256)) {
      if (await file.exists()) await file.delete();
      _emit(UpdateAvailable(c, await _blockers(c, null)));
      throw StateError('instalador alterado depois do download; baixe de novo');
    }

    _emit(UpdateInstalling(c));
    final LaunchResult result;
    try {
      await beforeLaunch?.call();
      result = await _launcher.run(file, config.installerArguments);
    } on Object catch (e) {
      _emit(UpdateFailed(UpdateErrorKind.install, '$e', candidate: c));
      _emit(UpdateReady(c, file, await _blockers(c, file)));
      rethrow;
    }
    switch (result) {
      case LaunchResult.started:
        _exitApp();
      case LaunchResult.installed:
        break;
      case LaunchResult.canceled || LaunchResult.permissionRequired:
        _emit(UpdateReady(c, file, await _blockers(c, file),
            lastAttempt: result));
    }
    return result;
  }

  Future<void> dispose() async {
    cancelDownload();
    await _states.close();
  }

  // --- interno ---

  UpdateState _emit(UpdateState s) {
    _state = s;
    if (!_states.isClosed) _states.add(s);
    return s;
  }

  Future<List<UpdateBlocker>> _blockers(
      UpdateCandidate c, File? downloaded) async {
    final p = policies.of(c.urgency, belowMinimum: c.belowMinimum);
    final status = await device.read(config.downloadDir);
    final app =
        appBlockers == null ? const <UpdateBlocker>[] : await appBlockers!(c);
    return [
      if (downloaded == null) ...downloadBlockers(status, p, c.installer.size),
      ...installBlockers(status, p),
      ...app,
      if (c.manifest.requiresAcknowledgement)
        const UpdateBlocker(BlockerCodes.releaseWarningCheck, blocking: false),
    ];
  }

  static bool _isDownloadBlocker(UpdateBlocker b) =>
      b.code == BlockerCodes.meteredConnection ||
      b.code == BlockerCodes.lowDiskSpace;

  File _targetFile(UpdateCandidate c) {
    final ext = c.architecture == androidArchitecture ? 'apk' : 'exe';
    final last = c.installer.url.pathSegments.lastOrNull ?? '';
    final safe = RegExp('^[A-Za-z0-9._-]+\\.$ext\$').hasMatch(last)
        ? last
        : 'update-${c.version}.$ext';
    return File('${config.downloadDir.path}${Platform.pathSeparator}$safe');
  }

  /// Apaga instaladores de versões anteriores (e parciais que não são
  /// da versão atual).
  Future<void> _cleanupDownloads({required File? keep}) async {
    final dir = config.downloadDir;
    if (!await dir.exists()) return;
    final keepPaths =
        keep == null ? <String>{} : {keep.path, '${keep.path}.part'};
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && !keepPaths.contains(entity.path)) {
        try {
          await entity.delete();
        } on FileSystemException {
          // em uso: tenta na próxima checagem
        }
      }
    }
  }
}
