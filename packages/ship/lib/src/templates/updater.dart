/// Integração da atualização no app (`ship add updater`).
///
/// Nomes de arquivo e de código em inglês; comentários em português. O
/// `app_update.dart` usa os nomes que o projeto tem (`UpdaterNames`): os
/// marcadores `@@settings_file@@`, `@@criteria_file@@`,
/// `@@criteria_symbol@@`, `@@steps_symbol@@` e `@@local_imports@@` (os imports
/// locais em ordem alfabética). `@@kit_docs@@` é a pasta
/// `docs` do kit no GitHub, na tag do `kit.ref`.
library;

const updaterCoreTemplate =
    r'''// Integração da atualização interna (flutter-ship-kit).
// Gerado: substituído a cada "ship add updater". Não edite: o que é seu
// fica em @@settings_file@@, @@criteria_file@@ e update_ui.dart.
// Guia: @@kit_docs@@/05-integrar-no-app.md
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';

@@local_imports@@

/// Valores do ship.yaml (não mude o id depois da 1ª release).
const kUpdateAppId = '@@app_id@@';
const kUpdateDataFolder = '@@data_folder@@';
const kUpdateKeysAsset = '@@keys_asset@@';

/// O controlador único da atualização (um `ChangeNotifier`). Critérios de
/// aceite e etapas: @@criteria_file@@. Aparelho e armazenamento:
/// @@settings_file@@.
final appUpdate = UpdateController(
  criteria: @@criteria_symbol@@,
  steps: @@steps_symbol@@,
  device: appUpdateDevice,
  storage: appUpdateStorage(),
);

/// Chame no `main()` SEM await (não atrasa a abertura do app):
/// `unawaited(startAppUpdate());`
Future<void> startAppUpdate() async {
  await appUpdate.start(await UpdateSettings.load(
    appId: kUpdateAppId,
    dataFolder: kUpdateDataFolder,
    keysAsset: kUpdateKeysAsset,
  ));
}

/// No MaterialApp: `builder: appUpdateBuilder`. Mostra o modal e o
/// "Novidades" por cima de qualquer tela.
Widget appUpdateBuilder(BuildContext context, Widget? child) =>
    appUpdateOverlay(context, appUpdate, child);

/// A interface da atualização deste app para um controlador. Aparência
/// (modo @@ui@@): update_ui.dart. Textos: @@settings_file@@.
Widget appUpdateOverlay(
        BuildContext context, UpdateController controller, Widget? child) =>
    UpdateOverlay(
      controller: controller,
      texts: appUpdateTexts(context),
      style: appUpdateStyle(context),
@@ui_overlay_args@@      child: child ?? const SizedBox.shrink(),
    );

/// Só para desenvolvimento: o modal, o "Novidades" e o ponto de acesso em
/// cada estado, com a aparência deste app e dados de exemplo (com hot
/// reload, sem publicar nada). Abra de um botão só em debug:
/// `if (kDebugMode) Navigator.of(context).push(MaterialPageRoute(builder:
/// (_) => appUpdatePreview()));`
/// Guia: @@kit_docs@@/13-interface-personalizada.md
Widget appUpdatePreview() => UpdatePreviewPage(
      overlay: appUpdateOverlay,
      criteria: appUpdate.criteria,
      steps: appUpdate.steps,
      version: appUpdate.installedVersion,
      build: appUpdate.installedBuild,
    );
''';

/// `settings.dart`: arquivo do projeto, criado uma vez (createOnly).
const updaterSettingsTemplate =
    r'''// Ajustes da atualização deste projeto: textos, aparelho e armazenamento.
// Arquivo SEU: o ship cria uma vez e não mexe mais. O app_update.dart
// (gerado) lê tudo daqui.
// Guia: @@kit_docs@@/05-integrar-no-app.md
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/widgets.dart';

/// Textos do modal e do rodapé. Troque por `UpdateTexts.en(...)`, ajuste
/// com `.copyWith(...)` ou monte pela tradução do app, lida do [context]
/// (guia acima, "Textos"). Fora do modal: `appUpdateTexts(context).xxx`.
/// Formato da versão (modal e rodapé): `.copyWith(versionFormat: ...)`.
UpdateTexts appUpdateTexts(BuildContext context) =>
    UpdateTexts.pt(appName: '@@app_name@@');

/// Bateria, carregador e conexão limitada
/// (@@kit_docs@@/12-criterios-de-aceite.md, "Do aparelho").
/// Padrão: não informa (só confere o espaço em disco). Exemplo:
///   UpdateDeviceInfo(
///     batteryPercent: () async => ...,
///     charging: () async => ...,
///   )
/// `final`, e não `const`: assim aceita funções.
final UpdateDeviceInfo appUpdateDevice = UpdateDeviceInfo();

/// Onde guardar o estado da atualização (adiamentos e notas do
/// "Novidades"). null = padrão do kit (state.json na pasta do kit). Para usar
/// o banco do app, devolva uma implementação de `UpdateStorage`.
UpdateStorage? appUpdateStorage() => null;
''';

const updaterCriteriaTemplate =
    r'''// Critérios de aceite da atualização: o que precisa estar certo para o app
// poder instalar uma versão nova, e o que fazer antes de instalar e de fechar.
// Arquivo SEU: o ship cria uma vez e não mexe mais (o "ship add criterion"
// só acrescenta esqueletos acima da marca no fim da lista).
// Guia: @@kit_docs@@/12-criterios-de-aceite.md
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';

/// Avaliados quando há versão nova: ao achar, ao abrir o modal, a cada 10 s
/// com ele aberto e logo antes de instalar. Cada `check` devolve:
/// - `Criterion.pass()`: aceito;
/// - `Criterion.fail('motivo')`: impede instalar (aparece no modal);
/// - `Criterion.acknowledge('aviso')`: instala depois do "Estou ciente".
/// Exceção ou demora (mais que `timeout`, padrão 5 s) conta como fail.
final acceptanceCriteria = <UpdateCriterion>[
  // Exemplo: fila local vazia, com botão para enviar (auto: tenta sozinho).
  // UpdateCriterion(
  //   id: 'queue_empty',
  //   label: 'Dados enviados ao servidor',
  //   check: () async {
  //     final pending = await syncQueue.count();
  //     return pending == 0
  //         ? Criterion.pass()
  //         : Criterion.fail('$pending aguardando envio');
  //   },
  //   fix: CriterionAction('Sincronizar agora', syncQueue.send, auto: true),
  // ),
  //
  // Exemplo: nada em andamento.
  // UpdateCriterion(
  //   id: 'nothing_running',
  //   label: 'Nenhuma tarefa em andamento',
  //   check: () async => tasks.running
  //       ? Criterion.fail('pause ou conclua a tarefa')
  //       : Criterion.pass(),
  // ),

  // ship:new-criteria (o "ship add criterion" insere acima desta linha)
];

/// Etapas, em ordem.
/// - beforeInstall: logo antes de abrir o instalador. Se uma falhar, nada é
///   instalado e o modal mostra o nome dela.
/// - beforeExit: com o instalador aberto, antes de fechar o app (até 10 s no
///   total; erro só vai para o log).
final stages = UpdateSteps(
  beforeInstall: [
    // UpdateStep('Backup dos dados', () => database.backup()),
  ],
  beforeExit: [
    // UpdateStep('Fechar banco local', () => database.close()),
  ],
);
''';

/// Marca, no arquivo de critérios, acima da qual o `ship add criterion`
/// insere.
const criteriaMarker = '// ship:new-criteria';

/// A marca gerada até a 0.4.0 (ainda aceita).
const legacyCriteriaMarker = '// ship:novos-criterios';

/// Esqueleto de um critério novo (`ship add criterion <id>`).
const criterionSkeleton = r'''  UpdateCriterion(
    id: '@@id@@',
    label: '@@label@@',
    check: () async {
      // TODO: Criterion.pass(), Criterion.fail('motivo') ou
      // Criterion.acknowledge('aviso').
      return Criterion.pass();
    },
    // fix: CriterionAction('Resolver agora', () async {}),
  ),
''';

/// Pacote que cada gerência de estado precisa no pubspec.
const statePackage = {
  'mobx': 'mobx',
  'getx': 'get',
  'bloc': 'flutter_bloc',
  'provider': 'provider',
};

const updaterStateTemplates = {
  'provider': r'''// Integração com Provider (flutter-ship-kit).
// Gerado: substituído a cada "ship add updater". Não edite: o que é seu
// fica em @@settings_file@@, @@criteria_file@@ e update_ui.dart.
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'app_update.dart';

/// Envolva o app (acima do MaterialApp):
/// `runApp(AppUpdateProvider(child: MyApp()));`
///
/// Em qualquer tela: `context.watch<UpdateController>().blocksNewWork`.
class AppUpdateProvider extends StatelessWidget {
  final Widget child;
  const AppUpdateProvider({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<UpdateController>.value(
          value: appUpdate, child: child);
}
''',
  'getx': r'''// Integração com GetX (flutter-ship-kit).
// Gerado: substituído a cada "ship add updater". Não edite: o que é seu
// fica em @@settings_file@@, @@criteria_file@@ e update_ui.dart.
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:get/get.dart';

import 'app_update.dart';

/// Registre no main: `Get.put(AppUpdateService(), permanent: true);`
///
/// Em qualquer tela: `Obx(() => ... AppUpdateService.to.blocksNewWork.value)`.
class AppUpdateService extends GetxService {
  static AppUpdateService get to => Get.find();

  UpdateController get controller => appUpdate;
  final hasUpdate = false.obs;
  final blocksNewWork = false.obs;
  final modalOpen = false.obs;

  void _sync() {
    hasUpdate.value = appUpdate.hasUpdate;
    blocksNewWork.value = appUpdate.blocksNewWork;
    modalOpen.value = appUpdate.modalOpen;
  }

  void openModal() => appUpdate.openModal();
  Future<void> checkForUpdates() => appUpdate.checkForUpdates();

  @override
  void onInit() {
    super.onInit();
    appUpdate.addListener(_sync);
    _sync();
  }

  @override
  void onClose() {
    appUpdate.removeListener(_sync);
    super.onClose();
  }
}
''',
  'bloc': r'''// Integração com Bloc (Cubit) (flutter-ship-kit).
// Gerado: substituído a cada "ship add updater". Não edite: o que é seu
// fica em @@settings_file@@, @@criteria_file@@ e update_ui.dart.
import 'package:flutter_bloc/flutter_bloc.dart';

import 'app_update.dart';

/// Retrato do que a interface do app costuma precisar.
class AppUpdateView {
  final bool hasUpdate;
  final bool blocksNewWork;
  final bool modalOpen;
  const AppUpdateView(
      {required this.hasUpdate,
      required this.blocksNewWork,
      required this.modalOpen});

  @override
  bool operator ==(Object other) =>
      other is AppUpdateView &&
      other.hasUpdate == hasUpdate &&
      other.blocksNewWork == blocksNewWork &&
      other.modalOpen == modalOpen;

  @override
  int get hashCode => Object.hash(hasUpdate, blocksNewWork, modalOpen);
}

/// Forneça acima do MaterialApp:
/// `BlocProvider(create: (_) => AppUpdateCubit(), child: MyApp())`
///
/// Em qualquer tela:
/// `context.select((AppUpdateCubit c) => c.state.blocksNewWork)`.
class AppUpdateCubit extends Cubit<AppUpdateView> {
  AppUpdateCubit() : super(_snapshot()) {
    appUpdate.addListener(_onChange);
  }

  static AppUpdateView _snapshot() => AppUpdateView(
        hasUpdate: appUpdate.hasUpdate,
        blocksNewWork: appUpdate.blocksNewWork,
        modalOpen: appUpdate.modalOpen,
      );

  void _onChange() => emit(_snapshot());

  void openModal() => appUpdate.openModal();
  Future<void> checkForUpdates() => appUpdate.checkForUpdates();

  @override
  Future<void> close() {
    appUpdate.removeListener(_onChange);
    return super.close();
  }
}
''',
  'mobx': r'''// Integração com MobX, sem build_runner (flutter-ship-kit).
// Gerado: substituído a cada "ship add updater". Não edite: o que é seu
// fica em @@settings_file@@, @@criteria_file@@ e update_ui.dart.
import 'package:mobx/mobx.dart';

import 'app_update.dart';

/// Em qualquer tela:
/// `Observer(builder: (_) => ... appUpdateStore.blocksNewWork.value)`.
///
/// Usa Observable direto (sem @observable): não precisa de codegen. Se o
/// projeto registra stores num injetor (Modular, GetIt...), registre
/// `appUpdateStore` como singleton.
class AppUpdateStore {
  final hasUpdate = Observable(false);
  final blocksNewWork = Observable(false);
  final modalOpen = Observable(false);

  AppUpdateStore() {
    appUpdate.addListener(_sync);
    _sync();
  }

  void _sync() => runInAction(() {
        hasUpdate.value = appUpdate.hasUpdate;
        blocksNewWork.value = appUpdate.blocksNewWork;
        modalOpen.value = appUpdate.modalOpen;
      });

  void openModal() => appUpdate.openModal();
  Future<void> checkForUpdates() => appUpdate.checkForUpdates();

  void dispose() => appUpdate.removeListener(_sync);
}

final appUpdateStore = AppUpdateStore();
''',
};

/// Trecho mostrado no fim do `add updater` (o ship não edita seu main.dart).
const updaterNextSteps = r'''
Próximos passos (o ship NÃO edita seu main.dart):

  // main.dart
  import 'dart:async';
  import '@@import_core@@';

  void main() {
    WidgetsFlutterBinding.ensureInitialized();
    unawaited(startAppUpdate());
@@state_main@@    runApp(...);
  }

  // no MaterialApp (ou MaterialApp.router / GetMaterialApp):
  builder: appUpdateBuilder,

  // critérios de aceite e etapas: @@criteria_path@@
  // (novo critério: ship add criterion <id>)

  // textos, bateria/carregador e armazenamento: @@settings_path@@
  // (fora do modal, os textos são appUpdateTexts(context).xxx)

  // onde quiser o acesso à atualização ("Verificar atualização" /
  // "Atualização disponível"), quantos quiser:
  const UpdateAccess()          // rodapé: versão + botão
  const UpdateAccess.icon()     // AppBar
  const UpdateAccess.tile()     // menu lateral, configurações
  const UpdateAccess.banner()   // faixa no topo, só com versão nova

  // aparência e widgets próprios: @@ui_file@@ (modo @@ui@@)
  // (@@kit_docs@@/13-interface-personalizada.md)
  // ver todos os estados com hot reload, só em debug:
  if (kDebugMode) Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => appUpdatePreview()));

Guia completo: @@kit_docs@@/05-integrar-no-app.md
''';

const updaterStateMain = {
  'provider':
      '    // envolva o app: runApp(AppUpdateProvider(child: MyApp()));\n',
  'getx': '    Get.put(AppUpdateService(), permanent: true);\n',
  'bloc':
      '    // runApp(BlocProvider(create: (_) => AppUpdateCubit(), child: MyApp()));\n',
  'mobx':
      '    // appUpdateStore já nasce ligado (lib/app_update/app_update_store.dart)\n',
  'none': '',
};

const updaterStateFileName = {
  'provider': 'app_update_provider.dart',
  'getx': 'app_update_service.dart',
  'bloc': 'app_update_cubit.dart',
  'mobx': 'app_update_store.dart',
};
