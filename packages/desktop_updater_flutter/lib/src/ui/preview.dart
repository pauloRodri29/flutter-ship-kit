// Pré-visualização da interface da atualização: o modal, o "Novidades" e o
// ponto de acesso (rodapé, ícone, item de menu, faixa) em cada estado, com
// dados de exemplo e a aparência do projeto. Só para desenvolvimento: abre
// com hot reload, sem servidor, sem chave e sem versão publicada.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/material.dart';

import '../blocker_codes.dart';
import '../controller.dart';
import '../criteria.dart';
import '../settings.dart';
import 'update_access.dart';

/// Monta o `UpdateOverlay` do projeto (textos, estilo, peças e builders)
/// para um controlador. O `app_update.dart` gerado tem um
/// (`appUpdateOverlay`), usado pelo app e pela pré-visualização.
typedef UpdateOverlayFor = Widget Function(
    BuildContext context, UpdateController controller, Widget? child);

/// Plataforma simulada: no Android a instalação depende do toque do usuário
/// (sem contagem, "Permitir", "Instalação cancelada").
enum UpdatePreviewPlatform { windows, android }

/// Cada estado que a pré-visualização mostra.
enum UpdatePreviewScenario {
  noUpdate('Sem versão nova', modal: false),
  checking('Verificando (manual)', modal: false),
  upToDate('Já atualizado (manual)', modal: false),
  checkFailed('Falha ao verificar (manual)', modal: false),
  available('Disponível (normal)'),
  skippedVersions('Disponível, com versões puladas'),
  warnings('Com avisos e "Estou ciente"'),
  blocked('Bloqueada por critério'),
  critical('Obrigatória (crítica)'),
  downloading('Baixando'),
  ready('Pronta para instalar'),
  installing('Instalando'),
  stepFailed('Etapa antes de instalar falhou'),
  failed('Erro no download'),
  rejected('Recusada pela verificação de segurança'),
  permission('Android: falta a permissão', androidOnly: true),
  canceled('Android: instalação cancelada', androidOnly: true),
  whatsNew('"Novidades" depois de instalar', modal: false);

  const UpdatePreviewScenario(this.label,
      {this.modal = true, this.androidOnly = false});

  /// Nome na lista da pré-visualização.
  final String label;

  /// Abre com o modal aberto.
  final bool modal;

  /// Só existe no Android.
  final bool androidOnly;
}

/// Controlador com dados de exemplo para a pré-visualização: não verifica,
/// não baixa e não instala nada. As ações mudam o cenário (ex.: "Baixar"
/// vai para o download), para conferir as transições.
class UpdatePreviewController extends UpdateController {
  /// [criteria] e [steps]: os do projeto (`appUpdate.criteria`,
  /// `appUpdate.steps`), para o checklist e o erro de etapa usarem os nomes
  /// de verdade. Sem eles, entram exemplos.
  UpdatePreviewController({
    List<UpdateCriterion> criteria = const [],
    UpdateSteps? steps,
    String version = '1.0.0',
    int build = 1,
    UpdatePreviewScenario scenario = UpdatePreviewScenario.available,
    UpdatePreviewPlatform platform = UpdatePreviewPlatform.windows,
  })  : _projectCriteria = criteria,
        _projectSteps = steps,
        // Vazia antes do startAppUpdate(): usa um exemplo.
        _version = version.isEmpty ? '1.0.0' : version,
        _build = version.isEmpty ? 1 : build,
        _platform = platform {
    show(scenario);
  }

  final List<UpdateCriterion> _projectCriteria;
  final UpdateSteps? _projectSteps;
  final String _version;
  final int _build;

  UpdatePreviewScenario _scenario = UpdatePreviewScenario.available;
  UpdatePreviewPlatform _platform;
  UpdateState _state = const UpdateIdle();
  UpdateCandidate? _candidate;
  UrgencyPolicy? _policy;
  bool _modalOpen = false;
  bool _acknowledged = false;
  int? _countdown;
  String? _lastError;
  String? _failedStep;
  ManualCheck _manualCheck = ManualCheck.idle;
  WhatsNew? _whatsNew;
  List<CriterionState> _criteriaStates = const [];
  Timer? _timer;

  UpdatePreviewScenario get scenario => _scenario;
  UpdatePreviewPlatform get platform => _platform;

  /// Troca a plataforma e remonta o cenário (no Windows, os cenários só do
  /// Android voltam para "Pronta para instalar").
  set platform(UpdatePreviewPlatform value) {
    _platform = value;
    show(_scenario.androidOnly && value == UpdatePreviewPlatform.windows
        ? UpdatePreviewScenario.ready
        : _scenario);
  }

  /// Abre ou fecha o modal sem mudar o cenário.
  set modalOpen(bool value) {
    _modalOpen = value;
    notifyListeners();
  }

  bool get _android => _platform == UpdatePreviewPlatform.android;

  /// Monta o [scenario].
  void show(UpdatePreviewScenario scenario) {
    _timer?.cancel();
    _scenario = scenario;
    _modalOpen = scenario.modal;
    _acknowledged = false;
    _countdown = null;
    _lastError = null;
    _failedStep = null;
    _manualCheck = ManualCheck.idle;
    _whatsNew = null;
    _criteriaStates = const [];
    _candidate = null;
    _policy = null;

    final normal = _candidateFor(UpdateUrgency.normal);
    switch (scenario) {
      case UpdatePreviewScenario.noUpdate:
        _state = const UpdateIdle();
      case UpdatePreviewScenario.checking:
        _state = const UpdateChecking();
        _manualCheck = ManualCheck.checking;
      case UpdatePreviewScenario.upToDate:
        _state = UpdateUpToDate(DateTime.now());
        _manualCheck = ManualCheck.upToDate;
      case UpdatePreviewScenario.checkFailed:
        _state = const UpdateFailed(UpdateErrorKind.network, 'exemplo');
        _manualCheck = ManualCheck.failed;
      case UpdatePreviewScenario.available:
        _offer(normal, UpdateAvailable(normal, const []));
      case UpdatePreviewScenario.skippedVersions:
        final c = _candidateFor(UpdateUrgency.normal, history: true);
        _offer(c, UpdateAvailable(c, const []));
      case UpdatePreviewScenario.warnings:
        final c = _candidateFor(UpdateUrgency.urgent, warnings: true);
        _offer(
            c,
            UpdateAvailable(c, const [
              UpdateBlocker(BlockerCodes.releaseWarningCheck, blocking: false)
            ]));
      case UpdatePreviewScenario.blocked:
        _criteriaStates = _sampleCriteria();
        _offer(
            normal,
            UpdateAvailable(normal, [
              ..._criterionBlockers(),
              const UpdateBlocker(BlockerCodes.lowBattery,
                  data: {'current': 12, 'required': 30}),
            ]));
      case UpdatePreviewScenario.critical:
        final c = _candidateFor(UpdateUrgency.critical);
        _offer(c, UpdateReady(c, _installerFile, const []));
        // No Android a instalação depende do toque: sem contagem.
        _countdown = _android ? null : 27;
      case UpdatePreviewScenario.downloading:
        _offer(
            normal, UpdateDownloading(normal, const DownloadProgress(42, 100)));
      case UpdatePreviewScenario.ready:
        _offer(normal, UpdateReady(normal, _installerFile, const []));
      case UpdatePreviewScenario.installing:
        _offer(normal, UpdateInstalling(normal));
      case UpdatePreviewScenario.stepFailed:
        _offer(normal, UpdateReady(normal, _installerFile, const []));
        final steps = _projectSteps?.beforeInstall ?? const [];
        _failedStep =
            steps.isEmpty ? 'Backup dos dados (exemplo)' : steps.first.label;
        _lastError = 'exemplo';
      case UpdatePreviewScenario.failed:
        _offer(
            normal,
            UpdateFailed(UpdateErrorKind.download, 'exemplo',
                candidate: normal));
      case UpdatePreviewScenario.rejected:
        _offer(normal, const UpdateFailed(UpdateErrorKind.rejected, 'exemplo'));
      case UpdatePreviewScenario.permission:
        _offer(
            normal,
            UpdateReady(normal, _installerFile, const [],
                lastAttempt: LaunchResult.permissionRequired));
      case UpdatePreviewScenario.canceled:
        _offer(
            normal,
            UpdateReady(normal, _installerFile, const [],
                lastAttempt: LaunchResult.canceled));
      case UpdatePreviewScenario.whatsNew:
        _state = const UpdateIdle();
        _whatsNew = WhatsNew(
          version: _version,
          build: _build,
          notes: const [
            'Nova tela de relatórios',
            'Correção na sincronização de pedidos',
          ],
          previousVersion: '0.9.0',
          history: const [
            WhatsNewVersion(
                version: '0.9.5', notes: ['Melhoria na velocidade da busca']),
          ],
        );
    }
    notifyListeners();
  }

  void _offer(UpdateCandidate candidate, UpdateState state) {
    _candidate = candidate;
    _policy = _policyFor(candidate.manifest.urgency);
    _state = state;
  }

  File get _installerFile =>
      File(_android ? 'exemplo.apk' : 'exemplo-setup.exe');

  UrgencyPolicy _policyFor(UpdateUrgency urgency) {
    final policy = UrgencyPolicy(
      downloadInBackground: urgency != UpdateUrgency.normal,
      allowMeteredDownload: urgency == UpdateUrgency.critical,
      minBatteryPercent: 30,
      maxPostpones: urgency == UpdateUrgency.critical ? 0 : null,
      autoInstallCountdown: urgency == UpdateUrgency.critical
          ? const Duration(seconds: 30)
          : null,
      blockNewWork: urgency == UpdateUrgency.critical,
    );
    return _android ? policy.withoutCountdown() : policy;
  }

  /// Versão nova de exemplo: a instalada com o minor acima.
  UpdateCandidate _candidateFor(UpdateUrgency urgency,
      {bool history = false, bool warnings = false}) {
    final next = _nextVersion();
    final arch = _android ? androidArchitecture : 'x64';
    final file = _android ? 'App-$next.apk' : 'App-$next-setup.exe';
    final manifest = UpdateManifest.parse(utf8.encode(jsonEncode({
      'schema': 1,
      'app_id': 'preview',
      'channel': 'stable',
      'version': next,
      'build': _build + 3,
      'urgency': urgency.name,
      'min_supported_version': null,
      'published_at': DateTime.now().toUtc().toIso8601String(),
      'installers': {
        arch: {
          'url': 'https://github.com/dono/dist/releases/download/v$next/$file',
          'size': 1,
          'sha256': '0' * 64,
        },
      },
      'notes': [
        'Nova tela de relatórios',
        'Correção na sincronização de pedidos',
        'Melhorias de desempenho',
      ],
      'warnings': warnings
          ? [
              {
                'level': 'info',
                'text': 'O primeiro acesso depois de atualizar pode demorar '
                    'um pouco mais'
              },
              {
                'level': 'check',
                'text': 'Confira se não há pedidos sem enviar antes de '
                    'atualizar'
              },
            ]
          : [],
      if (history)
        'history': [
          {
            'version': _between(2),
            'build': _build + 2,
            'urgency': 'urgent',
            'published_at': '2026-01-10T12:00:00Z',
            'notes': ['Correção urgente no cálculo de estoque'],
          },
          {
            'version': _between(1),
            'build': _build + 1,
            'urgency': 'normal',
            'published_at': '2026-01-05T12:00:00Z',
            'notes': ['Novo filtro na lista de pedidos'],
          },
        ],
    })));
    return UpdateCandidate(
      manifest: manifest,
      architecture: arch,
      installer: manifest.installers[arch]!,
      belowMinimum: false,
      skipped: manifest.history,
    );
  }

  List<int> get _parts {
    final p = _version.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    return [...p, 0, 0, 0].take(3).toList();
  }

  String _nextVersion() => '${_parts[0]}.${_parts[1] + 1}.0';

  /// Versões entre a instalada e a nova (puladas): x.y.1, x.y.2.
  String _between(int patch) =>
      '${_parts[0]}.${_parts[1]}.${_parts[2] + patch}';

  /// Os critérios do projeto com resultados de exemplo: o primeiro recusado,
  /// o segundo pedindo "Estou ciente", o resto aceito.
  List<CriterionState> _sampleCriteria() {
    final criteria = _projectCriteria.isNotEmpty
        ? _projectCriteria
        : [
            UpdateCriterion(
              id: 'exemplo_sincronizado',
              label: 'Dados sincronizados (exemplo)',
              check: () async => Criterion.pass(),
              fix: CriterionAction('Sincronizar agora', () async {}),
            ),
            UpdateCriterion(
              id: 'exemplo_aviso',
              label: 'Itens guardados no aparelho (exemplo)',
              check: () async => Criterion.pass(),
            ),
          ];
    return [
      for (final (i, c) in criteria.indexed)
        CriterionState(
          c,
          switch (i) {
            0 => Criterion.fail('Exemplo: 3 itens ainda não foram enviados'),
            1 => Criterion.acknowledge(
                'Exemplo: 2 itens continuam guardados depois de atualizar'),
            _ => Criterion.pass(),
          },
        ),
    ];
  }

  List<UpdateBlocker> _criterionBlockers() => [
        for (final s in _criteriaStates)
          if (!s.result.passed)
            UpdateBlocker(
              KitBlockerCodes.criterion,
              blocking: s.result.blocks,
              data: {
                'id': s.criterion.id,
                'label': s.criterion.label,
                'message': s.result.message,
              },
            ),
      ];

  // ---------------------------------------------------------------- leitura

  @override
  bool get enabled => true;
  @override
  UpdateState get state => _state;
  @override
  UpdateCandidate? get candidate => _candidate;
  @override
  UrgencyPolicy? get policy => _policy;
  @override
  String get installedVersion => _version;
  @override
  int get installedBuild => _build;
  @override
  bool get modalOpen => _modalOpen;
  @override
  bool get acknowledged => _acknowledged;
  @override
  bool get installing => _state is UpdateInstalling;
  @override
  int? get countdown => _countdown;
  @override
  String? get lastError => _lastError;
  @override
  String? get failedStep => _failedStep;
  @override
  ManualCheck get manualCheck => _manualCheck;
  @override
  WhatsNew? get whatsNew => _whatsNew;
  @override
  bool get installRequiresUserConfirmation => _android;
  @override
  bool get canPostpone =>
      _candidate?.manifest.urgency != UpdateUrgency.critical;
  @override
  List<CriterionState> get criteriaStates => _criteriaStates;
  @override
  bool isFixing(String id) => false;

  // ----------------------------------------------------------------- ações

  @override
  void openModal() => modalOpen = true;

  @override
  void postpone() => modalOpen = false;

  @override
  void setAcknowledged(bool value) {
    _acknowledged = value;
    notifyListeners();
  }

  @override
  Future<void> download() async => _go(UpdatePreviewScenario.downloading);

  @override
  Future<void> install() async => _go(UpdatePreviewScenario.installing);

  @override
  Future<void> allowInstall() async => _go(UpdatePreviewScenario.ready);

  @override
  Future<void> retry() async => _go(UpdatePreviewScenario.available);

  @override
  Future<void> runFix(String id) async {
    _criteriaStates = [
      for (final s in _criteriaStates)
        s.criterion.id == id ? CriterionState(s.criterion, Criterion.pass()) : s
    ];
    final state = _state;
    if (state is UpdateAvailable) {
      _state = UpdateAvailable(state.candidate, [
        ..._criterionBlockers(),
        ...state.blockers.where((b) => b.code != KitBlockerCodes.criterion),
      ]);
    }
    notifyListeners();
  }

  @override
  Future<void> checkForUpdates() async {
    _go(UpdatePreviewScenario.checking);
    _timer = Timer(const Duration(milliseconds: 1200),
        () => show(UpdatePreviewScenario.upToDate));
  }

  @override
  Future<void> checkNow() => checkForUpdates();

  @override
  void dismissWhatsNew() => _go(UpdatePreviewScenario.noUpdate);

  /// Vai para [scenario] mantendo o modal como está.
  void _go(UpdatePreviewScenario scenario) {
    final open = _modalOpen;
    show(scenario);
    _modalOpen = open && scenario.modal;
    notifyListeners();
  }

  @override
  Future<void> start(UpdateSettings settings) async {}

  @override
  void notify(CheckTrigger trigger) {}

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Tela de pré-visualização: escolha o estado à esquerda e veja o modal, o
/// "Novidades" e o ponto de acesso com a aparência do projeto. Edite o
/// `update_ui.dart` e salve: o hot reload redesenha.
///
/// Só para desenvolvimento. Abra a partir de um botão em `kDebugMode`, ex.:
/// `Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
/// appUpdatePreview()))`.
class UpdatePreviewPage extends StatefulWidget {
  /// A montagem do `UpdateOverlay` do projeto (`appUpdateOverlay`).
  final UpdateOverlayFor overlay;

  /// Critérios e etapas do projeto (`appUpdate.criteria`, `appUpdate.steps`).
  final List<UpdateCriterion> criteria;
  final UpdateSteps? steps;

  /// Versão "instalada" nos exemplos.
  final String version;
  final int build;

  const UpdatePreviewPage({
    super.key,
    required this.overlay,
    this.criteria = const [],
    this.steps,
    this.version = '1.0.0',
    this.build = 1,
  });

  @override
  State<UpdatePreviewPage> createState() => _UpdatePreviewPageState();
}

class _UpdatePreviewPageState extends State<UpdatePreviewPage> {
  late final UpdatePreviewController _controller = UpdatePreviewController(
    criteria: widget.criteria,
    steps: widget.steps,
    version: widget.version,
    build: widget.build,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Os controles ficam fora do overlay: o modal (e a barreira escura dele)
  // cobre só a tela de exemplo, como no app, e a escolha continua clicável.
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Pré-visualização da atualização'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56),
            child: _Controls(_controller),
          ),
        ),
        body: ClipRect(
          child: widget.overlay(context, _controller, const _SampleScreen()),
        ),
      );
}

/// Uma tela de app de exemplo com os quatro pontos de acesso.
class _SampleScreen extends StatelessWidget {
  const _SampleScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Seu app (exemplo)'),
          actions: const [UpdateAccess.icon(), SizedBox(width: 8)],
        ),
        drawer: const Drawer(
          child: SafeArea(
            child: Column(children: [
              ListTile(title: Text('Menu lateral (exemplo)')),
              Divider(),
              UpdateAccess.tile(),
            ]),
          ),
        ),
        body: const Column(children: [
          UpdateAccess.banner(),
          Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Ponto de acesso: ícone na barra de cima, item no menu '
                  'lateral, faixa no topo (com versão nova e o modal '
                  'fechado) e rodapé.\n\nEdite o update_ui.dart e salve: o '
                  'hot reload redesenha.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ]),
        bottomNavigationBar: const Material(
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              // heightFactor: sem ele o Align ocupa a tela toda.
              child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: UpdateAccess()),
            ),
          ),
        ),
      );
}

class _Controls extends StatelessWidget {
  final UpdatePreviewController controller;
  const _Controls(this.controller);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final android = controller.platform == UpdatePreviewPlatform.android;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              DropdownButton<UpdatePreviewScenario>(
                key: const ValueKey('update-preview-scenario'),
                value: controller.scenario,
                onChanged: (s) => controller.show(s!),
                items: [
                  for (final s in UpdatePreviewScenario.values)
                    if (android || !s.androidOnly)
                      DropdownMenuItem(
                        key: ValueKey('update-preview-${s.name}'),
                        value: s,
                        child: Text(s.label),
                      ),
                ],
              ),
              const SizedBox(width: 16),
              SegmentedButton<UpdatePreviewPlatform>(
                key: const ValueKey('update-preview-platform'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: UpdatePreviewPlatform.windows,
                      label: Text('Windows')),
                  ButtonSegment(
                      value: UpdatePreviewPlatform.android,
                      label: Text('Android')),
                ],
                selected: {controller.platform},
                onSelectionChanged: (s) => controller.platform = s.first,
              ),
              const SizedBox(width: 16),
              Switch(
                key: const ValueKey('update-preview-modal'),
                value: controller.modalOpen,
                onChanged: controller.hasUpdate
                    ? (v) => controller.modalOpen = v
                    : null,
              ),
              const Text('Modal aberto'),
            ]),
          );
        },
      );
}
