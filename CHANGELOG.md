# Changelog

Formato: versão, data, o que mudou e **se exige ação nos projetos**.

## 0.7.0 — 2026-12-24

Validada no app de teste antes da tag ([10](docs/10-manter-o-kit.md#publicar-uma-versão-do-kit)):
a pré-visualização aberta pelo menu lateral (só debug), e o `prepare` e o
`check-notes` com o Android ligado.

- **Pré-visualização da interface:** o `app_update.dart` ganha o
  `appUpdatePreview()`, uma tela com o modal, o "Novidades" e o ponto de
  acesso em cada estado, com a aparência do app (os três modos), os
  critérios e etapas do projeto e dados de exemplo. Funciona com hot
  reload, sem servidor, chave ou versão publicada; tem os estados do
  Android (sem contagem, "Permitir", "Instalação cancelada"). No pacote:
  `UpdatePreviewPage`, `UpdatePreviewController` e
  `UpdatePreviewScenario` ([13 §7](docs/13-interface-personalizada.md#7-ver-na-tela-pré-visualização)).
- **`prepare`:** as notas novas sempre vêm com `platforms` preenchido com as
  plataformas habilitadas, logo depois do `urgency`: `["windows"]` ou
  `["windows", "android"]`. Para uma versão só de uma plataforma, basta
  apagar a outra da lista. Notas sem o campo continuam saindo para todas.
- **Aviso de plataforma de fora:** `check-notes` e `ci-check` avisam (sem
  recusar) quando `platforms` deixa de fora uma plataforma habilitada, como
  notas preparadas antes de ligar o Android. O `check-notes` mostra também
  "sai para: …".
- **`app_update.dart`:** a montagem do `UpdateOverlay` passou para o
  `appUpdateOverlay(context, controller, child)`; o `appUpdateBuilder`
  continua igual para o app.

**Ação nos projetos:** atualizar o `kit.ref` e rodar `ship add release` e
`ship add updater` (doc 10). Para usar a pré-visualização, um botão só em
debug que abra o `appUpdatePreview()`. Nada mais muda.

## 0.6.0 — 2026-12-23

Validada no app de teste antes da tag ([10](docs/10-manter-o-kit.md#publicar-uma-versão-do-kit)),
no Windows e num tablet Android (emulador):
- 0.0.10: instalar o `.apk` da release;
- 0.0.11: atualização com Permitir, cancelar e instalar;
- 0.0.12: crítica sem contagem, sem pedir a permissão de novo; sem
  internet; Windows 0.0.9 → 0.0.12;
- 0.0.13 a 0.0.15: um manifesto por plataforma e `platforms` (só Windows,
  só Android);
- 0.0.16 a 0.0.19: os presets do `UpdateAccess` em cada estado.

Achados e corrigidos na validação: a conferência do `apksigner` com o
formato novo do build-tools, e o botão "Atualização disponível" do
`UpdateAccess()` cobrindo a tela no `bottomNavigationBar`.

Atualização interna no Android. Plano e decisões:
[pendents/18](pendents/18-atualizacao-android.md); guia:
[docs/18-android.md](docs/18-android.md).

- **O app Android se atualiza pelo app.** O `.apk` sai na mesma release do
  `.exe`, com as mesmas notas e um manifesto próprio (`version-android.json`,
  chave `android` em `installers`). A instalação **não é silenciosa**: o app baixa e confere o `.apk` e
  abre a confirmação do Android (sessão do `PackageInstaller`). Na primeira
  vez, o modal pede a permissão "Instalar apps desconhecidos" (**Permitir**)
  e continua sozinho quando o usuário volta. Cancelar mantém o app aberto. A
  crítica bloqueia o app, sem contagem regressiva.
- **Motor:** `InstallerLauncher.run` devolve um `LaunchResult` (`started`,
  `installed`, `canceled`, `permissionRequired`). O padrão chama o `launch`
  de antes, então os launchers existentes continuam funcionando.
  `InstallerLauncher.requiresUserConfirmation` tira a contagem da crítica.
  `install()` devolve o resultado e só encerra o app com `started`.
  `UpdateReady.lastAttempt` guarda a tentativa cancelada ou sem permissão.
  `DeviceProbe.freeDiskBytesAsync` é opcional. Correção: uma checagem que
  termina durante a instalação não sobrescreve mais o estado.
- **`desktop_updater_flutter` vira plugin com código Android** (Kotlin, sem
  dependências), com `INTERNET` e `REQUEST_INSTALL_PACKAGES`. O Windows
  continua sem código nativo. Dependência nova: `path_provider` (pasta do kit
  no Android). Novos: `AndroidInstaller`, `AndroidInstallerLauncher`,
  `controller.allowInstall`, `recheckInstallPermission`, `installAttempt` e
  `installRequiresUserConfirmation`. `UpdateStatusReady.attempt` é novo, e
  `UpdateTexts` ganha `confirmInstall`, `installPermissionNeeded`,
  `allowInstall`, `installCanceled` e `reopenNotice`, todos opcionais, com
  padrão em português. **`beforeExit` não roda no Android.**
- **Ponto de acesso: `UpdateAccess`** (até a 0.5.x, `UpdateFooter`). Não tem
  lugar fixo, e ganhou presets: `UpdateAccess()` (o rodapé de sempre),
  `.icon()` (AppBar: ponto de aviso e anel de progresso), `.tile()` (menu,
  configurações: `ListTile` com o status) e `.banner()` (faixa no topo, só
  com versão nova). Novos nomes: `UpdateAccessView`, `UpdateAccessAction`
  (`UpdateAccessHidden`, `UpdateAccessAvailable`, `UpdateAccessManualCheck`),
  `UpdateAccessBuilder`, `DefaultUpdateAccess`, `UpdateOverlay(accessBuilder:)`
  e, no modelo `custom`, `buildUpdateAccess`. Os nomes antigos continuam
  funcionando como apelidos. Texto novo opcional: `UpdateTexts.openUpdate`
  ("Ver"), o botão do `.banner()`.
- **Correção:** o botão "Atualização disponível" do `UpdateAccess()` ocupava
  toda a altura disponível. Como `bottomNavigationBar` do `Scaffold`, cobria
  a tela inteira quando havia versão nova; agora tem só a altura do botão.
- **Um manifesto por plataforma:** o Windows continua no `version.json` e o
  Android lê o `version-android.json`. Cada um tem o histórico de notas só
  da sua plataforma.
- **Versão só para uma plataforma (raro):** `"platforms": ["windows"]` ou
  `["android"]` nas notas. Sem o campo, a versão sai para todas. A outra
  plataforma não é gerada e o manifesto dela é copiado da release anterior
  sem mudar nada, então os aparelhos dela continuam vendo a última versão
  que saiu para eles. `ci-check` exporta `windows`, `android` e
  `android_enabled`; `manifest` gera um manifesto por chamada.
- **`ship android-keygen`:** cria a chave de release do Android no
  computador de quem cuida das releases. Pede a senha sem mostrar, grava o
  `.jks` fora do projeto (nunca dentro de um repositório git nem por cima de
  outro), grava o `android/key.properties`, mostra a impressão SHA-256 e
  copia o `.jks` em base64 para o secret, limpando a área de transferência
  depois.
- **`ship`:**
  - `android.enabled` no `ship.yaml`;
  - `manifest --installer-android`;
  - `ci-check` exporta `android`/`apk` e recusa `versionCode` fixo;
  - `doctor` confere o Gradle (um só, chave de release com volta para
    debug), o `key.properties` apontando para uma chave que existe, o HTTP
    só no debug e chaves no git;
  - `add release` gera o workflow novo e a configuração de rede do ensaio;
  - `ship build apk` aceita o Gradle com volta para debug quando há
    `key.properties`.
- **Pipeline:** workflow reutilizável novo, `app-release.yml`, com 4 jobs:
  - `build` (Windows) e `build_android` (sem segredos);
  - `sign_android` (keystore, sem código do projeto);
  - `publish` (gera e assina um manifesto por plataforma).

  O `windows-release.yml` continua para quem só tem Windows.

**Ação nos projetos:**

- **Só Windows:** atualizar o `kit.ref` e rodar `ship add release` e
  `ship add updater`. Nada mais muda: o workflow continua o
  `windows-release.yml`.
- **Com Android:** seguir o [guia](docs/18-android.md):
  - chave de release;
  - Gradle com volta para debug;
  - `android.enabled: true`;
  - `add release` e `add updater`;
  - secrets `ANDROID_*` e a variável `ANDROID_CERT_SHA256`.

  A primeira versão com a chave de release exige reinstalar em cada
  aparelho.
- **Interface `custom`:** compila sem mudança. O `ship add updater`
  reconhece o `buildUpdateFooter` do `update_ui.dart` e continua ligando-o
  pelo `footerBuilder`. Para passar ao nome novo, renomeie para
  `buildUpdateAccess` (e, se quiser, os tipos `UpdateFooter*` para
  `UpdateAccess*`) e rode `ship add updater`. Para mostrar "Permitir" e
  "Instalação cancelada", veja [docs/18 §6](docs/18-android.md#6-no-código-do-projeto).
- **`UpdateFooter` no código:** nada muda. Para os nomes novos, troque por
  `UpdateAccess` (ou por um preset, como `UpdateAccess.icon()`).
- **Testes com `implements UpdateController`:** acrescentar os membros
  novos.

## 0.5.0 — 2026-12-11

Pendências encontradas ao usar o kit no AmorimPCP.

- **Nomes em inglês, sem quebrar projetos antigos.** O `add updater` gera
  `settings.dart`, `criteria.dart`, `acceptanceCriteria`, `stages`, a marca
  `// ship:new-criteria` e o exemplo `update_ui_<modo>_example.dart`. Os
  comentários continuam em português. O `app_update.dart` passa a ser gerado
  com **os nomes que o projeto tem**: os de até a 0.4.0 (`ajustes.dart`,
  `criterios.dart`, `criteriosDeAceite`, `etapas`) ou os renomeados à mão
  (lidos das declarações no arquivo de critérios). O `add criterion` aceita
  as duas marcas e, sem marca, insere antes do `];` da lista. O `doctor`
  avisa quando o `app_update.dart` não usa os nomes do projeto e informa
  quando há nomes antigos.
- **Links completos para a doc.** Os arquivos gerados e os modelos citam a
  doc do kit no GitHub, na tag do `kit.ref`, em vez de `docs/... do kit`.
- **Versão igual no modal e no rodapé.** O rodapé passa a mostrar
  `versão+build` (ex.: `Versão 1.0.0+8`), como o modal.
  `UpdateTexts.versionFormat` (novo, opcional) troca o formato nos dois;
  `UpdateFooterView` ganha `version` e `build`; o `copyWith` aceita
  `versionLabel` e `versionFormat`.
- **Modo `custom` com a aparência toda no projeto.** O modelo novo do
  `update_ui.dart` lê cores e textos do `Theme` do app e traz ícones
  (`_iconOf`), cores de tom, medidas e o pulsar (`_Pulse`) no próprio
  arquivo; do kit vêm só as visões e a barreira (`appUpdateStyle` só define
  `barrier`). O `doctor` avisa quando um `custom` ainda usa `s.icons`,
  `.tone(`, `UpdatePulse` ou `.resolve(context)`. Doc 13: "O que é do kit e
  o que é do projeto no `custom`".
- **Ensaio local mais curto.** `ship manifest --base-url
  http://127.0.0.1:<porta>` (só endereço local) monta a URL do ensaio, sem
  editar o JSON; `ship sign --key-file <arquivo>` lê a chave de teste do
  `.txt` do `keygen`; `--dart-define=UPDATE_REHEARSAL_VERSION=X.Y.Z+N` finge a
  versão instalada no ensaio pelo F5 (só com `UPDATE_REHEARSAL_URL` local).
- **Histórico de versões.** Quem pulou versões vê as notas delas no modal
  (bloco "Versões anteriores (N)", fechado) e no "Novidades". O que se
  instala é sempre a última versão. O `ship manifest` põe no `version.json`
  o campo opcional `history` (versões anteriores com tag `vX.Y.Z`, até
  `release.notes_history`, padrão 10; `0` desliga); nota antiga inválida só
  gera aviso, também no `ci-check`. No motor: `UpdateManifest.history`,
  `UpdateCandidate.skipped` e `urgencyRaisedBy`; a urgência passa a ser a
  **maior entre a nova e as puladas**; o `check` continua só o da versão
  nova. Na interface: `versions`, `previous`, `previousTitle`,
  `changesSince` e `urgencyNotice` (`UpdateVersionNotesView`), textos novos
  opcionais no `UpdateTexts` e `UpdateIcons.expand`. O modelo `custom` traz
  `_previousVersions(...)`. Docs 03, 06, 11, 13 e 15.

**Ação nos projetos:**
- Projetos com nomes de até a 0.4.0: nenhuma (continuam funcionando).
  Para passar aos novos, renomeie arquivos e símbolos e rode
  `ship add updater`.
- Quem editou o `app_update.dart` à mão para usar outros nomes (ex.:
  AmorimPCP): rode `ship add updater`; o arquivo gerado sai com os nomes do
  projeto e o `doctor` para de apontar edição à mão.
- Rodapé: quem não quer o build na versão usa
  `copyWith(versionFormat: (v, _) => v)` (vale para o modal também). Quem
  monta o `versionLabel` à mão não é afetado.
- `custom` gerado até a 0.4.0: o `doctor` passa a avisar da aparência que
  vem do kit; opcional trazer as partes do modelo novo.
- Histórico: nada obrigatório. O padrão já mostra; o `custom` existente
  continua sem histórico até usar `notes.previous` (doc 13). Para desligar:
  `release.notes_history: 0`. Atenção: uma versão `critical` agora também
  torna obrigatórias as próximas releases para quem ainda não a instalou.

Validada no app de teste antes da tag ([10](docs/10-manter-o-kit.md#publicar-uma-versão-do-kit)):
o kit novo num projeto com os nomes de até a 0.4.0 (`ajustes.dart`,
`criterios.dart`), o ensaio local pelo F5 (`UPDATE_REHEARSAL_URL` +
`UPDATE_REHEARSAL_VERSION`) e as releases Windows 0.0.7 a 0.0.9: um app com
o kit 0.4.0 atualizou para a 0.0.7 ignorando o `history`; da 0.0.7 direto
para a 0.0.9 (`normal`), pulando a 0.0.8 (`urgent`, com aviso `check`), a
atualização chegou urgente, com "Inclui uma correção urgente da versão
0.0.8", "Versões anteriores (1)" no modal e no "Novidades", e sem "Estou
ciente". Achado e corrigido na validação: imports do `app_update.dart` em
ordem alfabética também com os nomes antigos (lint `directives_ordering`).

## 0.4.0 — 2026-12-10

**Novo: `ship build`.** Build local de Android ou iOS, sem publicar. Ele
pergunta o tipo e o motivo da versão, roda o `flutter build` com a versão
nova e, só se a build der certo, sobe o `pubspec.yaml`, registra em
`docs/historico-versoes.md` e guarda o arquivo como
`release-project/<X.Y.Z+N>/<nome>-<X.Y.Z+N>.apk` (nome do pubspec ou
`--name`), com `.sha256`,
`NOTAS.md` e os símbolos de crash. Não precisa de `ship.yaml`. Recusa a
chave de debug do Android numa versão de entrega, e `ipa` fora do Mac. A tag
opcional é `android/<versão>`, que não dispara o workflow Windows. Guia:
[docs/17-build-mobile.md](docs/17-build-mobile.md).

**Ação nos projetos:** nenhuma. Quem usa o `tool/release.dart` do transfer
pode trocar por `ship build --history docs/historico/app.md` (mesmo formato
de histórico; ver docs/17, "Vindo do tool/release.dart").

- Num projeto que também publica para Windows, o `ship build` diz de que
  versão parte a próxima release Windows. Se a `vX.Y.Z` da build já foi
  publicada (build de teste, só o +N sobe), sugere o PATCH seguinte, e não
  a mesma versão.
- Testes: dois testes instáveis corrigidos (`desktop_updater`, reavaliação
  lenta durante o download; `ship`, `flutter` concorrente no Windows).

Validada no app de teste antes da tag ([10](docs/10-manter-o-kit.md#publicar-uma-versão-do-kit)):
`ship build` Android (recusa com a chave de debug, build de teste, entrega
assinada pela keystore, tag `android/` sem disparar o workflow Windows,
`ipa` recusado no Windows) e as releases Windows 0.0.4 a 0.0.6, incluindo
o prazo do `urgent` contando do primeiro aviso. Os adiamentos do `urgent`
("Lembrar mais tarde" até acabar o prazo) ficaram só nos testes
automáticos.

## 0.3.3 — 2026-12-09

Achados no teste de `urgent` no app de teste.

- **Prazo de adiar do `urgent`:** os 30 min passam a contar da **primeira
  vez que o modal aparece**, como a documentação já dizia, e não de quando
  o app acha a versão. Com o download demorado ou barrado (ex.: bateria
  abaixo de 30%), o prazo podia acabar antes de o usuário ver o aviso, e a
  atualização já aparecia sem "Lembrar mais tarde". `PostponeTracker`
  ganhou `pending` e `prompted`; `firstPromptAt` pode ser `null` (ainda não
  apareceu). O `state.json` antigo continua sendo lido.
- **Texto quando os adiamentos do `urgent` acabam:** novo
  `UpdateTexts.postponeExpiredSubtitle` ("O prazo para adiar terminou.
  Atualize agora."). Antes aparecia o texto do `critical` ("obrigatória
  para continuar utilizando o sistema"), mas o `urgent` não trava o app.

**Ação nos projetos (recomendada).** `kit.ref: v0.3.3` e o passo a passo de
[docs/10, "Atualizar um projeto"](docs/10-manter-o-kit.md#atualizar-um-projeto).
Quem monta o `UpdateTexts(...)` campo a campo no `ajustes.dart` (com as
próprias traduções) continua compilando, mas só mostra o texto novo se
acrescentar `postponeExpiredSubtitle`
([05](docs/05-integrar-no-app.md#textos-e-tradução)).

## 0.3.2 — 2026-12-09

Correções achadas no primeiro uso real do pipeline (app de teste, da
`v0.0.1` para a `v0.0.2`).

- **Pipeline:** o job `build` falhava às vezes no `flutter-action` com
  `unzip: command not found` (exit 127): nem toda imagem `windows-latest`
  traz o `unzip`. Novo passo "Garantir o unzip" antes do Flutter: usa o do
  Git ou instala pelo Chocolatey.
- **`ship keygen`** sem terminal de verdade (script, CI, entrada de `NUL`
  no Windows) quebrava com `StdinException` depois de gravar a chave. Agora
  não copia para a área de transferência nesse caso (a privada não fica
  lá sem ninguém limpar) e diz para copiar do arquivo.
- **Título da janela:** o `add release` troca o título padrão do
  `flutter create` (o nome do executável, ex.: `meu_app`) pelo `app.name`,
  no `window.Create` e no `FindWindowW` da instância única. Título que você
  mudou fica como está.

**Ação nos projetos (recomendada).** `kit.ref: v0.3.2` no `ship.yaml` e o
passo a passo de
[docs/10, "Atualizar um projeto"](docs/10-manter-o-kit.md#atualizar-um-projeto).
O `add release` prende o `release.yml` ao commit novo do kit (é ele que
traz a correção do `unzip`) e muda o título da janela se ainda for o
padrão: confira com `git diff windows/runner/main.cpp`.

## 0.3.1 — 2026-12-09

**Correção:** o `ship` não acusa mais "arquivo gerado editado à mão"
quando a única diferença é o fim de linha. Com `core.autocrlf=true` (o
padrão do Git no Windows) o checkout troca LF por CRLF, e o `doctor`
avisava `release.yml` e `app_update.dart` sem ninguém ter mexido; o
`add` os tratava como edição sua. Agora o hash dos gerados ignora CRLF/LF.
Registros do `.ship/generated.json` feitos até a 0.3.0 continuam valendo e
passam para o hash novo no próximo `add`.

**Ação nos projetos (não obrigatória).** Para usar: `kit.ref: v0.3.1` no
`ship.yaml` e o passo a passo de
[docs/10, "Atualizar um projeto"](docs/10-manter-o-kit.md#atualizar-um-projeto)
(o `add release` prende o `release.yml` ao commit novo do kit). Quem pôs
um `.gitattributes` com `eol=` para contornar o problema pode mantê-lo ou
tirá-lo.

## 0.3.0 — 2026-12-09

O kit chega ao projeto como biblioteca presa a uma tag, o workflow roda
preso ao commit dessa tag, e o `ship` trata cada arquivo por tipo: os
**gerados** são sempre substituídos, os **seus** nunca são tocados. Guia:
[docs/14-biblioteca-e-geracao.md](docs/14-biblioteca-e-geracao.md).

**Ação nos projetos (sim).** Siga o passo a passo de
[docs/10, "Atualizar um projeto"](docs/10-manter-o-kit.md#atualizar-um-projeto),
começando com tudo commitado. Em resumo:

1. `kit.ref: v0.3.0` no `ship.yaml` (quem ainda tem `v0.1.0`: essa tag
   nunca existiu).
2. `dart run ship:ship add release` (ainda o `ship` 0.2.0: só troca a tag
   no `pubspec.yaml`) e `flutter pub get`. Daqui em diante roda o 0.3.0.
3. `dart run ship:ship doctor`: aponta o que vale para o seu projeto
   (itens 5 a 7). O `--dry-run` dos dois `add` mostra o que será
   substituído.
4. `add release` (prende o workflow ao commit do kit no `pubspec.lock`),
   `add updater`, `flutter pub get`, `doctor`. O `app_update.dart` e o
   `setup.iss` que você editou **perdem a edição** (aviso no fim de cada
   `add`; o `git diff` mostra o que era).
5. Leve as edições para os arquivos novos, que são seus:
   - textos, bateria/rede, armazenamento: `lib/app_update/ajustes.dart`;
   - ícones, arquivos e registro do instalador: `installer/setup.extra.iss`.
6. No código do app, `appUpdateTexts.xxx` vira `appUpdateTexts(context).xxx`
   (os textos agora são uma função; o `doctor` lista arquivo e linha).
7. Projeto com os pacotes do kit **copiados** (`path:`): troque pela
   dependência git (os `add` regravam), apague a cópia e leve a
   personalização para os arquivos seus.
8. `flutter analyze`, `doctor` sem erros, commit. A próxima tag do app já
   usa o kit novo.

- `ship`:
  - **Gerados sempre substituídos:** `release.yml`, `setup.iss`,
    `build_installer.ps1`, `app_update.dart` e o arquivo da gerência de
    estado são regravados a cada `add`, mesmo editados à mão. Sem `.bak`: o
    aviso final lista o que tinha edição sua (`~ substituído (havia edição
    sua)`) e o `git diff` mostra. `--force` não tem mais efeito (só avisa).
  - `.ship/generated.json` registra também `kit_ref` e `kit_commit`.
  - **`release.yml` preso ao commit:** `uses: ...windows-release.yml@<commit
    do ship no pubspec.lock> # <tag>`. Sem o `ship` no lock, o `add release`
    grava o resto, pula o `release.yml` e sai com erro pedindo o
    `flutter pub get`. Com o `ship` por `path:`, mantém o commit e avisa.
  - **`ajustes.dart`** (novo, seu): `appUpdateTexts(context)`,
    `appUpdateDevice` e `appUpdateStorage()`. O `app_update.dart` gerado lê
    tudo dele.
  - **`installer/setup.extra.iss`** (novo, seu, UTF-8 com BOM): extras do
    instalador, incluídos pelo `setup.iss` antes do `[Code]`.
  - `kit.ref` aceita branch ou commit, só para testar (o `doctor` avisa).
    Padrões: `kit.ref` = `v` + a versão do `ship`; `kit.git` = este
    repositório.
  - `doctor`: commit do `release.yml` diferente do lock (erro), kit do lock
    em outra tag que o `kit.ref`, gerados editados, `kit.ref` fora de uma
    tag ou `v0.1.0`, pacotes do kit por `path:` / `dependency_overrides` /
    `desktop_updater` direto, `app_update.dart` e `setup.iss` de versão
    antiga, `ajustes.dart` e `setup.extra.iss` ausentes, `setup.extra.iss`
    sem BOM, `appUpdateTexts.xxx` no código.
  - `ci-check`: falha se o `release.yml` não chama o kit no commit do lock.
  - `ship --version`: 2ª linha com a tag e o commit do kit do projeto.
  - `.gitignore`: o ship não acrescenta mais `*.bak` (a linha que já existe
    pode ficar).
- Testes: compilação do que o `add updater` gera em todas as gerências
  (`flutter` e `flutter-net`), compilação do `setup.iss` no Inno Setup
  (`iscc`, instalado no CI), regras de segurança exigindo o commit no
  `release.yml`.
- Documentação: doc 14 vira guia; docs 00, 01, 03, 05, 08 a 13, 15 e 16
  atualizados (onde vai cada personalização, migração, mensagens novas do
  `doctor`).

## 0.2.0 — 2026-12-09

Interface personalizável: o visual do kit ou o do sistema de design do
projeto, com as regras sempre no kit. Guia:
[docs/13-interface-personalizada.md](docs/13-interface-personalizada.md).

**Ação nos projetos:** quem tem `kit.ref: v0.1.0` precisa trocar para
`v0.2.0` (a tag `v0.1.0` nunca existiu, e o `pub get` falha com ela).
Fora isso, nenhuma. Opcional:
`dart run ship:ship add updater` para ganhar o `update_ui.dart`. Um
`app_update.dart` que você editou é mantido e continua compilando.

- `desktop_updater_flutter`:
  - **Visões** (`UpdateModalView`, `UpdateFooterView`, `WhatsNewView` e as
    peças `UpdateAction`, `UpdateLineView`, `UpdateStatusView` selada...):
    toda regra da interface (qual botão, habilitado ou não, status, texto)
    saiu dos widgets para construtores `from(...)` puros e testados.
  - **Tokens:** `UpdateStyle` ganha textos, cores de superfície, medidas,
    `UpdateIcons` e o pulso, todos opcionais (sem eles, o visual de antes),
    mais `copyWith`, `==` e `resolve(context)` → `ResolvedUpdateStyle`.
  - **Peças:** `UpdateComponents` (17 peças: botão, linha, moldura,
    cabeçalho, status, checklist, rodapé...) e `UpdatePulse` público.
  - **Do zero:** `modalBuilder`, `whatsNewBuilder` e `footerBuilder` no
    `UpdateOverlay`; `UpdateFooter(builder:)`; `DefaultUpdateModal`,
    `DefaultWhatsNew` e `DefaultUpdateFooter` públicos.
  - Botões, spinners e a caixa "Estou ciente" recebem as cores do estilo
    explicitamente. Quem define `accent` diferente do `colorScheme.primary`
    vê o spinner, o texto do botão secundário e a caixa de marcar seguirem o
    `accent` (antes, o `primary`). Sem `accent`, nada muda.
  - Correção: a barreira atrás do modal não reage mais a clique (antes,
    `dismissible` padrão chamava `Navigator.maybePop` e podia fechar a tela
    de baixo).
- `ship`:
  - `updater.ui` no `ship.yaml`: `default` (padrão), `components` ou
    `custom`.
  - `add updater` cria `<updater.dir>/update_ui.dart` uma vez (do projeto,
    nunca sobrescrito), com o modelo do modo, e liga `style:` e os
    argumentos do modo no `app_update.dart`. Ao trocar de modo, grava
    `update_ui_<modo>_exemplo.dart` ao lado e avisa.
  - `doctor`: avisa `update_ui.dart` ausente, modo diferente do `ship.yaml`
    e exemplo esquecido.
- Documentação:
  - [15. Como funciona por dentro](docs/15-como-funciona.md): pipeline passo a
    passo, formato do manifesto e das chaves, ordem da validação, estados,
    bloqueios, download, instalação, instalador, arquivos na máquina, rede,
    logs, ensaio local e a tabela de tempos e limites.
  - [16. Riscos e modelo de ameaças](docs/16-riscos.md): raízes de
    confiança, cenários de ataque, riscos residuais, riscos de operação e
    checklist antes de produção.
  - Visão geral com "por onde começar" e glossário; avisos novos no doc 02
    (histórico da área de transferência, dependências e kit como raízes de
    confiança, rotação com máquinas desligadas); `kit.ref` explicado no doc
    03; correções no doc 09 (o instalador segue depois de 30 s; proxy;
    SmartScreen; tag inexistente).
  - [14. Biblioteca e geração](docs/14-biblioteca-e-geracao.md): plano da
    0.3.0 (ainda não implementado).

## 0.1.0 — 2026-12-08 (sem tag)

Primeira versão, extraída do sistema de atualização interna do app de origem.
Existiu só no código: a tag `v0.1.0` nunca foi criada. A primeira versão
publicada é a `0.2.0`.

- `desktop_updater`: manifesto assinado (Ed25519), download retomável,
  urgência (`normal`/`urgent`/`critical`), `auto_open`, agendador de
  checagens, aviso pelo Firebase RTDB.
- `desktop_updater_flutter`: `UpdateController` (`ChangeNotifier`) com
  critérios de aceite por projeto (`UpdateCriterion`: pass / fail /
  acknowledge, ação de correção opcional e automática, timeout), etapas
  (`UpdateSteps.beforeInstall` / `beforeExit`) e dados do aparelho
  (`UpdateDeviceInfo`: bateria, rede limitada, disco); modal com checklist;
  `UpdateOverlay`, `UpdateModal`, `UpdateFooter` (botão pulsando e "Verificar
  atualização"), `WhatsNewModal`; textos pt/en.
- `ship`: `init`, `add release`, `add updater` (MobX, GetX, Bloc, Provider;
  gera `criterios.dart`), `add criterion`,
  `keygen`, `doctor`, `prepare`, `check-notes`, `manifest`, `sign` (recusa
  chave que não é par), `verify`, `public-key`, `ci-check`.
- Workflow reutilizável `windows-release.yml`.
