# 05. Integrar no app

O `ship add updater` gera, em `lib/app_update/`:

| Arquivo | De quem | Para quê |
|---|---|---|
| `app_update.dart` | **gerado**: substituído a cada `add updater`, não edite | liga tudo: controlador, `startAppUpdate()`, `appUpdateBuilder` e a pré-visualização (`appUpdatePreview()`) |
| arquivo da gerência de estado | **gerado** | ponte para provider, getx, bloc ou mobx (seção 6) |
| `criteria.dart` | **seu**: criado uma vez | critérios de aceite e etapas (seção 2) |
| `settings.dart` | **seu**: criado uma vez | textos, dados do aparelho e armazenamento (seção 4) |
| `update_ui.dart` | **seu**: criado uma vez | aparência (seção 5) |

Tudo o que é do seu projeto fica nos três arquivos seus; o `app_update.dart`
só lê deles. **O ship não edita seu `main.dart`**: ao final, imprime o
trecho exato. Este guia explica cada parte.

> **Nomes de arquivo e de código.** Desde a 0.5.0 o kit gera em inglês:
> `settings.dart`, `criteria.dart`, `acceptanceCriteria`, `stages` e a marca
> `// ship:new-criteria`; os comentários continuam em português. Projetos de
> até a 0.4.0 têm `ajustes.dart`, `criterios.dart`, `criteriosDeAceite`,
> `etapas` e `// ship:novos-criterios`, e continuam funcionando: o `add
> updater` lê os nomes que o projeto tem (arquivo e símbolos declarados) e
> gera o `app_update.dart` com eles. Para passar aos nomes novos, renomeie os
> arquivos e os símbolos e rode `ship add updater`. Vale também para quem
> renomeou à mão: o `doctor` avisa se o `app_update.dart` não usa os nomes do
> projeto.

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

// onde quiser (rodapé, AppBar, menu), quantos quiser:
const UpdateAccess(),                   // 3. "Verificar atualização" / botão pulsando
```

O ponto de acesso (`UpdateAccess`) tem quatro presets prontos, todos com os
textos, as cores e os ícones do kit:

| Preset | Para | Sem versão nova | Com versão nova |
|---|---|---|---|
| `UpdateAccess()` | rodapé, barra inferior | "Verificar atualização" + "Versão X+N" | botão "Atualização disponível" pulsando, com o download |
| `UpdateAccess.icon()` | AppBar, barra de ferramentas | ícone de atualizar (gira ao verificar); a dica traz a versão | ícone com ponto de aviso e anel de progresso no download; abre o modal |
| `UpdateAccess.tile()` | menu lateral, configurações, "Sobre" | `ListTile` "Verificar atualização" com a versão | "Atualização disponível" / "Baixando 42%" com o progresso; abre o modal |
| `UpdateAccess.banner()` | topo de uma tela | não aparece | faixa com o status e o botão "Ver" (`UpdateTexts.openUpdate`); some com o modal aberto |

```dart
AppBar(title: const Text('Pedidos'), actions: const [UpdateAccess.icon()]);
Drawer(child: ListView(children: const [..., UpdateAccess.tile()]));
Column(children: const [UpdateAccess.banner(), Expanded(child: MinhaTela())]);
```

Para um desenho próprio (botão do seu design system, item de menu, selo),
use `builder` ([13](13-interface-personalizada.md)). Até a 0.5.x o nome era
`UpdateFooter`: continua funcionando, é o mesmo widget.

Já tem um `builder`? Encadeie:

```dart
builder: (context, child) => appUpdateBuilder(context, MeuBuilder(child: child)),
```

### O que aparece para o usuário

| Situação | Rodapé (`UpdateAccess()`) | Modal |
|---|---|---|
| Sem versão nova | "Verificar atualização" (clicável) + "Versão X+N" (ex.: "Versão 1.0.0+8"; formato em `versionFormat`, seção 4) | — |
| Clicou em verificar | "Verificando..." → "Você está na versão mais recente" (4 s) ou "Não foi possível verificar" | abre se achar versão nova |
| Versão nova (`normal`) | botão **"Atualização disponível" pulsando** | abre ao clicar no botão (ou sozinho com `auto_open: true`) |
| Baixando | "Baixando 42%" | barra de progresso |
| Baixada | "Pronta para instalar" | "Atualizar agora" |
| Reabriu atualizado | — | **"Novidades da versão X"** com as notas, botão "Entendi" |
| Rodando com `flutter run` | só "Versão X+N" | — (atualização desligada fora do build do pipeline) |

**No Android** ([18](18-android.md#1-como-fica-para-o-usuário)) a
integração é a mesma, com quatro diferenças, todas tratadas pelo kit:

| Diferença | O que aparece |
|---|---|
| Permissão na primeira vez | o modal mostra **"Permitir"**, que abre "Instalar apps desconhecidos"; quando o usuário volta, o app continua sozinho |
| Confirmação do sistema | "Atualizar agora" abre a confirmação do Android; cancelar mantém o app aberto, com um aviso no modal |
| Crítica | bloqueia o app, mas **sem contagem regressiva**: o usuário confirma |
| Depois de instalar | o Android fecha o app; o usuário abre pelo ícone e vê o "Novidades" |

## 2. Critérios de aceite e etapas

O que precisa estar certo para instalar (fila vazia, nada rodando, banco
fechado...) e o que fazer antes de instalar e de fechar (backup, fechar o
banco) é de cada projeto: fica em `lib/app_update/criteria.dart`, que o ship
cria uma vez e não sobrescreve. Guia completo, com exemplos prontos:
[12. Critérios de aceite](12-criterios-de-aceite.md).

```dart
final acceptanceCriteria = <UpdateCriterion>[
  UpdateCriterion(
    id: 'nada_rodando',
    label: 'Nenhuma tarefa em andamento',
    check: () async => tarefas.rodando
        ? Criterion.fail('pause ou conclua a tarefa')
        : Criterion.pass(),
  ),
];

final stages = UpdateSteps(
  beforeInstall: [UpdateStep('Backup dos dados', () => banco.backup())],
  beforeExit: [UpdateStep('Fechar banco local', () => banco.close())],
);
```

Novo critério com esqueleto: `dart run ship:ship add criterion <id>`.

> **Não pule esta parte.** Uma release `critical` instala sozinha 60 s
> depois de pronta, quando nada bloqueia. Sem critérios, isso pode acontecer
> no meio de um trabalho. Ver [16](16-riscos.md#interromper-o-trabalho-do-usuário).
> No Android a crítica não instala sozinha, mas os critérios e o
> `beforeInstall` valem igual.

> **`beforeExit` não roda no Android.** Lá quem fecha o app é o sistema,
> durante a instalação. O que precisa acontecer antes (fechar o banco,
> gravar o que está pendente) vai no `beforeInstall`.

O modal reavalia a cada 10 s enquanto aberto. Ao terminar um trabalho, avise
para reavaliar na hora (e checar versão nova, um bom momento):

```dart
appUpdate.notify(CheckTrigger.taskFinished);   // ou taskPaused, login
```

## 3. Bloquear trabalho novo durante atualização crítica

```dart
if (appUpdate.blocksNewWork) {
  mostrarAviso(appUpdateTexts(context).newWorkBlocked);   // de settings.dart
  appUpdate.openModal();
  return;
}
```

## 4. Textos, aparelho e armazenamento (`settings.dart`)

`lib/app_update/settings.dart` é **seu**: o ship cria uma vez, com o modelo
abaixo, e nunca mais toca (nem com `--force`). O `app_update.dart` gerado
lê os três símbolos dele; mantenha os nomes e os tipos.

```dart
// settings.dart, como o ship cria
UpdateTexts appUpdateTexts(BuildContext context) =>
    UpdateTexts.pt(appName: 'Meu App');

final UpdateDeviceInfo appUpdateDevice = UpdateDeviceInfo();

UpdateStorage? appUpdateStorage() => null;
```

| Símbolo | O que é | Padrão do modelo |
|---|---|---|
| `appUpdateTexts(context)` | textos do modal, do "Novidades" e do rodapé | `UpdateTexts.pt` com o `app.name` do `ship.yaml` |
| `appUpdateDevice` | como ler bateria, carregador e conexão limitada ([doc 12 §5](12-criterios-de-aceite.md#5-dados-do-aparelho)) | não informa (só o disco é conferido) |
| `appUpdateStorage()` | onde guardar adiamentos e as notas do "Novidades" | `null` = `state.json` na pasta do kit (`%LOCALAPPDATA%\<app.data_folder>`; no Android, na pasta de suporte do app) |

### Textos e tradução

`UpdateTexts.pt(appName: ...)` e `UpdateTexts.en(...)` vêm prontos. Os
textos são uma **função do `context`**: fora do modal, como na seção 3, use
`appUpdateTexts(context).xxx` (importe o `settings.dart`).

Trocar um texto do kit:

```dart
UpdateTexts appUpdateTexts(BuildContext context) =>
    UpdateTexts.pt(appName: 'Meu App').copyWith(
      custom: (b) => switch (b.code) {                // trocar um texto do kit
        BlockerCodes.lowBattery => 'Ligue o carregador para atualizar',
        _ => null,                                    // null = texto do kit
      },
    );
```

Os critérios do projeto não passam por aqui: o texto é o `label` e a mensagem
do `Criterion.fail(...)` / `Criterion.acknowledge(...)`. Com tradução, monte
esses textos com as suas chaves dentro do `check`.

**Com o sistema de tradução do app** (ex.: easy_localization, intl): leia o
idioma do `context`. O `appUpdateBuilder` fica no `builder` do
`MaterialApp` e chama `appUpdateTexts(context)` a cada reconstrução, então os
textos acompanham a troca de idioma:

```dart
UpdateTexts appUpdateTexts(BuildContext context) =>
    context.locale.languageCode == 'pt'
        ? UpdateTexts.pt(appName: 'Meu App')
        : UpdateTexts.en(appName: 'My App');
```

**Formato da versão.** O modal e o rodapé mostram a versão no mesmo formato,
`versão+build` (ex.: `1.0.0+8`). Para trocar nos dois de uma vez:

```dart
UpdateTexts.pt(appName: 'Meu App').copyWith(
  versionFormat: (version, build) => version,         // sem o build
  // versionLabel: (v) => 'v$v',                       // texto do rodapé
);
```

O `versionLabel` recebe a versão já formatada. Quem desenha o rodapé
(`custom`) também tem `version` e `build` separados no `UpdateAccessView`.

Para todos os campos, veja `UpdateTexts` em
`packages/desktop_updater_flutter/lib/src/texts.dart` (cada um com o texto pt/en).

**Montou o `UpdateTexts(...)` campo a campo** (com as suas chaves de
tradução)? Campos novos do kit entram como opcionais, então o seu código
continua compilando; mas, para usar o texto novo, acrescente o campo. Desde a
0.3.3: `postponeExpiredSubtitle`, o subtítulo do `urgent` quando os
adiamentos acabaram (sem ele, aparece o `requiredSubtitle`, que fala em
"obrigatória").

As **notas de versão** não são traduzidas: aparecem como escritas no
`release-notes/X.Y.Z.json`.

### Armazenamento

O padrão (`null`) grava um `state.json` pequeno na pasta do kit, em
`%LOCALAPPDATA%`. Para guardar no banco do app (Hive, SharedPreferences...), devolva uma
implementação de `UpdateStorage` (`load`, `read`, `write`; o `write` precisa
garantir que chegou ao disco, porque o app pode fechar logo depois):

```dart
UpdateStorage? appUpdateStorage() => MeuStorageNoHive(box: 'atualizacao');
```

`appUpdateStorage()` é chamado uma vez, quando o `appUpdate` é criado.

### Vindo da 0.2.0

Na 0.2.0 os textos ficavam no `app_update.dart`, numa variável
`appUpdateTexts`. Ao atualizar o kit e rodar `add updater`:

- o `settings.dart` é criado com o modelo; leve para ele o que você tinha
  mudado no `app_update.dart` (o aviso do `add` e o `git diff` mostram);
- `appUpdateTexts.xxx` no código do app não compila mais: troque por
  `appUpdateTexts(context).xxx`.

## 5. Aparência

Sem nada configurado, a interface segue o `Theme` do app
(`colorScheme.primary`, `surface`, `textTheme`). Para usar o seu sistema de
design há **três níveis**, escolhidos em `updater.ui` no `ship.yaml`. O
`ship add updater` gera `lib/app_update/update_ui.dart` com o modelo do
nível escolhido. Esse arquivo é seu: o ship cria uma vez e nunca sobrescreve.

| `updater.ui` | Você faz | O kit faz |
|---|---|---|
| `default` | tokens (`UpdateStyle`): textos, cores, medidas, ícones | desenha tudo |
| `components` | troca peças (`UpdateComponents`): botão, linha, moldura, rodapé... | desenha o resto e entrega os dados de cada peça |
| `custom` | desenha modal, "Novidades" e rodapé inteiros | decide o que mostrar, as regras, as ações e quando abrir |

Em todos, a **lógica é do kit** (habilitar ou não um botão, qual status,
qual texto). Você só cuida do visual. Guia completo, com todos os tokens e
peças: [13-interface-personalizada.md](13-interface-personalizada.md).

**Nível 1, só tokens.** `appUpdateStyle` recebe o `context` do
`MaterialApp.builder`, então pode ler o seu tema:

```dart
UpdateStyle appUpdateStyle(BuildContext context) {
  final t = Theme.of(context).extension<MeuTema>()!;
  return UpdateStyle(
    accent: t.primaria,
    surface: t.fundo,
    titleStyle: meuTextStyle(tamanho: 20, peso: 'bold', cor: t.texto),
    bodyStyle: meuTextStyle(tamanho: 14, cor: t.texto),
    icons: const UpdateIcons(refresh: Icons.sync),
  );
}
```

**Nível 2, peças.** Cada peça recebe os dados já decididos e o widget padrão
(`fallback`), que você pode devolver, embrulhar ou trocar:

```dart
final appUpdateComponents = UpdateComponents(
  button: (context, action, _) => MeuBotao(
    texto: action.label,
    carregando: action.loading,
    aoTocar: action.onTap,          // null = desabilitado
    destaque: action.primary,
  ),
  footerUpdateButton: (context, data, _) => UpdatePulse(
    active: data.pulsing,
    child: MeuBotao(texto: data.label, aoTocar: data.onTap),
  ),
);
```

**Nível 3, do zero.** `buildUpdateModal`, `buildWhatsNew` e
`buildUpdateAccess` recebem uma visão pronta (`UpdateModalView`,
`WhatsNewView`, `UpdateAccessView`). O modelo `custom` já vem completo,
reproduzindo o padrão com marcas `// TROQUE:` nos pontos de troca. A barreira
escura atrás do modal continua com o kit e não fecha com clique.

Para ter dois pontos de acesso diferentes (ex.: barra inferior e menu
lateral), passe o desenho na instância, que vence o do `UpdateOverlay`:
`UpdateAccess(builder: meuAcessoLateral)`. Ou use um preset
(`UpdateAccess.tile()`) num deles.

**Mudar de nível depois:** troque `updater.ui` e rode `ship add updater`.
O seu `update_ui.dart` não é tocado. O modelo novo é gravado ao lado
(`update_ui_<modo>_example.dart`) para você copiar o que quiser.

Áreas de toque têm 48 px (tablet) e o modal rola em telas pequenas.

**Ver na tela sem publicar:** o `appUpdatePreview()` abre uma tela com o
modal, o "Novidades" e o ponto de acesso em cada estado, com a sua
aparência e hot reload. Abra de um botão só em debug
([13 §7](13-interface-personalizada.md#7-ver-na-tela-pré-visualização)).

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
| `installRequiresUserConfirmation` | `true` no Android: a instalação pede a confirmação do sistema (sem contagem na crítica) |
| `installAttempt` | resultado da última tentativa no Android (`canceled`, `permissionRequired`) ou `null` |
| `allowInstall()`, `recheckInstallPermission()` | Android: abrir a tela "Instalar apps desconhecidos" e conferir de novo ao voltar (o overlay já cuida) |

Quer outra interface? Prefira os níveis da seção 5: as regras (qual botão,
habilitado ou não) continuam no kit. Montar tudo direto sobre o
`UpdateController`, sem `UpdateOverlay`/`UpdateAccess`, também funciona, mas
aí as regras ficam por sua conta.

## 8. Testar a integração

- `flutter run`: atualização desligada (o rodapé mostra só a versão). É o
  esperado: o build do pipeline embute `UPDATE_DIST_REPO`.
- Para ver o fluxo real numa máquina de teste: instale o `.exe` de uma release
  publicada e publique uma versão seguinte. Sem publicar: o ensaio local
  ([15 §10](15-como-funciona.md#10-ensaio-local--rehearsalurl)). No Android,
  o mesmo com o `.apk` da release num aparelho ou emulador; ensaio:
  [18 §5](18-android.md#5-ensaio-no-android).
- O kit registra o que faz no log com o prefixo `desktop_updater_flutter:`
  (console do `flutter run`, DevTools). Num build de release isso não vai
  para arquivo: para diagnóstico em produção, registre `appUpdate.state` e
  `appUpdate.lastError` no log do seu app.
- Não guarde dados do usuário na pasta do programa: o instalador a
  sobrescreve ([16](16-riscos.md#dados)).
- Testes de widget: `UpdateController.test(...)` aceita um `DesktopUpdater`
  com fakes e `MemoryUpdateStorage`. Exemplo completo:
  `packages/desktop_updater_flutter/test/update_ui_test.dart`.
- Ao rodar IO de verdade em `testWidgets` (arquivos, criptografia), use
  `tester.runAsync`: o relógio falso do teste não avança IO real.
