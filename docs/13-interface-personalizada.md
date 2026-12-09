# 13. Interface personalizada

> **Status: especificação para implementar (alvo: 0.2.0).** Este documento
> descreve o que mudar no `desktop_updater_flutter` e no `ship` para que cada
> projeto use o visual padrão do kit **ou** o próprio estilo e os próprios
> widgets. A seção 10 traz a ordem de implementação e a 11 lista os outros
> documentos a atualizar junto.

## 1. Problema

Hoje a interface (modal, rodapé, "Novidades") só aceita o `UpdateStyle`
(cores, raio e largura) e lê o resto do `Theme` nativo (`textTheme`,
`colorScheme`, `hintColor`). Isso não serve a um projeto com **sistema de
design próprio**, em que:

- os textos vêm de um widget do projeto (ex.: `AppText`) ou de uma função de
  estilo própria (ex.: `textStyle(...)`), não do `textTheme`;
- as cores vêm de uma `ThemeExtension` do projeto, não do `colorScheme`;
- os botões, os cards e os modais são componentes do projeto.

O pacote **não pode** importar nada do projeto (seria uma dependência
circular, e o kit deixaria de ser reutilizável). Então o projeto precisa
**entregar** o estilo e os widgets ao kit, e o kit continua decidindo **o
quê** mostrar e **quando**.

## 2. Ideia: três níveis

| Nível | Nome | O projeto faz | O kit faz |
|---|---|---|---|
| 1 | **Padrão** | ajusta tokens (`UpdateStyle`): textos, cores, espaçamentos, ícones | desenha tudo |
| 2 | **Peças** | troca peças pontuais (`UpdateComponents`): botão, linha, moldura, versão do rodapé... | desenha o resto e entrega os dados de cada peça |
| 3 | **Do zero** | desenha o modal, o rodapé e o "Novidades" inteiros (`modalBuilder`, `footerBuilder`, `whatsNewBuilder`) | decide o que mostrar, as regras, as ações e quando abrir; entrega tudo pronto numa **visão** |

Os níveis se combinam. Por exemplo, o modal do zero (nível 3) com o rodapé
padrão (nível 1) e o botão do projeto (nível 2).

**Regra de ouro:** nenhuma regra de negócio fica num widget. Habilitar ou
desabilitar um botão, qual status mostrar, qual texto usar, se o botão pisca:
tudo isso fica nas **visões** (seção 3), que o padrão e os personalizados usam
igual. Quem personaliza só cuida do visual.

**Prioridade** (do mais forte ao mais fraco, para cada parte):

1. `builder` passado na própria instância (ex.: `UpdateFooter(builder: ...)`);
2. builder do nível 3 no `UpdateOverlay`;
3. peça do nível 2 em `UpdateComponents`;
4. widget padrão com os tokens do `UpdateStyle`.

## 3. Etapa 1: visões (lógica fora dos widgets)

Arquivo novo: `packages/desktop_updater_flutter/lib/src/ui/views.dart`,
exportado em `desktop_updater_flutter.dart`. As classes são **imutáveis**,
**sem dependência de widget**, só com `VoidCallback`, e cada uma tem um
construtor `from(...)` puro, testável sem `pumpWidget`.

### 3.1 Peças básicas

```dart
enum UpdateTone { neutral, info, success, warning, danger }

/// Uma ação (botão). `onTap == null` = desabilitada.
@immutable
class UpdateAction {
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final bool primary;          // principal (destaque) ou secundária
  bool get enabled => onTap != null && !loading;
  const UpdateAction({required this.label, this.onTap,
      this.loading = false, this.primary = true});
}

/// Linha com ícone semântico (o ícone real vem do UpdateStyle.icons).
@immutable
class UpdateLineView {
  final String text;
  final UpdateTone tone;
  final UpdateIconKind icon;   // pass, fail, acknowledge, blocked, info,
                               // warning, check, error, downloaded, ...
}

@immutable
class UpdateVersionView { final String label; final String value; }
```

**Tom → cor** (no padrão, resolvido pelo `ResolvedUpdateStyle` da seção 4):

| `UpdateTone` | Cor | Onde aparece hoje |
|---|---|---|
| `neutral` | `muted` (hoje `hintColor`) | "Verificando…" e "Verificar atualização" no rodapé |
| `info` | `accent` | aviso de nível `info` nas notas |
| `success` | `success` | em dia, baixado, critério aceito, notas do "Novidades" |
| `warning` | `warning` | aviso `actionRequired`/`check`, motivo que pede ciência, critério `acknowledge` |
| `danger` | `danger` | erro, motivo que bloqueia, critério recusado |

### 3.2 Modal: `UpdateModalView`

```dart
@immutable
class UpdateModalView {
  final String title;
  final String subtitle;               // texts.subtitle ou requiredSubtitle
  final bool required;                 // !controller.canPostpone
  final UpdateVersionView? current;    // null sem candidato
  final UpdateVersionView? next;
  final UpdateReleaseNotesView? releaseNotes;
  final UpdateStatusView status;
  final UpdateChecklistView? checklist;  // null = sem bloqueios
  final String? countdown;             // texto pronto (texts.countdown)
  final String restartNotice;
  final UpdateAction? primary;
  final UpdateAction? secondary;

  factory UpdateModalView.from(UpdateController c, UpdateTexts t);
}

@immutable
class UpdateReleaseNotesView {
  final String title;                 // texts.releaseNotes
  final List<String> notes;
  final String emptyText;             // texts.noReleaseNotes
  final String warningsTitle;         // texts.warnings
  final List<UpdateLineView> warnings;  // tom e ícone já resolvidos pelo nível
}

/// Status do modal. Selado: o projeto faz um `switch` exaustivo.
sealed class UpdateStatusView { final String text; }
final class UpdateStatusChecking    extends UpdateStatusView {}
final class UpdateStatusInstalling  extends UpdateStatusView {}
final class UpdateStatusUpToDate    extends UpdateStatusView {}
final class UpdateStatusDownloading extends UpdateStatusView {
  final double fraction;               // 0..1
  final int percent;                   // floor(fraction * 100)
}
final class UpdateStatusReady       extends UpdateStatusView {}
final class UpdateStatusError       extends UpdateStatusView {
  final bool rejected;                 // assinatura/manifesto inválido
  final String? failedStep;
}
final class UpdateStatusNone        extends UpdateStatusView {} // disponível

@immutable
class UpdateChecklistView {
  final String title;                        // texts.beforeUpdate
  final List<UpdateCriterionView> criteria;
  final List<UpdateLineView> engine;         // bateria, disco, rede...
  final UpdateAcknowledgeView? acknowledge;  // null = não precisa
}

@immutable
class UpdateCriterionView {
  final String id;
  final String label;
  final String? message;
  final CriterionStatus status;
  /// Texto ("label" ou "label: message", regra atual), tom e ícone já
  /// resolvidos: a peça `line` (nível 2) vale também para os critérios.
  final UpdateLineView line;
  final UpdateAction? fix;      // null quando não há correção ou não bloqueia
}

@immutable
class UpdateAcknowledgeView {
  final String text;            // texts.acknowledge
  final bool value;
  final ValueChanged<bool> onChanged;
}
```

### 3.3 Rodapé: `UpdateFooterView`

```dart
@immutable
class UpdateFooterView {
  final String versionText;            // texts.versionLabel(installedVersion)
  final UpdateFooterAction action;
  factory UpdateFooterView.from(UpdateController c, UpdateTexts t);
}

sealed class UpdateFooterAction {}
/// Atualização desligada (ex.: `flutter run` sem `--dart-define`).
final class UpdateFooterHidden extends UpdateFooterAction {}
/// Há versão nova: botão de destaque.
final class UpdateFooterAvailable extends UpdateFooterAction {
  final String label;        // available / downloadingPercent / readyToInstall
  final bool pulsing;        // !controller.modalOpen
  final int? percent;        // durante o download
  final VoidCallback onTap;  // controller.openModal
}
/// Sem versão nova: "Verificar atualização" e o resultado.
final class UpdateFooterManualCheck extends UpdateFooterAction {
  final ManualCheck check;   // idle, checking, upToDate, failed
  final String text;         // checkUpdate / checkingShort / upToDateShort / checkFailed
  final UpdateTone tone;
  final VoidCallback? onCheck;  // só em idle
}
```

O `showVersion` continua sendo parâmetro do `UpdateFooter` e vai para o
builder (seção 6.2).

### 3.4 Novidades: `WhatsNewView`

```dart
@immutable
class WhatsNewView {
  final String title;         // texts.whatsNewTitle(version)
  final String subtitle;
  final String version;
  final List<String> notes;
  final UpdateAction close;   // texts.gotIt → dismissWhatsNew
  factory WhatsNewView.from(WhatsNew w, UpdateTexts t, VoidCallback onClose);
}
```

### 3.5 Mapa: regra de hoje → onde vai morar

Todas estas regras saem dos widgets e vão para os `from(...)`. O
comportamento **não muda**.

| Regra (hoje em) | Vai para |
|---|---|
| subtítulo por `canPostpone` (`UpdateModal._build`) | `UpdateModalView.subtitle` / `required` |
| versão `"$version+$build"` (`UpdateModal._build`) | `current` / `next` |
| prioridade do status: instalando > `lastError` (com `failedStep`) > `switch (state)` (`_Status`) | `UpdateModalView.status` |
| ícone e cor dos avisos por `WarningLevel` (`_ReleaseNotes`) | `UpdateReleaseNotesView.warnings` (tom + `UpdateIconKind`) |
| filtrar `KitBlockerCodes.criterion` dos bloqueios do motor; "Estou ciente" quando algum não bloqueia (`_Blockers`) | `UpdateChecklistView` |
| texto `label: message` só quando reprovado; ícone e tom por `CriterionStatus`; correção só se `result.blocks`; rótulo `texts.running` e `loading` enquanto corrige (`_CriterionRow`) | `UpdateCriterionView` (`line` + `fix`) |
| botão principal: nenhum se ocupado; "Tentar de novo" com erro; "Baixar" desabilitado com rede limitada ou disco cheio bloqueando; "Atualizar agora" desabilitado se bloqueado ou faltando ciência (`_Actions`) | `UpdateModalView.primary` |
| secundário: só se `canPostpone` e não ocupado; "Fechar" quando em dia, senão "Atualizar depois" (`_Actions`) | `UpdateModalView.secondary` |
| texto da contagem regressiva | `UpdateModalView.countdown` |
| rodapé: desligado → só versão; `hasUpdate` → botão com rótulo por estado, pulsa se `!modalOpen`; senão verificação manual (`UpdateFooter`, `_ManualCheck`) | `UpdateFooterView` |
| prioridade modal > "Novidades" (`UpdateOverlay`) | continua no `UpdateOverlay` (não é visual) |

**Pronto quando:** os widgets padrão só leem visões (nenhum `controller.` ou
`state is` dentro de widget padrão, exceto o `ListenableBuilder`), e o
`update_ui_test.dart` atual passa sem alteração.

## 4. Etapa 2: tokens sem depender do tema nativo

O `UpdateStyle` ganha campos **opcionais**. Quando um campo é `null`, vale o
mesmo valor de hoje, lido do `Theme`. Os campos atuais continuam iguais.

```dart
class UpdateStyle {
  // já existentes: accent, success, warning, danger, barrier, radius, maxWidth

  // textos (null = textTheme equivalente de hoje)
  final TextStyle? titleStyle;         // headlineSmall
  final TextStyle? subtitleStyle;      // bodyMedium
  final TextStyle? sectionStyle;       // titleSmall (Notas, Avisos, Antes de atualizar)
  final TextStyle? bodyStyle;          // bodyMedium (notas, linhas, status)
  final TextStyle? captionStyle;       // bodySmall + hintColor (rótulo de versão, aviso de reinício)
  final TextStyle? versionValueStyle;  // titleMedium
  final TextStyle? countdownStyle;     // titleSmall + warning
  final TextStyle? buttonTextStyle;    // texto dos botões do modal
  final TextStyle? footerVersionStyle; // "Versão X" no rodapé
  final TextStyle? footerButtonStyle;  // labelLarge bold onAccent
  final TextStyle? footerLinkStyle;    // bodySmall: "Verificar atualização" e o resultado (cor = tom)

  // cores (null = colorScheme/hintColor de hoje)
  final Color? surface;        // fundo do modal
  final Color? border;         // borda do modal
  final Color? panel;          // fundo do "Antes de atualizar"
  final Color? onAccent;       // texto/ícone sobre o accent
  final Color? muted;          // hint

  // medidas
  final EdgeInsets padding;        // 32
  final double gap;                // 20 (entre blocos do modal)
  final double buttonHeight;       // 48
  final double maxHeight;          // 720
  final double footerButtonRadius; // 24

  // ícones e animação
  final UpdateIcons icons;                  // const UpdateIcons() = ícones de hoje
  final Duration pulseDuration;             // 750 ms
  final double pulseScale;                  // 0.06

  UpdateStyle copyWith({...});

  // == e hashCode por valor: o estilo costuma ser montado a cada build (ex.:
  // a partir de uma ThemeExtension), e o UpdateScope.updateShouldNotify
  // compara o estilo; sem isso, notificaria sempre.
  @override bool operator ==(Object other);
  @override int get hashCode;
}

/// Um ícone por `UpdateIconKind`, mais os ícones fixos (novidades, botão do
/// rodapé, atualizar).
class UpdateIcons {
  final IconData pass, fail, acknowledge, blocked, info, warning, check,
      error, downloaded, whatsNew, footerUpdate, refresh;
  const UpdateIcons({...defaults de hoje...});
  IconData of(UpdateIconKind kind);
}
```

Para não espalhar `?? Theme.of(context)...` pelos widgets, cada widget padrão
lê de um único objeto resolvido: `UpdateStyle.resolve(BuildContext) →
ResolvedUpdateStyle` (todos os campos não nulos).

**Widgets do Material que leem o tema sozinhos.** `FilledButton`,
`OutlinedButton`, `Checkbox` e `CircularProgressIndicator` buscam cores no
`Theme` por conta própria. Para os tokens valerem, os widgets padrão passam
as cores explicitamente: botões e spinners com `accent`/`onAccent`, caixa de
marcar com `accent`, e o contorno do secundário com `border` **só quando o
projeto informa** `border` (sem ele, o contorno padrão do `OutlinedButton`,
como hoje). Consequência
aceita: em quem **já** define `accent` diferente do `colorScheme.primary`, o
spinner, o texto do botão secundário e a caixa de marcar passam a seguir o
`accent` (hoje seguem o `primary`). Com `accent: null`, nada muda. Essa é a
única exceção ao "visual idêntico" da seção 8 e entra no CHANGELOG.

**Pronto quando:** um projeto consegue deixar o modal inteiro no estilo dele
**só com tokens**, sem tocar no `ThemeData`, e nenhum widget padrão lê
`Theme.of(context)` diretamente (só o `resolve`).

## 5. Etapa 3: peças substituíveis (nível 2)

Arquivo novo: `lib/src/ui/components.dart`.

```dart
/// Recebe os dados da peça e o widget padrão já montado: dá para substituir
/// (ignorar `fallback`) ou embrulhar (ex.: Tooltip(child: fallback)).
typedef UpdatePartBuilder<T> = Widget Function(
    BuildContext context, T data, Widget fallback);

@immutable
class UpdateComponents {
  // rodapé
  final UpdatePartBuilder<String>? footerVersion;
  final UpdatePartBuilder<UpdateFooterAvailable>? footerUpdateButton;
  final UpdatePartBuilder<UpdateFooterManualCheck>? footerManualCheck;

  // modal e "Novidades"
  final UpdatePartBuilder<UpdateFrameData>? frame;       // moldura (barreira fica com o kit)
  final UpdatePartBuilder<UpdateModalView>? header;      // título + subtítulo
  final UpdatePartBuilder<(UpdateVersionView, UpdateVersionView)>? versions;
  final UpdatePartBuilder<UpdateReleaseNotesView>? releaseNotes;
  final UpdatePartBuilder<UpdateStatusView>? status;
  final UpdatePartBuilder<UpdateChecklistView>? checklist;
  final UpdatePartBuilder<UpdateCriterionView>? criterion;
  final UpdatePartBuilder<UpdateAcknowledgeView>? acknowledge;
  final UpdatePartBuilder<String>? countdown;
  final UpdatePartBuilder<String>? restartNotice;
  final UpdatePartBuilder<(UpdateAction?, UpdateAction?)>? actions;
  final UpdatePartBuilder<UpdateAction>? button;         // primário e secundário
  final UpdatePartBuilder<UpdateLineView>? line;
  final UpdatePartBuilder<WhatsNewView>? whatsNewHeader;

  const UpdateComponents({...todos opcionais...});
}

@immutable
class UpdateFrameData {
  final List<Widget> children;   // os blocos já montados
  final bool isWhatsNew;
}
```

Peças exportadas para quem monta o próprio botão do rodapé e quer manter o
efeito:

- `UpdatePulse({required bool active, required Widget child, Color? glow,
  BorderRadius? borderRadius})`: o pulso de hoje (escala e brilho), lendo
  `pulseDuration` e `pulseScale` do estilo. `glow` nulo = `accent`;
  `borderRadius` nulo = `footerButtonRadius` (forma do brilho). Funciona
  também sem `UpdateScope` acima (usa o estilo padrão).

O `UpdateOverlay` e o `UpdateScope` ganham `components:` já neste passo (o
nível 3 da seção 6 acrescenta os builders). A barreira do modal usa
`dismissible: false`: antes, um clique nela chamava `Navigator.maybePop` e
podia fechar a tela de baixo.

Os widgets padrão chamam a peça assim:

```dart
final c = UpdateScope.of(context).components;
final fallback = _DefaultButton(action);
return c.button?.call(context, action, fallback) ?? fallback;
```

**Pronto quando:** cada peça da tabela é usada em todos os lugares em que
aparece (ex.: `button` vale para Baixar, Atualizar, Depois, Tentar de novo,
Entendi e a correção dos critérios), e as `Key`s de hoje (`update-footer-*`)
continuam no **padrão**.

## 6. Etapa 4: do zero (nível 3)

### 6.1 `UpdateOverlay` / `UpdateScope`

```dart
UpdateOverlay(
  controller: appUpdate,
  texts: appUpdateTexts,
  style: appUpdateStyle(context),        // nível 1 (função: pode ler o tema)
  components: appUpdateComponents,       // nível 2 (novo)
  modalBuilder: buildUpdateModal,        // nível 3 (novo)
  whatsNewBuilder: buildWhatsNew,        // nível 3 (novo)
  footerBuilder: buildUpdateFooter,      // nível 3 (novo): vale para todo UpdateFooter
  child: child,
)

typedef UpdateModalBuilder = Widget Function(BuildContext, UpdateModalView);
typedef WhatsNewBuilder = Widget Function(BuildContext, WhatsNewView);
typedef UpdateFooterBuilder = Widget Function(
    BuildContext, UpdateFooterView, {required bool showVersion});
```

- O `UpdateScope` carrega `components`, `modalBuilder`, `whatsNewBuilder` e
  `footerBuilder`, e o `updateShouldNotify` os compara.
- O kit **continua** cuidando de quando abrir, da prioridade (modal antes do
  "Novidades"), do `ListenableBuilder`, da barreira (`ModalBarrier` com
  `style.barrier`, **não** fecha com clique, porque o modal pode ser
  obrigatório) e do `Material(type: transparency)`. O builder devolve só o
  conteúdo acima da barreira, e a posição é dele.
- O builder recebe uma visão **nova a cada notificação** do controlador.

### 6.2 `UpdateFooter`

```dart
const UpdateFooter({super.key, this.showVersion = true, this.builder});
final UpdateFooterBuilder? builder;   // sobrepõe o footerBuilder do scope
```

Isso permite ter dois rodapés diferentes (ex.: barra inferior e menu
lateral).

### 6.3 Padrão público, para misturar

Exportar os widgets padrão como públicos, recebendo a visão:

- `DefaultUpdateModal(view)`, `DefaultWhatsNew(view)`,
  `DefaultUpdateFooter(view, showVersion:)`.

Assim, um `modalBuilder` pode devolver
`Column([MeuCabecalho(), DefaultUpdateModal(view)])` ou só embrulhar o
padrão.

`DefaultUpdateModal` e `DefaultWhatsNew` são **só o conteúdo** (o cartão
centralizado, com a peça `frame`): a barreira fica no `UpdateModal`/
`WhatsNewModal`, em volta tanto do padrão quanto do builder. Assim, embrulhar
o padrão num builder nunca dá barreira dupla. Os três `Default*` precisam de
um `UpdateScope` acima (estilo e peças), o que o `UpdateOverlay` já garante. `UpdateModal` e `WhatsNewModal` continuam existindo (compatibilidade)
e passam a decidir entre builder e `Default*`.

**Pronto quando:** um app consegue desenhar modal, rodapé e novidades sem
nenhum widget do kit, a não ser `UpdateOverlay` e `UpdateFooter`, e sem
reimplementar nenhuma regra da tabela 3.5.

## 7. Etapa 5: geração pelo `ship`

### 7.1 `ship.yaml`

```yaml
updater:
  state: provider
  dir: lib/app_update
  ui: default        # novo: default | components | custom
```

| `ui` | Gera em `update_ui.dart` | Liga no `app_update.dart` |
|---|---|---|
| `default` (padrão) | `appUpdateStyle` com **todos** os tokens listados e comentados | `style:` |
| `components` | `appUpdateStyle` + `appUpdateComponents` com **cada** peça em esqueleto comentado, devolvendo `fallback` | `style:`, `components:` |
| `custom` | `appUpdateStyle` + `buildUpdateModal`, `buildWhatsNew`, `buildUpdateFooter` **completos e funcionando**, feitos só com widgets básicos do Flutter sobre as visões | `style:`, `modalBuilder:`, `whatsNewBuilder:`, `footerBuilder:` |

Em todos os modos, `appUpdateStyle` é uma **função**
`UpdateStyle appUpdateStyle(BuildContext context)`, e o `app_update.dart`
liga `style: appUpdateStyle(context)` dentro do `appUpdateBuilder` (que já
recebe o `context` do `MaterialApp.builder`). Assim o projeto pode ler a
`ThemeExtension` dele sem mudar a assinatura depois.

Um valor desconhecido dá erro de validação do `ship.yaml`, com a lista de
valores (o mesmo padrão de `state`).

### 7.2 Arquivo `update_ui.dart`

- Fica em `<updater.dir>/update_ui.dart`.
- É **do projeto**: criado uma vez, nunca sobrescrito, nem com `--force` (igual
  ao `criterios.dart`, via `w.createOnly`).
- A primeira linha marca o modo: `// ship:ui=<modo>`.
- O cabeçalho explica os três níveis e aponta para este documento.
- O modelo `custom` reproduz o visual padrão com marcas `// TROQUE:` nos
  pontos em que o projeto põe os próprios widgets (texto, botão, card,
  barra de progresso, ícone). Os `switch` sobre `UpdateStatusView` e
  `UpdateFooterAction` são exaustivos, sem `default`, para que um status novo
  do kit gere erro de compilação no projeto.
- O modelo `components` traz, para cada peça, um exemplo comentado do tipo
  `(context, data, fallback) => fallback`.

### 7.3 `app_update.dart` (gerado)

O `updaterCoreTemplate` ganha o marcador `@@ui_overlay_args@@`, preenchido
conforme o modo, o `style: appUpdateStyle(context),` (todos os modos) e o
`import 'update_ui.dart';`. O resto não muda.

O exemplo usa `_` e não `.` no nome (`update_ui_custom_exemplo.dart`): o
lint `file_names`, ligado por padrão nos projetos Flutter, recusa ponto no
nome de arquivo Dart, e o exemplo fica dentro de `lib/`.

### 7.4 Mudança de modo

Se `update_ui.dart` já existe com outro `// ship:ui=`:

- o arquivo do projeto **não** é tocado;
- o ship grava `update_ui_<modo>_exemplo.dart` ao lado e avisa: "copie o que
  quiser para update_ui.dart e apague o exemplo";
- o `app_update.dart` só é regravado se não foi editado (regra atual), e o
  aviso diz quais símbolos `update_ui.dart` precisa ter.

### 7.5 `ship doctor`

- Avisa se `update_ui.dart` não existe e `add updater` já foi rodado.
- Avisa se `// ship:ui=` difere de `updater.ui`.
- Avisa se sobrou `update_ui_*_exemplo.dart`.

### 7.6 Saída do `add updater`

A mensagem final (o modelo com `const UpdateFooter()`) ganha uma linha:
`// aparência e widgets próprios: @@ui_file@@ (modo @@ui@@)`.

## 8. Compatibilidade

- **Nada quebra para quem já usa:** construtores e nomes atuais continuam
  iguais, todos os campos novos são opcionais, e `ui` ausente vale `default`.
- `UpdateStyle` continua `const`.
- Visual padrão idêntico ao de hoje (mesmos valores padrão dos tokens).
- `Key`s atuais preservadas nos widgets padrão.
- Versão **0.2.0**. Ação nos projetos: **nenhuma** (opcional: rodar
  `ship add updater` para ganhar o `update_ui.dart`).

## 9. Testes

### 9.1 `desktop_updater_flutter`

| Teste | O que prova |
|---|---|
| `views_test.dart` (novo, sem widgets) | cada linha da tabela 3.5: botão principal por estado; Baixar desabilitado com rede limitada ou disco cheio; Atualizar desabilitado sem ciência; secundário some quando é obrigatório; prioridade do status; texto do critério; correção só quando bloqueia; rodapé desligado, disponível (rótulo por estado, `pulsing`) e manual |
| `update_ui_test.dart` (atual) | passa **sem alteração** (o padrão não mudou) |
| tokens | `UpdateStyle(titleStyle: X)` aparece no título; sem token, igual a hoje |
| peças | cada builder de `UpdateComponents` é chamado com os dados certos; `fallback` devolvido = padrão; `button` vale para todos os botões |
| nível 3 | `modalBuilder` substitui o modal; barreira continua e não fecha com clique; modal tem prioridade sobre `whatsNewBuilder`; `UpdateFooter(builder:)` vence o `footerBuilder` do scope |
| `UpdatePulse` | anima só com `active: true` |

### 9.2 `ship`

| Teste | O que prova |
|---|---|
| config | `updater.ui` aceita os três valores, rejeita outros, ausente = `default` |
| geração | cada modo gera `update_ui.dart` com `// ship:ui=` e o `app_update.dart` com os argumentos certos |
| compila | os três modelos (e o exemplo) passam no `flutter analyze` com `flutter_lints`, num projeto Flutter temporário que usa o `desktop_updater_flutter` do repositório (`update_ui_compile_test.dart`, tag `flutter`, pulado sem o Flutter no PATH; usa `pub get --offline`) |
| não sobrescreve | `add updater --force` não muda `update_ui.dart` editado |
| troca de modo | gera `update_ui_<modo>_exemplo.dart` e avisa |
| doctor | os três avisos da 7.5 |

## 10. Ordem de implementação

Cada passo é um commit e deixa os testes passando.

1. **Visões** (`views.dart`) + `views_test.dart`.
2. **Widgets padrão sobre as visões**, sem mudar o visual. O
   `update_ui_test.dart` atual tem que passar sem alteração.
3. **Tokens** (`UpdateStyle` novo, `UpdateIcons`, `resolve`) + testes.
4. **`UpdateComponents`** + `UpdatePulse` + testes.
5. **Nível 3** (builders no `UpdateOverlay`/`UpdateScope`/`UpdateFooter`,
   `Default*` públicos) + testes.
6. **`ship`**: `updater.ui`, modelos `update_ui.dart` (os três), marcador no
   `app_update.dart`, troca de modo, `doctor` + testes.
7. **Documentos** (seção 11) e CHANGELOG 0.2.0.
8. Tirar o aviso "Status: especificação" do topo deste documento e trocar por
   um guia de uso (seção 12 como ponto de partida).

## 11. Outros documentos a atualizar (no passo 7)

| Documento | O que mudar |
|---|---|
| [05-integrar-no-app.md](05-integrar-no-app.md) §5 "Aparência" | resumo dos três níveis, exemplo curto de cada um, link para este doc. Tirar "Segue o `Theme` do app" como única opção |
| [03-ship-yaml.md](03-ship-yaml.md) | linha `ui` na tabela de `updater` e no exemplo completo |
| [08-referencia-arquivos.md](08-referencia-arquivos.md) | linha de `lib/app_update/update_ui.dart` ("criado uma vez, **do projeto**") e de `update_ui_<modo>_exemplo.dart` |
| [11-referencia-cli.md](11-referencia-cli.md) | `add updater`: o que gera por modo e a troca de modo; `doctor`: avisos novos |
| [09-problemas.md](09-problemas.md) | "mudei `updater.ui` e nada mudou" (arquivo do projeto não é sobrescrito); "erro de compilação no `switch` depois de atualizar o kit" (status novo: tratar o caso) |
| [10-manter-o-kit.md](10-manter-o-kit.md) | regra: regra nova de interface entra na visão, nunca no widget; peça nova entra em `UpdateComponents` e nos três modelos |
| [00-visao-geral.md](00-visao-geral.md) | mencionar a interface personalizável |
| `README.md` | tabela "O que vem no kit" (`desktop_updater_flutter`: "interface pronta **ou** a sua") e a linha do doc 13 na tabela de documentação |
| `packages/desktop_updater_flutter/README.md` | seção curta de personalização com link para este doc |
| `CHANGELOG.md` | 0.2.0: visões, tokens, `UpdateComponents`, builders do nível 3, `updater.ui`, `update_ui.dart`. "Ação nos projetos: nenhuma" |

## 12. Exemplos de uso (base para o guia final)

### Projeto com tema próprio, só tokens (nível 1)

```dart
UpdateStyle appUpdateStyle(BuildContext context) {
  final t = Theme.of(context).extension<MeuTema>()!;
  return UpdateStyle(
    accent: t.primaria,
    surface: t.fundo,
    titleStyle: meuTextStyle(tamanho: 20, peso: 'bold', cor: t.texto),
    bodyStyle: meuTextStyle(tamanho: 14, cor: t.texto),
    captionStyle: meuTextStyle(tamanho: 12, cor: t.dica),
    footerVersionStyle: meuTextStyle(tamanho: 12, cor: t.dica),
  );
}
```

(O `appUpdateBuilder` gerado chama `appUpdateStyle(context)` dentro do
builder do `MaterialApp`, então o `context` já enxerga o tema do app.)

### Widgets do projeto em pontos pontuais (nível 2)

```dart
final appUpdateComponents = UpdateComponents(
  footerVersion: (context, text, _) => MeuTexto(text, tamanho: 12),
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

### Modal do zero (nível 3)

```dart
Widget buildUpdateModal(BuildContext context, UpdateModalView v) {
  return Center(
    child: MeuCard(children: [
      MeuTitulo(v.title),
      MeuTexto(v.subtitle),
      if (v.current != null) MinhasVersoes(v.current!, v.next!),
      // Exaustivo e sem caso genérico: status novo do kit = erro de
      // compilação aqui, em vez de sumir calado.
      switch (v.status) {
        UpdateStatusChecking(:final text) ||
        UpdateStatusInstalling(:final text) =>
          MeuCarregando(legenda: text),
        UpdateStatusDownloading(:final fraction, :final text) =>
          MinhaBarra(valor: fraction, legenda: text),
        UpdateStatusUpToDate(:final text) ||
        UpdateStatusReady(:final text) =>
          MeuAlerta.sucesso(text),
        UpdateStatusError(:final text) => MeuAlerta.erro(text),
        UpdateStatusNone() => const SizedBox.shrink(),
      },
      if (v.checklist case final c?) MeuChecklist(c),
      if (v.primary case final a?) MeuBotao.de(a),
      if (v.secondary case final a?) MeuBotao.de(a),
    ]),
  );
}
```
