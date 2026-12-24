import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/foundation.dart';

import 'android_installer.dart';
import 'blocker_codes.dart';
import 'criteria.dart';
import 'resume_notifier.dart';
import 'settings.dart';
import 'storage.dart';

/// Estado do "Verificar atualização" do rodapé.
enum ManualCheck { idle, checking, upToDate, failed }

/// Notas da versão recém-instalada (modal "Novidades").
class WhatsNew {
  final String version;
  final int build;
  final List<String> notes;

  /// Versão que estava instalada antes (`null` em dados de até a 0.4.0).
  final String? previousVersion;

  /// Versões puladas para chegar nesta, da mais nova para a mais antiga.
  final List<WhatsNewVersion> history;

  const WhatsNew({
    required this.version,
    required this.build,
    required this.notes,
    this.previousVersion,
    this.history = const [],
  });

  Map<String, Object> toJson() => {
        'version': version,
        'build': build,
        'notes': notes,
        if (previousVersion != null) 'previous': previousVersion!,
        if (history.isNotEmpty)
          'history': [for (final e in history) e.toJson()],
      };

  /// Aceita o formato antigo (sem `previous`/`history`).
  static WhatsNew? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final version = raw['version'];
    final build = raw['build'];
    final notes = raw['notes'];
    if (version is! String || build is! num || notes is! List) return null;
    final previous = raw['previous'];
    final history = raw['history'];
    return WhatsNew(
      version: version,
      build: build.toInt(),
      notes: notes.whereType<String>().toList(),
      previousVersion: previous is String ? previous : null,
      history: history is List
          ? history.map(WhatsNewVersion.fromJson).nonNulls.toList()
          : const [],
    );
  }
}

/// Uma versão pulada no "Novidades" (só as notas).
class WhatsNewVersion {
  final String version;
  final List<String> notes;
  const WhatsNewVersion({required this.version, required this.notes});

  Map<String, Object> toJson() => {'version': version, 'notes': notes};

  static WhatsNewVersion? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final version = raw['version'];
    final notes = raw['notes'];
    if (version is! String || notes is! List) return null;
    return WhatsNewVersion(
        version: version, notes: notes.whereType<String>().toList());
  }
}

/// Controla a atualização interna e o estado da interface (modal, rodapé e
/// "Novidades"). Um por app.
///
/// O que é do projeto entra como [criteria] (o que precisa estar certo para
/// instalar) e [steps] (o que fazer antes de instalar e antes de fechar):
///
/// ```dart
/// final appUpdate = UpdateController(criteria: criteriosDeAceite, steps: etapas);
/// await appUpdate.start(await UpdateSettings.load(...));
/// ```
class UpdateController extends ChangeNotifier {
  UpdateController({
    List<UpdateCriterion> criteria = const [],
    UpdateSteps? steps,
    this.device = const UpdateDeviceInfo(),
    UpdateStorage? storage,
  })  : _criteria = [...criteria],
        steps = steps ?? UpdateSteps(),
        _storage = storage,
        _android = const AndroidInstaller(),
        _exitProcess = (() => exit(0)) {
    _checkIds();
  }

  /// Para testes: [build] monta o [DesktopUpdater] (com fakes) recebendo a
  /// avaliação dos critérios e a saída do controlador. Sem gatilhos de ciclo
  /// de vida nem aviso em tempo real; [exitProcess] substitui o `exit(0)`.
  @visibleForTesting
  UpdateController.test(
    DesktopUpdater Function(AppBlockers appBlockers, void Function() exitApp)
        build, {
    required UpdateStorage storage,
    required String version,
    required int buildNumber,
    List<UpdateCriterion> criteria = const [],
    UpdateSteps? steps,
    this.device = const UpdateDeviceInfo(),
    required void Function() exitProcess,
    AndroidInstaller android = const AndroidInstaller(),
  })  : _criteria = [...criteria],
        steps = steps ?? UpdateSteps(),
        _storage = storage,
        _android = android,
        _exitProcess = exitProcess {
    _checkIds();
    _version = version;
    _build = buildNumber;
    _loadWhatsNew();
    _attach(build(_appBlockers, _exit));
  }

  final List<UpdateCriterion> _criteria;
  final UpdateSteps steps;
  final UpdateDeviceInfo device;
  UpdateStorage? _storage;
  final AndroidInstaller _android;
  final void Function() _exitProcess;

  /// "Lembrar mais tarde": quanto tempo o modal fica fechado.
  static const snoozeNormal = Duration(hours: 4);
  static const snoozeUrgent = Duration(minutes: 10);
  static const refreshEvery = Duration(seconds: 10);
  static const autoFixEvery = Duration(minutes: 2);
  static const manualResultFor = Duration(seconds: 4);
  static const manualMinInterval = Duration(minutes: 1);

  static const _kPostpone = 'postpone';
  static const _kWhatsNew = 'whats_new';

  DesktopUpdater? _updater;
  UpdateCheckScheduler? _scheduler;
  ReleaseHintListener? _hints;
  ResumeNotifier? _resume;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _refreshTimer;
  Timer? _countdownTimer;
  Timer? _manualResetTimer;
  bool _starting = false;
  String _version = '';
  int _build = 0;

  PostponeTracker? _postpone;
  DateTime? _snoozedUntil;
  final _lastAutoFix = <String, DateTime>{};

  bool _modalOpen = false;
  bool _acknowledged = false;
  final _fixing = <String>{};
  var _criteriaStates = <CriterionState>[];
  bool _installing = false;
  int? _countdown;
  String? _lastError;
  String? _failedStep;
  ManualCheck _manualCheck = ManualCheck.idle;
  ManualCheck? _lastManualResult;
  DateTime? _lastManualAt;
  WhatsNew? _whatsNew;
  bool _awaitingPermission = false;

  // --------------------------------------------------------------- critérios

  List<UpdateCriterion> get criteria => List.unmodifiable(_criteria);

  /// Acrescenta um critério em tempo de execução (ex.: um módulo que só
  /// existe depois do login). Mesmo [UpdateCriterion.id] substitui.
  void addCriterion(UpdateCriterion criterion) {
    _criteria
      ..removeWhere((c) => c.id == criterion.id)
      ..add(criterion);
    unawaited(_updater?.refreshBlockers());
  }

  void removeCriterion(String id) {
    _criteria.removeWhere((c) => c.id == id);
    _criteriaStates = [
      for (final st in _criteriaStates)
        if (st.criterion.id != id) st
    ];
    unawaited(_updater?.refreshBlockers());
  }

  /// Resultado de cada critério na última avaliação (checklist do modal).
  List<CriterionState> get criteriaStates => _criteriaStates;

  /// Ação do critério [id] rodando agora.
  bool isFixing(String id) => _fixing.contains(id);

  /// Roda a ação ([UpdateCriterion.fix]) do critério [id] e reavalia.
  Future<void> runFix(String id) async {
    final criterion = _criteria.where((c) => c.id == id).firstOrNull;
    final fix = criterion?.fix;
    if (fix == null || _fixing.contains(id)) return;
    _fixing.add(id);
    _lastAutoFix[id] = DateTime.now();
    notifyListeners();
    try {
      await fix.run();
    } catch (e) {
      log('desktop_updater_flutter: ação "${fix.label}" ($id) falhou: $e');
    } finally {
      _fixing.remove(id);
      await _updater?.refreshBlockers();
      _sync();
    }
  }

  void _checkIds() {
    final ids = <String>{};
    for (final c in _criteria) {
      if (!ids.add(c.id)) {
        throw ArgumentError('critério repetido: ${c.id}');
      }
    }
  }

  // ----------------------------------------------------------------- leitura

  bool get enabled => _updater != null;
  UpdateState get state => _updater?.state ?? const UpdateIdle();
  UpdateCandidate? get candidate => _updater?.candidate;
  UrgencyPolicy? get policy => _updater?.policy;
  String get installedVersion => _version;
  int get installedBuild => _build;

  bool get modalOpen => _modalOpen;
  bool get acknowledged => _acknowledged;
  bool get installing => _installing;
  int? get countdown => _countdown;
  String? get lastError => _lastError;

  /// Rótulo da etapa ([UpdateStep]) que fez a instalação falhar.
  String? get failedStep => _failedStep;
  ManualCheck get manualCheck => _manualCheck;
  WhatsNew? get whatsNew => _whatsNew;

  /// A instalação depende de o usuário confirmar numa tela do sistema
  /// (Android): o app não fecha sozinho, não há contagem regressiva e o
  /// usuário abre o app de novo depois de instalar.
  bool get installRequiresUserConfirmation =>
      _updater?.installRequiresUserConfirmation ?? false;

  /// Por que a última tentativa de instalar não terminou (Android):
  /// [LaunchResult.canceled] ou [LaunchResult.permissionRequired]. `null`
  /// fora disso.
  LaunchResult? get installAttempt {
    final s = state;
    return s is UpdateReady ? s.lastAttempt : null;
  }

  /// Há versão nova (rodapé).
  bool get hasUpdate => candidate != null && state is! UpdateUpToDate;

  /// Atualização crítica pendente: o app não deve iniciar trabalho novo.
  bool get blocksNewWork => hasUpdate && (policy?.blockNewWork ?? false);

  bool get canPostpone {
    final p = policy;
    final t = _postpone;
    if (p == null) return true;
    return t == null || t.canPostpone(p, DateTime.now());
  }

  // ------------------------------------------------------------------ início

  /// Liga tudo. Sem [UpdateSettings.enabled], só mostra "Novidades" (se
  /// houver) e fica desligado.
  Future<void> start(UpdateSettings settings) async {
    if (_updater != null || _starting) return;
    _starting = true;
    try {
      _version = settings.version;
      _build = settings.build;
      final storage = _storage ??= FileUpdateStorage(
          File('${settings.dataDir.path}${Platform.pathSeparator}state.json'));
      await storage.load();
      _loadWhatsNew();
      notifyListeners();

      final config = settings.toConfig();
      if (config == null) {
        log('desktop_updater_flutter: desligado (${settings.disabledReason})');
        return;
      }

      final android = Platform.isAndroid;
      final disk = device.checkDiskSpace;
      final scheduler = _attach(DesktopUpdater(
        config: config,
        device: DeviceProbe(
          batteryPercent: device.batteryPercent,
          charging: device.charging,
          metered: device.metered,
          freeDiskBytes: disk && !android ? windowsFreeDiskBytes : (_) => null,
          freeDiskBytesAsync: disk && android ? _android.freeDiskBytes : null,
        ),
        appBlockers: _appBlockers,
        launcher: android
            ? AndroidInstallerLauncher(_android)
            : const InstallerLauncher(),
        exitApp: _exit,
      ));

      final resume = _resume = ResumeNotifier()..start();
      _subs.add(resume.onResume.listen((reason) {
        unawaited(recheckInstallPermission());
        if (reason == ResumeReason.wakeFromSleep) _hints?.reconnect();
        scheduler.trigger(reason == ResumeReason.wakeFromSleep
            ? CheckTrigger.wakeFromSleep
            : CheckTrigger.foreground);
      }));

      final hintUrl = settings.hintUrl;
      if (hintUrl != null) {
        final hints = _hints = ReleaseHintListener(url: hintUrl)..start();
        _subs.add(hints.hints.listen((hint) {
          if (hint.version != _version) {
            scheduler.trigger(CheckTrigger.realtimeHint);
          }
        }));
      }

      log('desktop_updater_flutter: ligado (${config.manifestUrl})');
      unawaited(scheduler.trigger(CheckTrigger.startup));
    } catch (e) {
      log('desktop_updater_flutter: falhou ao iniciar: $e');
    } finally {
      _starting = false;
    }
  }

  UpdateCheckScheduler _attach(DesktopUpdater updater) {
    _updater = updater;
    _postpone = PostponeTracker.fromJson(_storage?.read(_kPostpone));
    _subs.add(updater.states.listen(_onState));
    return _scheduler = UpdateCheckScheduler(
      onCheck: (trigger) async {
        log('desktop_updater_flutter: checando ($trigger)');
        await updater.check();
      },
    )..start();
  }

  @override
  void dispose() {
    _manualResetTimer?.cancel();
    _refreshTimer?.cancel();
    _stopCountdown();
    _scheduler?.stop();
    _resume?.stop();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _hints?.dispose();
    _updater?.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------- ações

  /// Checa agora (ignora o intervalo mínimo).
  Future<void> checkNow() async => _scheduler?.trigger(CheckTrigger.manual);

  /// Evento do app que pode ser um bom momento para checar/reavaliar (ex.:
  /// [CheckTrigger.taskFinished] ao concluir um trabalho).
  void notify(CheckTrigger trigger) {
    final scheduler = _scheduler;
    if (scheduler == null) return;
    unawaited(scheduler.trigger(trigger));
    unawaited(_updater?.refreshBlockers());
  }

  /// "Verificar atualização" do rodapé. Achou versão nova: abre o modal na
  /// hora. Senão mostra o resultado por [manualResultFor].
  Future<void> checkForUpdates() async {
    final updater = _updater;
    if (updater == null || _manualCheck == ManualCheck.checking) return;
    if (candidate != null) return openModal();

    final last = _lastManualAt;
    final previous = _lastManualResult;
    if (previous != null &&
        last != null &&
        DateTime.now().difference(last) < manualMinInterval) {
      return _showManualResult(previous);
    }

    _manualResetTimer?.cancel();
    _manualCheck = ManualCheck.checking;
    notifyListeners();
    final UpdateState result;
    try {
      result = await updater.check();
    } finally {
      _manualCheck = ManualCheck.idle;
    }
    _lastManualAt = DateTime.now();
    if (candidate != null) {
      _lastManualResult = null;
      return openModal();
    }
    _lastManualResult =
        result is UpdateUpToDate ? ManualCheck.upToDate : ManualCheck.failed;
    _showManualResult(_lastManualResult!);
  }

  void _showManualResult(ManualCheck result) {
    _manualResetTimer?.cancel();
    _manualCheck = result;
    notifyListeners();
    _manualResetTimer = Timer(manualResultFor, () {
      _manualCheck = ManualCheck.idle;
      notifyListeners();
    });
  }

  void openModal() {
    if (!enabled) return;
    _modalOpen = true;
    _lastError = null;
    _failedStep = null;
    if (candidate == null) {
      unawaited(_scheduler?.trigger(CheckTrigger.manual));
    } else {
      unawaited(_updater?.refreshBlockers());
    }
    _sync();
  }

  /// "Lembrar mais tarde" / fechar. Conta como adiamento.
  void postpone() {
    if (!canPostpone) return;
    final c = candidate;
    final p = policy;
    if (c != null && p != null) {
      final now = DateTime.now();
      _postpone = PostponeTracker.pending('${c.version}', previous: _postpone)
          .prompted(now)
          .postponed();
      _savePostpone();
      _snoozedUntil = DateTime.now()
          .add(p.maxPostpones == null ? snoozeNormal : snoozeUrgent);
    }
    _modalOpen = false;
    _sync();
  }

  void setAcknowledged(bool value) {
    _acknowledged = value;
    _sync();
  }

  Future<void> download() async => _updater?.download();

  Future<void> refreshBlockers() async => _updater?.refreshBlockers();

  Future<void> retry() async {
    _lastError = null;
    _failedStep = null;
    final s = state;
    if (s is UpdateFailed &&
        s.candidate != null &&
        s.kind == UpdateErrorKind.download) {
      await _updater?.download();
    } else {
      await _scheduler?.trigger(CheckTrigger.manual);
    }
  }

  Future<void> install() async {
    final updater = _updater;
    if (updater == null || _installing) return;
    _installing = true;
    _lastError = null;
    _failedStep = null;
    _stopCountdown();
    _sync();
    try {
      await updater.install(
        acknowledged: _acknowledged,
        beforeLaunch: () async {
          for (final step in steps.beforeInstall) {
            try {
              await step.run();
            } catch (e) {
              throw UpdateStepException(step.label, e);
            }
          }
          await _saveWhatsNew();
        },
      );
    } on UpdateBlockedException {
      await _storage?.write(_kWhatsNew, null);
    } catch (e) {
      log('desktop_updater_flutter: falhou ao instalar: $e');
      _lastError = '$e';
      _failedStep = e is UpdateStepException ? e.step : null;
      await _storage?.write(_kWhatsNew, null);
    } finally {
      _installing = false;
      _sync();
    }
  }

  /// "Permitir" (Android): abre a tela do sistema "Instalar apps
  /// desconhecidos". Quando o usuário volta ao app com a permissão dada,
  /// [recheckInstallPermission] continua a instalação.
  Future<void> allowInstall() async {
    try {
      _awaitingPermission = await _android.openInstallSettings();
    } catch (e) {
      log('desktop_updater_flutter: não abriu a tela de permissão: $e');
    }
    if (!_awaitingPermission) {
      _lastError = 'não foi possível abrir a tela de permissão';
      _sync();
    }
  }

  /// Voltou da tela de permissão ([allowInstall]): com a permissão dada,
  /// instala. Chamado ao voltar ao primeiro plano; não faz nada se não
  /// estava esperando a permissão.
  Future<void> recheckInstallPermission() async {
    if (!_awaitingPermission) return;
    bool granted;
    try {
      granted = await _android.canInstall();
    } catch (e) {
      granted = false;
    }
    if (!granted) return;
    _awaitingPermission = false;
    await install();
  }

  /// "Entendi" no modal "Novidades".
  void dismissWhatsNew() {
    _whatsNew = null;
    unawaited(_storage?.write(_kWhatsNew, null));
    notifyListeners();
  }

  // ----------------------------------------------------------------- interno

  /// Avalia todos os critérios (em paralelo). Erro ou demora = recusado.
  Future<List<UpdateBlocker>> _appBlockers(UpdateCandidate candidate) async {
    final criteria = [..._criteria];
    final results = await Future.wait(criteria.map((c) async {
      try {
        return await c.check().timeout(c.timeout);
      } on TimeoutException {
        return Criterion.fail('não respondeu a tempo');
      } catch (e) {
        log('desktop_updater_flutter: critério ${c.id} falhou: $e');
        return Criterion.fail('não foi possível verificar');
      }
    }));
    _criteriaStates = [
      for (var i = 0; i < criteria.length; i++)
        CriterionState(criteria[i], results[i])
    ];
    return [
      for (final st in _criteriaStates)
        if (!st.result.passed)
          UpdateBlocker(
            KitBlockerCodes.criterion,
            blocking: st.result.blocks,
            data: {
              'id': st.criterion.id,
              'label': st.criterion.label,
              'message': st.result.message ?? '',
            },
          ),
    ];
  }

  void _onState(UpdateState s) {
    final c = candidate;
    final p = policy;
    if (c != null && p != null) {
      // Versão encontrada: o prazo de adiar só começa quando o modal
      // aparecer (_markPrompted), não agora: o download pode demorar.
      final tracker =
          PostponeTracker.pending('${c.version}', previous: _postpone);
      if (!identical(tracker, _postpone)) {
        _postpone = tracker;
        _acknowledged = false;
        _snoozedUntil = null;
        _savePostpone();
      }
      if (!_modalOpen && _shouldAutoOpen(s, p)) _modalOpen = true;
      _maybeAutoFix();
    } else if (s is UpdateUpToDate) {
      _modalOpen = false;
    }
    _sync();
  }

  /// - normal: só com `auto_open` na release, com todos os critérios do
  ///   projeto aceitos (não interrompe trabalho) e sem "lembrar mais tarde";
  /// - urgente: depois do download em segundo plano;
  /// - crítica (ou abaixo do mínimo): sempre.
  bool _shouldAutoOpen(UpdateState s, UrgencyPolicy p) {
    final relevant =
        s is UpdateAvailable || s is UpdateReady || s is UpdateDownloading;
    if (!relevant) return false;
    if (!canPostpone) return true;
    final snoozed = _snoozedUntil;
    if (snoozed != null && DateTime.now().isBefore(snoozed)) return false;
    if (p.downloadInBackground) return s is UpdateReady;
    if (!(candidate?.manifest.autoOpen ?? false)) return false;
    final blockers = s is HasBlockers ? s.blockers : const <UpdateBlocker>[];
    return !blockers
        .any((b) => b.code == KitBlockerCodes.criterion && b.blocking);
  }

  /// Ações com `auto: true` de critérios recusados, no máximo a cada
  /// [autoFixEvery].
  void _maybeAutoFix() {
    final now = DateTime.now();
    for (final st in _criteriaStates) {
      final fix = st.criterion.fix;
      if (fix == null || !fix.auto || !st.result.blocks) continue;
      final last = _lastAutoFix[st.criterion.id];
      if (last != null && now.difference(last) < autoFixEvery) continue;
      unawaited(runFix(st.criterion.id));
    }
  }

  void _sync() {
    final s = state;
    if (_modalOpen && candidate != null) {
      _markPrompted();
      _refreshTimer ??= Timer.periodic(
          refreshEvery, (_) => unawaited(_updater?.refreshBlockers()));
    } else {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    }

    final countdownFrom = policy?.autoInstallCountdown;
    final canAutoInstall = countdownFrom != null &&
        !_installing &&
        s is UpdateReady &&
        !s.isBlocked &&
        (!s.needsAcknowledgement || _acknowledged);
    if (canAutoInstall) {
      _startCountdown(countdownFrom);
    } else {
      _stopCountdown();
    }
    notifyListeners();
  }

  void _startCountdown(Duration from) {
    if (_countdownTimer != null) return;
    _countdown = from.inSeconds;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = (_countdown ?? 0) - 1;
      _countdown = left;
      if (left <= 0) {
        _stopCountdown();
        unawaited(install());
      } else {
        notifyListeners();
      }
    });
  }

  void _stopCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _countdown = null;
  }

  /// Modal aberto com versão nova: começa o prazo de adiar (uma vez por
  /// versão).
  void _markPrompted() {
    final t = _postpone;
    if (t == null || t.firstPromptAt != null) return;
    if (t.version != '${candidate?.version}') return;
    _postpone = t.prompted(DateTime.now());
    _savePostpone();
  }

  void _savePostpone() {
    final t = _postpone;
    if (t != null) unawaited(_storage?.write(_kPostpone, t.toJson()));
  }

  Future<void> _saveWhatsNew() async {
    final c = candidate;
    if (c == null) return;
    final m = c.manifest;
    await _storage?.write(
        _kWhatsNew,
        WhatsNew(
          version: '${m.version}',
          build: m.build,
          notes: m.notes,
          previousVersion: _version,
          history: [
            for (final e in c.skipped)
              WhatsNewVersion(version: '${e.version}', notes: e.notes),
          ],
        ).toJson());
  }

  /// Versão instalada é a gravada antes de instalar? Mostra. Não é (o
  /// instalador falhou e reabriu a antiga)? Descarta.
  void _loadWhatsNew() {
    final saved = WhatsNew.fromJson(_storage?.read(_kWhatsNew));
    if (saved == null) return;
    if (saved.version == _version &&
        saved.build == _build &&
        saved.notes.isNotEmpty) {
      _whatsNew = saved;
    } else {
      unawaited(_storage?.write(_kWhatsNew, null));
    }
  }

  /// O instalador já foi iniciado e espera o app fechar (até 30 s).
  void _exit() {
    Future<void>(() async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      for (final step in steps.beforeExit) {
        final left = deadline.difference(DateTime.now());
        if (left <= Duration.zero) {
          log('desktop_updater_flutter: sem tempo para "${step.label}"');
          break;
        }
        try {
          await step.run().timeout(left);
        } catch (e) {
          log('desktop_updater_flutter: etapa "${step.label}" falhou: $e');
        }
      }
    }).whenComplete(_exitProcess);
  }
}
