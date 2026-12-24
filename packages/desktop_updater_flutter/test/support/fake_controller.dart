import 'dart:convert';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/foundation.dart';

/// Controlador falso: só o que as visões e os widgets leem. Sem motor.
class FakeController implements UpdateController {
  @override
  UpdateState state = const UpdateIdle();
  @override
  UpdateCandidate? candidate;
  @override
  bool installing = false;
  @override
  String? lastError;
  @override
  String? failedStep;
  @override
  bool canPostpone = true;
  @override
  UrgencyPolicy? policy;
  @override
  String installedVersion = '1.0.0';
  @override
  int installedBuild = 8;
  @override
  List<CriterionState> criteriaStates = const [];
  @override
  bool acknowledged = false;
  @override
  int? countdown;
  @override
  bool enabled = true;
  @override
  bool hasUpdate = false;
  @override
  bool modalOpen = false;
  @override
  ManualCheck manualCheck = ManualCheck.idle;
  @override
  WhatsNew? whatsNew;
  @override
  bool installRequiresUserConfirmation = false;
  @override
  LaunchResult? get installAttempt {
    final s = state;
    return s is UpdateReady ? s.lastAttempt : null;
  }

  final fixing = <String>{};

  final calls = <String>[];

  @override
  bool isFixing(String id) => fixing.contains(id);
  @override
  Future<void> runFix(String id) async => calls.add('fix:$id');
  @override
  void setAcknowledged(bool value) => calls.add('ack:$value');
  @override
  Future<void> download() async => calls.add('download');
  @override
  Future<void> install() async => calls.add('install');
  @override
  Future<void> allowInstall() async => calls.add('allowInstall');
  @override
  Future<void> recheckInstallPermission() async => calls.add('recheck');
  @override
  Future<void> retry() async => calls.add('retry');
  @override
  void postpone() => calls.add('postpone');
  @override
  void openModal() => calls.add('openModal');
  @override
  Future<void> checkForUpdates() async => calls.add('check');
  @override
  void dismissWhatsNew() => calls.add('dismissWhatsNew');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  // Para o ListenableBuilder dos widgets.
  final _listeners = <VoidCallback>[];
  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);
  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  /// Avisa os widgets depois de mudar os campos no teste.
  void notifyWidgets() {
    for (final l in [..._listeners]) {
      l();
    }
  }
}

/// [history] vai no `history` do manifesto. A versão instalada do
/// [FakeController] é 1.0.0: use versões entre 1.0.0 e 1.1.0 (todas puladas).
UpdateCandidate fakeCandidate(
    {List<String> notes = const ['Nota 1'],
    List<Map<String, String>> warnings = const [],
    String urgency = 'normal',
    List<Map<String, Object>> history = const []}) {
  final manifest = UpdateManifest.parse(utf8.encode(jsonEncode({
    'schema': 1,
    'app_id': 'com.example.demo',
    'channel': 'stable',
    'version': '1.1.0',
    'build': 9,
    'urgency': urgency,
    'min_supported_version': null,
    'published_at': '2026-12-08T12:00:00.000Z',
    'installers': {
      'x64': {
        'url': 'https://github.com/dono/dist/releases/download/v1.1.0/A.exe',
        'size': 10,
        'sha256': '0' * 64,
      },
    },
    'notes': notes,
    'warnings': warnings,
    if (history.isNotEmpty) 'history': history,
  })));
  return UpdateCandidate(
    manifest: manifest,
    architecture: 'x64',
    installer: manifest.installers['x64']!,
    belowMinimum: false,
    skipped: manifest.history,
  );
}

UpdateCriterion fakeCriterion(String id, {CriterionAction? fix}) =>
    UpdateCriterion(
        id: id,
        label: 'Rótulo $id',
        check: () async => Criterion.pass(),
        fix: fix);
