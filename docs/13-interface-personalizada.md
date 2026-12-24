# 13. Interface personalizada

O modal de atualização, o rodapé ("Verificar atualização" / "Atualização
disponível") e o "Novidades" podem usar o **visual do kit** ou o do **seu
sistema de design**: os seus textos, as suas cores, os seus botões e cartões.

O kit continua decidindo **o quê** mostrar e **quando**: abrir o modal,
qual botão aparece, se ele está habilitado, qual status, qual texto. Você só
cuida do visual. Assim, a sua interface nunca fica fora de sincronia com as
regras do kit (critérios de aceite, urgência, bloqueios do aparelho).

## 1. Três níveis

| `updater.ui` | Nível | Você faz | O kit faz |
|---|---|---|---|
| `default` | **Tokens** | ajusta textos, cores, medidas e ícones (`UpdateStyle`) | desenha tudo |
| `components` | **Peças** | troca peças pontuais por widgets seus (`UpdateComponents`): botão, linha, moldura, rodapé... | desenha o resto e entrega os dados de cada peça |
| `custom` | **Do zero** | desenha o modal, o "Novidades" e o ponto de acesso inteiros | entrega tudo decidido numa **visão** |

**Ponto de acesso (`UpdateAccess`).** É onde o usuário vê a versão,
verifica e abre o modal. Não tem lugar fixo: coloque quantos quiser. Sem
`custom`, escolha um preset: `UpdateAccess()` (rodapé), `.icon()` (AppBar),
`.tile()` (menu, configurações) ou `.banner()` (faixa no topo, só com versão
nova); detalhes em [05](05-integrar-no-app.md#1-o-mínimo-3-linhas). No
`custom` (e com `builder` em qualquer nível), o kit só entrega a visão
(`UpdateAccessView`) e o desenho é todo seu: botão, ícone, item de menu.
Até a 0.5.x o nome era `UpdateFooter` (`footerBuilder`, `UpdateFooterView`,
`buildUpdateFooter`): todos continuam funcionando como apelidos.

Os níveis se combinam. Por exemplo: o modal do zero, o rodapé padrão e o
botão do seu sistema de design em todo lugar.

Quando duas configurações valem para a mesma parte, vence a mais específica:

1. `builder` passado na própria instância (`UpdateAccess(builder: ...)`);
2. builder do nível 3 no `UpdateOverlay` (`modalBuilder`, `whatsNewBuilder`,
   `accessBuilder`; este só para `UpdateAccess()`, não para os presets);
3. peça do nível 2 (`UpdateComponents`);
4. widget padrão, com os tokens do `UpdateStyle`.

## 2. Começar

Escolha o nível no `ship.yaml` e rode o `add updater`:

```yaml
updater:
  state: provider
  dir: lib/app_update
  ui: components        # default | components | custom
```

```powershell
dart run ship:ship add updater
```

O ship cria `lib/app_update/update_ui.dart` com o modelo do nível:

| Modo | O `update_ui.dart` traz | O `app_update.dart` liga |
|---|---|---|
| `default` | `appUpdateStyle(context)` com todos os tokens, comentados | `style:` |
| `components` | o estilo + `appUpdateComponents` com cada peça em exemplo comentado | `style:`, `components:` |
| `custom` | `appUpdateStyle` só com a `barrier` + `buildUpdateModal`, `buildWhatsNew` e `buildUpdateAccess` completos, com a aparência toda no arquivo (cores e textos do `Theme`, ícones, tons, medidas e pulsar próprios), reproduzindo o padrão, com marcas `// TROQUE:` ([seção 5](#o-que-é-do-kit-e-o-que-é-do-projeto-no-custom)) | `style:`, `modalBuilder:`, `whatsNewBuilder:`, `accessBuilder:` |

O `update_ui.dart` é **seu**: o ship cria uma vez e nunca sobrescreve. A
primeira linha (`// ship:ui=<modo>`) diz o modo. O
`ship doctor` avisa se ela não bater com o `ship.yaml`.

O `appUpdateStyle` recebe o `context` do `MaterialApp.builder`, então
enxerga o tema do app (inclusive uma `ThemeExtension` sua).

No modelo, os nomes no código são em inglês e os comentários em português.
Os comentários apontam para esta doc no GitHub, na tag do `kit.ref`.

### Mudar de nível depois

1. Troque `updater.ui` e rode `dart run ship:ship add updater`.
2. O seu `update_ui.dart` **não** é tocado. O modelo novo é gravado ao lado,
   em `update_ui_<modo>_example.dart`, e o aviso lista o que o
   `update_ui.dart` precisa ter para o `app_update.dart` do modo novo
   compilar.
3. Copie do exemplo o que quiser, troque a primeira linha para
   `// ship:ui=<modo>` e apague o exemplo (o `doctor` avisa enquanto ele
   existir).

O `app_update.dart` é **gerado**: o `add updater` o substitui sempre, já com
os argumentos do modo novo. Não o edite: o que é seu fica em
`update_ui.dart`, `criteria.dart` e `settings.dart` (textos, aparelho e
armazenamento).

## 3. Nível 1: tokens

Todos os campos do `UpdateStyle` são opcionais. Sem valor, vale o do
`Theme` do app (coluna "Padrão").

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
    icons: const UpdateIcons(refresh: Icons.sync),
  );
}
```

### Cores

| Token | Padrão | Onde |
|---|---|---|
| `accent` | `colorScheme.primary` | botão principal, barra de progresso, spinners, caixa de marcar, botão do rodapé, ícone do "Novidades" |
| `onAccent` | `colorScheme.onPrimary` | texto e ícone sobre o `accent` |
| `success` | `#2E7D32` | em dia, baixado, critério aceito, notas do "Novidades" |
| `warning` | `#EF6C00` | avisos, critério que pede ciência, contagem regressiva |
| `danger` | `#C62828` | erro, motivo que bloqueia, critério recusado |
| `surface` | `colorScheme.surface` | fundo do modal |
| `border` | `dividerColor` | borda do modal; informado, também o contorno do botão secundário |
| `panel` | `colorScheme.surfaceContainerHighest` | fundo do "Antes de atualizar" |
| `muted` | `hintColor` | texto secundário, "Verificar atualização" |
| `barrier` | `#99000000` | fundo escuro atrás do modal |

### Textos

| Token | Padrão | Onde |
|---|---|---|
| `titleStyle` | `headlineSmall` | título do modal e do "Novidades" |
| `subtitleStyle` | `bodyMedium` | subtítulo |
| `sectionStyle` | `titleSmall` | "Notas da versão", "Avisos", "Antes de atualizar" |
| `bodyStyle` | `bodyMedium` | notas, linhas, status |
| `captionStyle` | `bodySmall` + `muted` | rótulo das versões, aviso de reinício |
| `versionValueStyle` | `titleMedium` | número das versões |
| `countdownStyle` | `titleSmall` + `warning` | contagem regressiva |
| `buttonTextStyle` | `labelLarge` | texto dos botões do modal (a cor vem do botão) |
| `footerVersionStyle` | `bodySmall` + `muted` | "Versão X+N" no rodapé |
| `footerButtonStyle` | `labelLarge` negrito + `onAccent` | botão "Atualização disponível" |
| `footerLinkStyle` | `bodySmall` | "Verificar atualização" e o resultado (a cor vem do tom) |

### Medidas, ícones e animação

| Token | Padrão |
|---|---|
| `radius` / `maxWidth` / `maxHeight` | `16` / `640` / `720` |
| `padding` (dentro do modal) | `EdgeInsets.all(32)` |
| `gap` (entre os blocos do modal) | `20` |
| `buttonHeight` | `48` |
| `footerButtonRadius` | `24` |
| `icons` | `const UpdateIcons()`: troque só os que quiser, ex.: `UpdateIcons(refresh: Icons.sync, footerUpdate: Icons.upgrade)` |
| `pulseDuration` / `pulseScale` | `750 ms` / `0.06` (o botão do rodapé cresce 6%) |

Os ícones do `UpdateIcons`: `pass`, `fail`, `acknowledge`, `blocked`,
`info`, `warning`, `check`, `error`, `downloaded` (as linhas), `whatsNew`,
`footerUpdate` e `refresh`.

**Tom → cor.** As linhas e o rodapé falam em tons (`UpdateTone`), e o estilo
diz a cor: `neutral` → `muted`, `info` → `accent`, `success`, `warning`,
`danger`.

**Montar a cada build é barato.** O `UpdateStyle` compara por valor
(`==`): montá-lo de novo a cada `build` só redesenha a interface se algo
mudou de verdade. Também há `copyWith`.

**Quem já define `accent`** diferente do `colorScheme.primary` vê o
spinner, o texto do botão secundário e a caixa "Estou ciente" seguirem o
`accent` desde a 0.2.0 (antes, seguiam o `primary`).

## 4. Nível 2: peças

Cada peça recebe `(context, dados, fallback)`. O `fallback` é o widget
padrão já montado: devolva-o (nada muda), embrulhe-o
(`Tooltip(message: '...', child: fallback)`) ou ignore-o e devolva o seu.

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

| Peça | Recebe | Onde |
|---|---|---|
| `button` | `UpdateAction` | **todo** botão: Baixar, Atualizar agora, Atualizar depois, Fechar, Tentar de novo, Entendi e a correção dos critérios |
| `line` | `UpdateLineView` | **toda** linha com ícone: avisos, critérios, motivos do aparelho, status (em dia, baixado, erro), notas do "Novidades" |
| `frame` | `UpdateFrameData` (`children`, `isWhatsNew`) | a moldura (cartão) do modal e do "Novidades" |
| `header` | `UpdateModalView` | título e subtítulo do modal |
| `versions` | `(UpdateVersionView, UpdateVersionView)` | versão atual e nova |
| `releaseNotes` | `UpdateReleaseNotesView` | notas e avisos da versão |
| `status` | `UpdateStatusView` | verificando, baixando, pronto, erro... |
| `checklist` | `UpdateChecklistView` | "Antes de atualizar" inteiro |
| `criterion` | `UpdateCriterionView` | um critério do checklist (linha + correção) |
| `acknowledge` | `UpdateAcknowledgeView` | a caixa "Estou ciente" |
| `countdown` | `String` | contagem regressiva |
| `restartNotice` | `String` | "O app vai reiniciar..." |
| `actions` | `(UpdateAction?, UpdateAction?)` | os botões do modal (principal, secundário) |
| `whatsNewHeader` | `WhatsNewView` | ícone, título e subtítulo do "Novidades" |
| `footerVersion` | `String` | "Versão X+N" no rodapé (também com a atualização desligada; formato em `UpdateTexts.versionFormat`) |
| `footerUpdateButton` | `UpdateAccessAvailable` | botão "Atualização disponível" |
| `footerManualCheck` | `UpdateAccessManualCheck` | "Verificar atualização" e o resultado |

**Peças dentro de peças.** O `fallback` de uma peça já usa as peças de
dentro. Se você substituir a de fora sem usar o `fallback`, as de dentro
deixam de aparecer:

- `checklist` contém `criterion`, `acknowledge`, `line` e `button`;
- `actions` contém `button`;
- `status` e `releaseNotes` contêm `line`;
- `frame` contém todos os blocos (eles chegam prontos em `data.children`).

**O pulso.** Quem monta o próprio botão do rodapé mantém o efeito com
`UpdatePulse(active: data.pulsing, child: ...)`. Opcionais: `glow` (cor do
brilho; padrão `accent`) e `borderRadius` (forma do brilho; padrão
`footerButtonRadius`). Ele lê `pulseDuration` e `pulseScale` do estilo.

**Keys.** Os widgets padrão do rodapé têm as `Key`s
`update-footer-check`, `update-footer-status` e `update-footer-available`
(úteis em testes de integração). Ao trocar a peça, a `Key` vai junto com o
padrão: ponha a sua, se precisar.

## 5. Nível 3: do zero

Cada builder recebe uma **visão** (seção 6) e devolve o widget inteiro.

```dart
Widget buildUpdateModal(BuildContext context, UpdateModalView v) {
  return Center(
    child: MeuCard(children: [
      MeuTitulo(v.title),
      MeuTexto(v.subtitle),
      if (v.current != null && v.next != null)
        MinhasVersoes(v.current!, v.next!),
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

| Builder | Tipo | Onde passar |
|---|---|---|
| modal | `Widget Function(BuildContext, UpdateModalView)` | `UpdateOverlay(modalBuilder:)` |
| "Novidades" | `Widget Function(BuildContext, WhatsNewView)` | `UpdateOverlay(whatsNewBuilder:)` |
| ponto de acesso | `Widget Function(BuildContext, UpdateAccessView, {required bool showVersion})` (`UpdateAccessBuilder`) | `UpdateOverlay(accessBuilder:)` para todo `UpdateAccess()`, ou `UpdateAccess(builder:)` só naquela instância |

**O que continua com o kit:** quando abrir, a prioridade (o modal antes do
"Novidades"), a escuta do controlador (o builder recebe uma visão nova a
cada mudança) e a **barreira** escura atrás do modal. Ela usa
`style.barrier` e **não fecha com clique**, porque o modal pode ser
obrigatório. O builder devolve só o que fica acima da barreira, e a posição
na tela é sua (ex.: `Center`).

**Dois pontos de acesso diferentes** (ex.: barra inferior e menu lateral):
`UpdateAccess(builder: meuAcessoLateral)` vence o `accessBuilder` do
`UpdateOverlay`. Exemplo de ícone na AppBar com o desenho do projeto:

```dart
UpdateAccess(
  showVersion: false,
  builder: (context, view, {required showVersion}) => switch (view.action) {
    UpdateAccessHidden() => const SizedBox.shrink(),
    UpdateAccessAvailable a => IconButton(
        tooltip: a.label,
        onPressed: a.onTap,
        icon: const Badge(child: Icon(Icons.system_update)),
      ),
    UpdateAccessManualCheck m => IconButton(
        tooltip: m.text,
        onPressed: m.onCheck,
        icon: const Icon(Icons.refresh),
      ),
  },
)
```

**Reaproveitar o padrão.** `DefaultUpdateModal(view)`,
`DefaultWhatsNew(view)` e `DefaultUpdateAccess(view, showVersion:)` são os
widgets do kit a partir da visão. Um builder pode só embrulhar o padrão ou
pôr algo em volta:

```dart
modalBuilder: (context, view) => Stack(children: [
  DefaultUpdateModal(view),
  const Positioned(top: 16, left: 16, child: MinhaMarca()),
]),
```

`DefaultUpdateModal` e `DefaultWhatsNew` são só o conteúdo (o cartão
centralizado, com a peça `frame`); a barreira é sempre do kit, então
embrulhar o padrão não dá barreira dupla. Os três `Default*` precisam de um
`UpdateScope` acima (estilo e peças), que o `UpdateOverlay` já cria.

**`switch` exaustivo.** `UpdateStatusView` e `UpdateAccessAction` são
classes seladas: trate cada caso, sem `_ =>` nem `default`. Se uma versão
nova do kit acrescentar um caso, o compilador aponta o que falta tratar (o
`CHANGELOG.md` diz qual).

### O que é do kit e o que é do projeto no `custom`

No `custom`, o kit decide **o que** mostrar e **quando**; a **aparência** é
toda do projeto. Assim, atualizar o kit não muda o visual de quem já gerou o
`update_ui.dart`.

| O quê | Fica com | Por quê |
|---|---|---|
| Barreira atrás do modal (não fecha com clique) | **kit** | impede contornar o modal obrigatório; é comportamento. A cor vem de `appUpdateStyle` (`barrier:`), escrita no próprio arquivo |
| Conteúdo das visões (versão formatada, linhas do checklist, textos, botões habilitados, `UpdateTone`, `UpdateIconKind`) | **kit** | é a regra da atualização; tom e tipo de ícone dizem *o que* a linha é, não *como* aparece |
| Quando cada coisa aparece (abrir, adiar, contagem, bloqueios) | **kit** | é o motivo de existir o kit |
| Ícones, cores de tom, textos, medidas | **projeto** | identidade visual do app |
| Pulsar do botão do rodapé | **projeto** | duração, escala e brilho são decisão de UI/UX |

O modelo `custom` (desde a 0.5.0) já segue essa divisão: lê cores e textos
do `Theme` do app (classe `_Look`), traz `_iconOf(UpdateIconKind)`,
`toneColor(UpdateTone)`, as medidas como constantes e um `_Pulse` próprio, e
o `appUpdateStyle` só define a `barrier`. Os valores reproduzem o visual
padrão do kit: troque os pontos marcados com `TROQUE:`.

Um `update_ui.dart` `custom` gerado antes (até a 0.4.0) continua
funcionando, mas pega do kit ícones (`s.icons`), cores de tom (`s.tone`),
pulsar (`UpdatePulse`) e o estilo resolvido (`.resolve(context)`), que podem
mudar ao atualizar o kit. O `ship doctor` avisa; para travar a aparência,
copie as partes do modelo novo (rode `ship add updater` num projeto de teste
com `ui: custom`, ou veja `packages/ship/lib/src/templates/update_ui.dart`).

Os modos `default` e `components` continuam herdando o visual do kit: é o
propósito deles.

## 6. Referência das visões

Classes imutáveis, sem widget, com os textos já traduzidos (de
`UpdateTexts`) e as ações já ligadas ao controlador.

### Peças básicas

| Classe | Campos |
|---|---|
| `UpdateAction` | `label`, `onTap` (`null` = desabilitado), `loading`, `primary` (principal ou secundário), `enabled` |
| `UpdateLineView` | `text`, `tone` (`UpdateTone`), `icon` (`UpdateIconKind`) |
| `UpdateVersionView` | `label` ("Versão atual"), `value` ("1.0.0+8") |

### Modal: `UpdateModalView`

| Campo | O que é |
|---|---|
| `title`, `subtitle` | o subtítulo muda quando não dá para adiar |
| `required` | não dá para adiar (`true` = sem botão secundário) |
| `current`, `next` | versões; `null` sem versão nova |
| `releaseNotes` | `UpdateReleaseNotesView`: notas e avisos da versão nova e o histórico das puladas (abaixo) |
| `status` | `UpdateStatusView` (abaixo) |
| `checklist` | `UpdateChecklistView` ou `null` sem bloqueios: `title`, `criteria`, `engine` (motivos do aparelho: bateria, disco, rede), `acknowledge` (`null` = não precisa) |
| `countdown` | texto pronto da contagem regressiva, ou `null` |
| `restartNotice` | aviso de que o app reinicia |
| `primary`, `secondary` | `UpdateAction?` |

Cada critério (`UpdateCriterionView`): `id`, `label`, `message`, `status`
(`CriterionStatus`), `line` (texto, tom e ícone prontos) e `fix` (botão de
correção; `null` quando não há correção ou o critério não bloqueia).

"Estou ciente" (`UpdateAcknowledgeView`): `text`, `value`, `onChanged`.

**Status** (`UpdateStatusView`, selada; todos têm `text`):

| Classe | Quando | Campos extras |
|---|---|---|
| `UpdateStatusChecking` | procurando versão nova | — |
| `UpdateStatusInstalling` | o instalador foi aberto (no Android, a confirmação do sistema) | — |
| `UpdateStatusUpToDate` | já está na última versão | — |
| `UpdateStatusDownloading` | baixando (`text` já tem a porcentagem) | `fraction` (0..1), `percent` |
| `UpdateStatusReady` | baixado e conferido | `attempt` (Android: `LaunchResult.canceled` ou `permissionRequired` da última tentativa; `null` no Windows). O modal padrão mostra o `text` em tom de aviso quando há tentativa |
| `UpdateStatusError` | falhou | `rejected` (assinatura/manifesto inválido), `failedStep` (etapa do projeto que falhou) |
| `UpdateStatusNone` | disponível: os botões dizem o resto (`text` vazio) | — |

### Notas e histórico de versões

`UpdateReleaseNotesView` (no `releaseNotes` do modal):

| Campo | O que é |
|---|---|
| `title`, `emptyText`, `warningsTitle` | textos prontos |
| `notes`, `warnings` | notas e avisos da **versão nova** (avisos com tom e ícone pelo nível) |
| `versions` | a versão nova primeiro, depois as que o usuário pulou, da mais nova para a mais antiga (`UpdateVersionNotesView`) |
| `previous` | só as puladas (`versions` sem a primeira); vazio quando não pulou nada |
| `previousTitle` | "Versões anteriores (N)"; `null` sem puladas |
| `changesSince` | "Mudanças desde a versão 1.0.0" (a instalada); `null` sem puladas |
| `urgencyNotice` | linha "Inclui uma correção crítica da versão 1.1.0" quando uma pulada elevou a urgência; `null` quando vale a da nova |

Cada versão (`UpdateVersionNotesView`): `version` (`X.Y.Z`), `title`
("Versão 1.1.0"), `notes`, `warnings`, `urgency`, `urgencyLabel` ("Crítica",
"Urgente"; `null` em `normal`), `tone` (`critical` → danger, `urgent` →
warning) e `isNew` (é a que será instalada).

O histórico é **só para ler**: o que se instala é sempre a versão nova. Por
isso, nos avisos das puladas o `check` vem com o ícone de `warning` (o
"Estou ciente" é só para o `check` da nova). As regras de quais versões
entram e da urgência estão em
[06](06-fazer-release.md#histórico-de-versões).

O padrão mostra as puladas num bloco recolhido que abre ao clicar. No
`custom`, o modelo gerado traz `_previousVersions(...)`, um `ExpansionTile`
que você troca à vontade. Outro jeito, num modal próprio:

```dart
if (notes.previous.isNotEmpty)
  TextButton(
    onPressed: () => showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(notes.changesSince ?? ''),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final v in notes.previous) ...[
              Text(v.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              for (final n in v.notes) Text('•  $n'),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
    ),
    child: Text(notes.previousTitle!),
  ),
```

Textos (trocáveis no `copyWith` do `UpdateTexts`): `versionNotesTitle`,
`previousVersionsTitle`, `changesSince`, `urgencyRaisedBy`, `urgencyLabel`.
São opcionais no construtor: quem monta `UpdateTexts(...)` à mão recebe o
padrão em português.

### Ponto de acesso: `UpdateAccessView`

`versionText` ("Versão 1.0.0+8": `texts.versionLabel` sobre
`texts.formatVersion`, o mesmo formato do modal), `version` e `build`
(separados, para montar o seu texto) e `action` (`UpdateAccessAction`,
selada):

| Classe | Quando | Campos |
|---|---|---|
| `UpdateAccessHidden` | atualização desligada (ex.: `flutter run` sem `--dart-define`): só a versão | — |
| `UpdateAccessAvailable` | há versão nova | `label` (muda durante o download e quando está pronto), `pulsing` (enquanto o modal está fechado), `percent`, `onTap` (abre o modal) |
| `UpdateAccessManualCheck` | sem versão nova | `check` (`ManualCheck`), `text`, `tone`, `onCheck` (só quando parado; `null` enquanto verifica ou mostra o resultado) |

### "Novidades": `WhatsNewView`

`title`, `subtitle`, `version`, `notes` (da versão instalada), `close`
(`UpdateAction` que fecha) e o histórico, como nas notas do modal:
`versions` (a instalada primeiro), `previous`, `previousTitle` e
`changesSince`. Aqui as versões trazem só as notas (`urgency` é `null`).

### O que a visão já decide

Estas regras ficam no kit e valem para qualquer nível. Não as repita no
seu widget:

| Regra | Campo |
|---|---|
| subtítulo e botão secundário somem quando não dá para adiar | `subtitle`, `required`, `secondary` |
| prioridade do status: instalando > erro (com a etapa) > estado do download | `status` |
| botão principal: nenhum enquanto instala; "Tentar de novo" com erro; "Baixar" desabilitado com rede limitada ou disco cheio; "Atualizar agora" desabilitado se algo bloqueia ou falta o "Estou ciente" | `primary` |
| secundário: "Fechar" quando em dia, senão "Atualizar depois" | `secondary` |
| texto do critério ("rótulo: motivo" só quando recusado), tom e ícone por resultado; correção só quando bloqueia, com "carregando" enquanto roda | `UpdateCriterionView` |
| motivos do aparelho sem repetir os critérios; "Estou ciente" quando algum motivo não bloqueia | `UpdateChecklistView` |
| ponto de acesso: desligado, versão nova (rótulo por estado, pulso) ou verificação manual | `UpdateAccessView` |
| histórico: quais versões foram puladas, ordem, aviso de urgência elevada, `check` das puladas só leitura | `UpdateReleaseNotesView`, `WhatsNewView` |

Os textos vêm do `UpdateTexts`, montado em `appUpdateTexts(context)` no
`settings.dart` ([doc 05](05-integrar-no-app.md#textos-e-tradução)):
para mudar uma palavra, mude o texto, não o widget.

## 7. Ver na tela: pré-visualização

Desde a 0.7.0, o `app_update.dart` traz o `appUpdatePreview()`: uma tela
com o modal, o "Novidades" e o ponto de acesso em cada estado, com a
aparência do seu app (o modo do `update_ui.dart`, o tema e os textos do
`settings.dart`) e dados de exemplo. Não precisa de servidor, chave nem
versão publicada, e funciona com hot reload: edite o `update_ui.dart`,
salve e veja.

Abra de um botão que só existe em debug, por exemplo no menu do app:

```dart
import 'package:flutter/foundation.dart';
// ...
if (kDebugMode)
  ListTile(
    title: const Text('Pré-visualizar a atualização'),
    onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => appUpdatePreview())),
  ),
```

Na tela:

| Controle | O que faz |
|---|---|
| Cenário | sem versão nova; verificando, já atualizado e falha (manual); disponível; com versões puladas; com avisos e "Estou ciente"; bloqueada por critério; obrigatória; baixando; pronta; instalando; etapa que falhou; erro no download; recusada pela verificação; "Novidades". No Android, também falta de permissão e instalação cancelada |
| Windows / Android | no Android, sem contagem regressiva, com "Permitir", "Instalação cancelada" e "Depois de instalar, abra o aplicativo de novo" |
| Modal aberto | fecha o modal para ver o ponto de acesso com versão nova (a faixa só aparece com ele fechado) |

Embaixo dos controles fica uma tela de exemplo com os quatro pontos de
acesso: `UpdateAccess.icon()` na barra, `UpdateAccess.tile()` no menu
lateral, `UpdateAccess.banner()` e o `UpdateAccess()` no rodapé.

Os botões funcionam como no app, sem baixar nem instalar nada: "Baixar"
passa para o download, "Lembrar mais tarde" fecha o modal, "Atualizar
agora" passa para instalando, a correção de um critério o aceita,
"Verificar atualização" passa por verificando e termina em já atualizado.

O checklist usa os **seus** critérios (`appUpdate.criteria`), com
resultados de exemplo: o primeiro recusado, o segundo pedindo "Estou
ciente", o resto aceito. A etapa que falhou usa o nome da sua primeira
etapa `beforeInstall`. As notas, os avisos e as versões puladas são
exemplos.

Por baixo há um `UpdatePreviewController` (subclasse do `UpdateController`
com os dados de exemplo) e a `UpdatePreviewPage`. Use-os direto se quiser
outra tela, ou um cenário fixo num teste:

```dart
final c = UpdatePreviewController(
    scenario: UpdatePreviewScenario.blocked,
    platform: UpdatePreviewPlatform.android);
await tester.pumpWidget(MaterialApp(
    home: Builder(
        builder: (context) => appUpdateOverlay(context, c, const Scaffold()))));
```

Em release, o `appUpdatePreview()` continua no código, mas só abre se você
chamar. Deixe o botão dentro de `if (kDebugMode)`.

## 8. Testar a sua interface

As visões têm construtores públicos: monte uma à mão e teste o seu widget
sem motor nem rede. O `UpdateScope` só precisa de um controlador, que pode
ser um `UpdateController()` nunca iniciado:

```dart
testWidgets('meu modal baixa', (tester) async {
  var baixou = false;
  final view = UpdateModalView(
    title: 'Atualização disponível',
    subtitle: 'Versão nova',
    required: false,
    status: const UpdateStatusDownloading('Baixando 40%',
        fraction: 0.4, percent: 40),
    restartNotice: 'O app reinicia',
    primary: UpdateAction(label: 'Baixar', onTap: () => baixou = true),
  );
  await tester.pumpWidget(MaterialApp(
    home: UpdateScope(
      controller: UpdateController(),
      texts: UpdateTexts.pt(appName: 'Demo'),
      child: Builder(builder: (context) => buildUpdateModal(context, view)),
    ),
  ));
  await tester.tap(find.text('Baixar'));
  expect(baixou, isTrue);
});
```

Para o fluxo completo (manifesto, download, critérios), use
`UpdateController.test(...)` com fakes, como em
`packages/desktop_updater_flutter/test/update_ui_test.dart` do kit.

## 9. Problemas comuns

Veja também [09-problemas.md](09-problemas.md).

| Sintoma | Causa | Solução |
|---|---|---|
| Mudei `updater.ui` e nada mudou | o `update_ui.dart` é seu e não é sobrescrito | copie do `update_ui_<modo>_example.dart` (seção 2) |
| `Undefined name 'buildUpdateModal'` (ou `appUpdateComponents`) | `app_update.dart` no modo novo, `update_ui.dart` no antigo | passe para o `update_ui.dart` o que o aviso do `add updater` listou |
| Uma mudança minha no `app_update.dart` sumiu | ele é gerado e o `add updater` o substitui | veja com `git diff` e leve para `update_ui.dart` (aparência) ou `settings.dart` (textos, aparelho, armazenamento) |
| Erro num `switch` depois de atualizar o kit | caso novo numa visão selada | trate o caso (o `CHANGELOG.md` diz qual) |
| Uma peça "sumiu" (ex.: a `criterion` não é chamada) | a peça de fora (`checklist`) foi substituída sem usar o `fallback` | use o `fallback` ou desenhe a de dentro você mesmo (seção 4) |
| `UpdateScope não encontrado` | `Default*` ou um builder usado fora do `UpdateOverlay` | use dentro do `MaterialApp.builder` (ou envolva num `UpdateScope`) |
| A cor de um texto não muda com o token | o seu `TextStyle` já traz cor própria, ou a cor vem do tom/botão | confira as tabelas da seção 3 (coluna "Onde") |
| `doctor`: `modo custom com aparência que ainda vem do kit` | `update_ui.dart` `custom` de até a 0.4.0 usa `s.icons`, `.tone(`, `UpdatePulse` ou `.resolve(context)` | traga do modelo novo os ícones, cores e o pulsar próprios ([seção 5](#o-que-é-do-kit-e-o-que-é-do-projeto-no-custom)); sem isso, funciona, mas o visual pode mudar ao atualizar o kit |
| Quero a versão sem o build (ou com outro formato) | o padrão é `1.0.0+8`, no modal e no rodapé | `UpdateTexts.copyWith(versionFormat: (v, _) => v)` ([doc 05](05-integrar-no-app.md#textos-e-tradução)) |
