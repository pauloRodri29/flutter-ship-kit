# 05. Integrar no app

O `ship add updater` gera `lib/app_update/app_update.dart` (comum a todos),
`lib/app_update/criterios.dart` (os critérios de aceite do SEU projeto) e um
arquivo da sua gerência de estado. **Ele não edita seu `main.dart`**: ao
final, imprime o trecho exato. Este guia explica cada parte.

## 1. O mínimo (3 linhas)

```dart
import 'dart:async';
import 'package:meu_app/app_update/app_update.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(startAppUpdate());          // 1. liga (sem atrasar a abertura)
  runApp(const MyApp());
}

// no MaterialApp / MaterialApp.router / GetMaterialApp:
builder: appUpdateBuilder,              // 2. modal e "Novidades" por cima de tudo

// onde quiser (rodapé, barra lateral, menu):
const UpdateFooter(),                   // 3. "Verificar atualização" / botão pulsando
```

Já tem um `builder`? Encadeie:

```dart
builder: (context, child) => appUpdateBuilder(context, MeuBuilder(child: child)),
```

### O que aparece para o usuário

| Situação | Rodapé (`UpdateFooter`) | Modal |
|---|---|---|
| Sem versão nova | "Verificar atualização" (clicável) + "Versão X" | — |
| Clicou em verificar | "Verificando..." → "Você está na versão mais recente" (4 s) ou "Não foi possível verificar" | abre se achar versão nova |
| Versão nova (`normal`) | botão **"Atualização disponível" pulsando** | abre ao clicar no botão (ou sozinho com `auto_open: true`) |
| Baixando | "Baixando 42%" | barra de progresso |
| Baixada | "Pronta para instalar" | "Atualizar agora" |
| Reabriu atualizado | — | **"Novidades da versão X"** com as notas, botão "Entendi" |
| Rodando com `flutter run` | só "Versão X" | — (atualização desligada fora do build do pipeline) |

## 2. Critérios de aceite e etapas

O que precisa estar certo para instalar (fila vazia, nada rodando, banco
fechado...) e o que fazer antes de instalar e de fechar (backup, fechar o
banco) é de cada projeto: fica em `lib/app_update/criterios.dart`, que o ship
cria uma vez e não sobrescreve. Guia completo, com exemplos prontos:
[12. Critérios de aceite](12-criterios-de-aceite.md).

```dart
final criteriosDeAceite = <UpdateCriterion>[
  UpdateCriterion(
    id: 'nada_rodando',
    label: 'Nenhuma tarefa em andamento',
    check: () async => tarefas.rodando
        ? Criterion.fail('pause ou conclua a tarefa')
        : Criterion.pass(),
  ),
];

final etapas = UpdateSteps(
  beforeInstall: [UpdateStep('Backup dos dados', () => banco.backup())],
  beforeExit: [UpdateStep('Fechar banco local', () => banco.close())],
);
```

Novo critério com esqueleto: `dart run ship:ship add criterion <id>`.

O modal reavalia a cada 10 s enquanto aberto. Ao terminar um trabalho, avise
para reavaliar na hora (e checar versão nova, um bom momento):

```dart
appUpdate.notify(CheckTrigger.taskFinished);   // ou taskPaused, login
```

## 3. Bloquear trabalho novo durante atualização crítica

```dart
if (appUpdate.blocksNewWork) {
  mostrarAviso(appUpdateTexts.newWorkBlocked);
  appUpdate.openModal();
  return;
}
```

## 4. Textos e tradução

`UpdateTexts.pt(appName: ...)` e `UpdateTexts.en(...)` vêm prontos. Ajustes:

```dart
final appUpdateTexts = UpdateTexts.pt(appName: 'Meu App').copyWith(
  custom: (b) => switch (b.code) {                    // trocar um texto do kit
    BlockerCodes.lowBattery => 'Ligue o carregador para atualizar',
    _ => null,                                        // null = texto do kit
  },
);
```

Os critérios do projeto não passam por aqui: o texto é o `label` e a mensagem
do `Criterion.fail(...)` / `Criterion.acknowledge(...)`. Com tradução, monte
esses textos com as suas chaves dentro do `check`.

**Com o sistema de tradução do app** (ex.: easy_localization, intl): monte o
`UpdateTexts` a partir das suas chaves e passe ao `UpdateOverlay`. Como o
`UpdateOverlay` fica no `builder` do `MaterialApp`, ele é reconstruído quando o
idioma muda:

```dart
Widget appUpdateBuilder(BuildContext context, Widget? child) => UpdateOverlay(
      controller: appUpdate,
      texts: context.locale.languageCode == 'pt'
          ? UpdateTexts.pt(appName: 'Meu App')
          : UpdateTexts.en(appName: 'My App'),
      child: child ?? const SizedBox.shrink(),
    );
```

Para todos os campos, veja `UpdateTexts` em
`packages/desktop_updater_flutter/lib/src/texts.dart` (cada um com o texto pt/en).

As **notas de versão** não são traduzidas: aparecem como escritas no
`release-notes/X.Y.Z.json`.

## 5. Aparência

Segue o `Theme` do app (`colorScheme.primary`, `surface`, `textTheme`).
Para ajustar:

```dart
UpdateOverlay(
  controller: appUpdate,
  texts: appUpdateTexts,
  style: const UpdateStyle(
    accent: Color(0xFF1565C0),   // botão pulsando, botões principais
    success: Color(0xFF2E7D32),
    warning: Color(0xFFEF6C00),
    danger: Color(0xFFC62828),
    radius: 12,
    maxWidth: 560,
  ),
  child: child,
)
```

Áreas de toque têm 48 px (tablet) e o modal rola em telas pequenas.

## 6. Cada gerência de estado

O `UpdateController` é um `ChangeNotifier`: funciona com qualquer uma. O
arquivo gerado só expõe o estado do jeito de cada uma.

### Provider (`app_update_provider.dart`)

```dart
runApp(const AppUpdateProvider(child: MyApp()));
// em qualquer tela:
final bloqueado = context.watch<UpdateController>().blocksNewWork;
```

### GetX (`app_update_service.dart`)

```dart
Get.put(AppUpdateService(), permanent: true);   // no main, antes do runApp
// em qualquer tela:
Obx(() => Text('${AppUpdateService.to.hasUpdate.value}'));
```

### Bloc (`app_update_cubit.dart`)

```dart
runApp(BlocProvider(create: (_) => AppUpdateCubit(), child: const MyApp()));
// em qualquer tela:
final bloqueado = context.select((AppUpdateCubit c) => c.state.blocksNewWork);
```

### MobX (`app_update_store.dart`)

Sem `build_runner` (usa `Observable` direto):

```dart
Observer(builder: (_) => Text('${appUpdateStore.hasUpdate.value}'));
```

Com Modular/GetIt, registre `appUpdateStore` como singleton.

### Nenhuma (`none`)

Use `appUpdate` direto com `ListenableBuilder(listenable: appUpdate, ...)`.

## 7. API do controlador (resumo)

| Membro | Para quê |
|---|---|
| `start(settings)` | liga (chamado por `startAppUpdate`) |
| `hasUpdate`, `blocksNewWork`, `modalOpen`, `state`, `candidate` | leitura para a sua interface |
| `checkForUpdates()` | o "Verificar atualização" (abre o modal se achar) |
| `openModal()`, `postpone()` | abrir / "Lembrar mais tarde" |
| `notify(CheckTrigger)` | evento do app (ex.: `taskFinished`) |
| `addCriterion`, `removeCriterion`, `criteriaStates`, `runFix(id)` | critérios de aceite ([doc 12](12-criterios-de-aceite.md)) |
| `lastError`, `failedStep` | falha da instalação (e qual etapa) |
| `whatsNew`, `dismissWhatsNew()` | "Novidades" (o overlay já cuida) |

Quer outra interface? Use o `UpdateController` e monte seus widgets: o
`UpdateOverlay`/`UpdateFooter` são opcionais.

## 8. Testar a integração

- `flutter run`: atualização desligada (o rodapé mostra só a versão). É o
  esperado: o build do pipeline embute `UPDATE_DIST_REPO`.
- Para ver o fluxo real numa máquina de teste: instale o `.exe` de uma release
  publicada e publique uma versão seguinte.
- Testes de widget: `UpdateController.test(...)` aceita um `DesktopUpdater`
  com fakes e `MemoryUpdateStorage`. Exemplo completo:
  `packages/desktop_updater_flutter/test/update_ui_test.dart`.
- Ao rodar IO de verdade em `testWidgets` (arquivos, criptografia), use
  `tester.runAsync`: o relógio falso do teste não avança IO real.
