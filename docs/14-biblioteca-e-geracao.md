# 14. Biblioteca com versões e geração que substitui

> **Vale desde a 0.3.0.** Este documento explica **como o kit chega ao
> projeto** (biblioteca presa a uma tag, workflow preso ao commit) e **o que
> o `ship` faz com os arquivos que gera** (gerados, seus e alterados), e por
> quê. Para usar no dia a dia: [08](08-referencia-arquivos.md) (arquivos),
> [10](10-manter-o-kit.md#atualizar-um-projeto) (atualizar um projeto) e
> [11](11-referencia-cli.md) (comandos). As seções 9 e 10 registram os
> testes e a ordem em que foi implementado. O texto foi escrito antes da
> mudança: onde diz "hoje", leia "até a 0.2.0"; onde diz "passa a", é como
> funciona desde a 0.3.0.
>
> **Desde a 0.5.0** os arquivos do projeto se chamam `settings.dart` (era
> `ajustes.dart`) e `criteria.dart` (era `criterios.dart`), com
> `acceptanceCriteria` e `stages` (eram `criteriosDeAceite` e `etapas`); o
> exemplo da troca de modo é `update_ui_<modo>_example.dart`. As seções 6 a 11
> registram a mudança da 0.3.0 e mantêm os nomes da época. Os projetos com os
> nomes antigos continuam funcionando ([05](05-integrar-no-app.md)). Também
> desde a 0.5.0, os comentários dos gerados apontam para a doc do kit na tag
> do `kit.ref` ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).

## 1. Decisão

| Parte | Como fica |
|---|---|
| `desktop_updater` e `desktop_updater_flutter` | **biblioteca**: dependência git do projeto, presa a uma **tag** (`ref: v0.3.0`). O projeto **não** copia nem edita esse código |
| `ship` | **gerador por comando**: `dev_dependency` git, mesma tag, rodado com `dart run ship:ship ...` |
| Configuração gerada (release, instalador, ligação com o app) | **sempre substituída** ao gerar de novo |
| Personalização do projeto (estilo, widgets, critérios, textos...) | em **arquivos seus**: o ship cria uma vez, se não existirem, e nunca mais toca |
| Versões do kit | **continuam** como no doc 10: `MAJOR.MINOR.PATCH`, tag `vX.Y.Z` que nunca se move, CHANGELOG por versão. O `main` é para desenvolver; os projetos usam tags |

**Por que biblioteca, e não cópia:** com a interface personalizável
([doc 13](13-interface-personalizada.md)), o projeto usa os próprios
widgets e estilo sem editar o código do kit. Copiar só faria sentido se fosse
preciso editar, e a cópia não recebe correções (inclusive de segurança no
motor: assinatura e download).

**Por que tags:** o projeto aponta para um ponto conhecido e testado. Um
commit pela metade no `main` não chega a nenhum projeto, voltar atrás é
trocar o `ref`, e o CHANGELOG diz o que muda entre duas versões e se exige
ação.

**Por que substituir:** a configuração gerada é pronta. Se o ship mantém um
arquivo editado, correções do kit (no workflow, no instalador) param de
chegar sem ninguém perceber. Quem precisa de algo diferente usa os arquivos
seus (seção 6) ou muda o `ship.yaml`.

## 2. Três tipos de arquivo

| Tipo | Regra | Exemplos |
|---|---|---|
| **Gerado** | o ship escreve o arquivo inteiro; rodar de novo **substitui sempre**, mesmo editado | `release.yml`, `setup.iss`, `build_installer.ps1`, `app_update.dart`, arquivo da gerência de estado, `update_ui_<modo>_example.dart` |
| **Seu** | o ship cria **só se não existir**, com modelo comentado; depois **nunca toca**, nem com `--force` | `ship.yaml`, `criteria.dart`, `update_ui.dart`, `settings.dart` (novo), `setup.extra.iss` (novo), notas de versão, `public_keys.json` |
| **Alterado** | arquivo do projeto que recebe mudanças **pontuais e idempotentes** (como hoje) | `pubspec.yaml`, `windows/runner/main.cpp`, `windows/CMakeLists.txt`, `.gitignore` |

Regra para o código do kit: **todo arquivo novo que o ship escreve tem que
estar em um desses três tipos**, declarado no `ShipWriter` (`write`,
`createOnly`, ou o patch correspondente).

## 3. Dependências do projeto

### 3.1 O que o ship escreve no `pubspec.yaml`

```yaml
dependencies:
  desktop_updater_flutter:
    git:
      url: https://github.com/pauloRodri29/flutter-ship-kit.git
      path: packages/desktop_updater_flutter
      ref: v0.3.0

dev_dependencies:
  ship:
    git:
      url: https://github.com/pauloRodri29/flutter-ship-kit.git
      path: packages/ship
      ref: v0.3.0
```

- O `url` vem de `kit.git` e o `ref` de `kit.ref` (seção 3.2), igual a hoje.
- O `desktop_updater` **não** é escrito no pubspec do projeto: ele chega
  como dependência do `desktop_updater_flutter`. **Já é assim hoje** (o
  `add release` escreve só o `ship`, o `add updater` só o
  `desktop_updater_flutter`): o passo 3 vira um teste que garante isso.

**Conferido no passo 1 (2026-12-09, Flutter 3.41.4):** dentro do kit, o
`desktop_updater_flutter` depende do `desktop_updater` por
`path: ../desktop_updater`. Num app novo, com só as duas linhas acima
apontando para `ref: v0.2.0` e sem nenhum `path:` local, o pub resolveu o
`desktop_updater` como **git, mesmo repositório, mesmo commit**:

```yaml
desktop_updater:
  dependency: transitive
  description:
    path: "packages/desktop_updater"
    ref: "8a709101a7571e037ca03be0635f3c03ea8699e9"
    resolved-ref: "8a709101a7571e037ca03be0635f3c03ea8699e9"
    url: "https://github.com/pauloRodri29/flutter-ship-kit.git"
  source: git
  version: "0.2.0"
```

`dart run ship:ship --version` respondeu `0.2.0`. **Nada muda** no
`pubspec.yaml` do `desktop_updater_flutter`.

### 3.2 `ship.yaml`: `kit`

```yaml
kit:
  git: https://github.com/pauloRodri29/flutter-ship-kit.git
  ref: v0.3.0
```

- `kit.ref` continua sendo, por padrão, a **tag** da versão do `ship` que
  gerou o arquivo (`v$kitVersion`, como hoje no `ship init`).
- Passa a aceitar também branch ou commit (validação `^[\w./-]+$`, a mesma
  de hoje), **só para testar** algo ainda não publicado. O `ship doctor`
  avisa quando `kit.ref` não tem a forma `vX.Y.Z`: "o projeto está fora de
  uma versão do kit; volte para uma tag antes da release".
- `kit.git` padrão: `kitDefaultGit` em `packages/ship/lib/src/version.dart`,
  que passa a ser `https://github.com/pauloRodri29/flutter-ship-kit.git`
  (hoje está vazio).

Para testar no projeto uma mudança do kit que ainda não tem tag, o
caminho preferido continua sendo `dependency_overrides` com `path:` para a
pasta local do kit, sem mexer no `kit.ref` (entra no doc 10, "Testes do
kit", no passo 9). O `doctor` avisa enquanto houver override para pacotes do
kit. Com o override, o `ship` aparece no lock como `source: path`, sem SHA:
o `add release` **mantém** o SHA que já está no `release.yml` e avisa
("override ativo: o workflow continua no commit anterior").

### 3.3 Atualizar o kit num projeto

```powershell
# 1. ship.yaml → kit.ref: vX.Y.Z (leia o CHANGELOG.md: "Ação nos projetos")
dart run ship:ship add release             # ainda o ship antigo: troca o ref no pubspec
flutter pub get                            # daqui em diante, o ship da versão nova
dart run ship:ship add release --dry-run   # mostra o que vai ser substituído
dart run ship:ship add release             # regera e prende o workflow ao commit do lock (seção 4)
dart run ship:ship add updater
flutter pub get
dart run ship:ship doctor
```

Validado na 0.3.0 (de `v0.2.0` para o commit da 0.3.0): quem roda é o
`ship` do lock, então antes do `pub get` vale o comportamento **antigo**
(um `--dry-run` ali não mostra o que a versão nova fará). Passo a passo
comentado: [10](10-manter-o-kit.md#atualizar-um-projeto).

O segundo `add release` é necessário porque o commit da tag só entra no
`pubspec.lock` depois do `pub get`. **Decidido:** o `ship` **não** roda o
`flutter pub get` sozinho. O `pub get` trocaria o pacote `ship` enquanto o
`dart run ship:ship` roda a partir dele, e no Windows o snapshot pode ficar
travado. O fluxo fica em dois `add release`, e o `doctor` acusa se faltar o
segundo (seção 4).

## 4. Workflow preso ao commit do lock

Hoje o `release.yml` do projeto chama
`<kit>/.github/workflows/windows-release.yml@<kit.ref>`, e o `doctor`
confere se é o mesmo `kit.ref` do `ship.yaml`. Mas o `ship` que roda
**dentro** do workflow é o do `pubspec.lock` do projeto. Os dois só batem se
ninguém esqueceu de rodar `pub get` ou de regerar, e nada garante que a tag
aponte para o mesmo commit que o lock gravou.

**Regra nova:** o `ship add release` lê no `pubspec.lock` o `resolved-ref`
(SHA do commit) do pacote `ship` e escreve o `release.yml` com esse SHA, com
a tag como comentário (o mesmo estilo dos `uses:` com SHA do workflow do
kit):

```yaml
jobs:
  release:
    uses: pauloRodri29/flutter-ship-kit/.github/workflows/windows-release.yml@<sha-de-40-caracteres> # v0.3.0
```

- O comentário vem do campo `ref` do `ship` **no lock**, não do `kit.ref`
  do `ship.yaml`. No primeiro `add release` da seção 3.3 o lock ainda tem a
  versão anterior: SHA e comentário saem juntos, os dois antigos, e nunca o
  SHA antigo com a tag nova.
- Sem `pubspec.lock` ou sem o `ship` nele (projeto novo, ship rodado da
  instalação global): o comando grava os outros arquivos e altera o
  `pubspec.yaml` normalmente, **pula só o `release.yml`** e termina com
  "rode `flutter pub get` e depois `dart run ship:ship add release`". Código
  de saída diferente de zero, para scripts perceberem.
- `ship` por `path:` no lock (override, seção 3.2): mantém o SHA atual do
  `release.yml` e avisa. Se ainda não houver `release.yml`, faz como no item
  anterior.
- `ship doctor`: erro se o SHA do `release.yml` for diferente do
  `resolved-ref` do `ship` no lock ("rode `dart run ship:ship add release`").
  Substitui a conferência atual `windows-release.yml@${c.kitRef}`.
- `ship ci-check` (no pipeline): a mesma conferência, para falhar cedo.
- O placeholder `@@kit_ref@@` do `callerWorkflowTemplate` passa a ser
  `@@kit_sha@@` + o comentário `# @@kit_ref@@`.

Assim, o pipeline roda exatamente o kit que o projeto testou localmente.

## 5. `ShipWriter`: gerado substitui sempre

Hoje (`packages/ship/lib/src/writer.dart`), um arquivo gerado que foi
editado é **mantido** (`! mantido`), e com `--force` é sobrescrito com
`.bak`. Muda para:

| Situação do arquivo gerado | O que o ship faz | Saída |
|---|---|---|
| não existe | cria | `+ criado` |
| igual ao modelo | nada | `= sem mudança` |
| diferente do modelo, igual ao último gerado (ninguém editou) | substitui | `~ atualizado` |
| diferente do modelo **e editado** à mão | **substitui** e avisa | `~ substituído (havia edição sua)` |

- **Sem `.bak`**: o git é o histórico. O aviso final do comando lista os
  arquivos editados que foram substituídos e lembra: "veja o que perdeu com
  `git diff`".
- `--dry-run` mostra `~ substituiria (havia edição sua)` para cada um, sem
  gravar.
- `--force` continua aceito, mas não muda nada (aviso: "`--force` não é
  mais necessário"). Nos arquivos seus (`createOnly`) ele já não fazia
  efeito e continua assim.
- `.ship/generated.json` continua (hash de cada gerado), agora só para
  detectar edição (o aviso acima e o `doctor`). Ganha os campos `kit_ref`
  e `kit_commit` (o SHA do lock usado na geração).
- `ship doctor` ganha o aviso "arquivo gerado editado à mão: será
  substituído no próximo `add`" para cada gerado com hash diferente do
  registrado.
- **Desde a 0.3.1 o hash ignora o fim de linha** (CRLF conta como LF):
  com `core.autocrlf=true` o checkout troca um pelo outro, e isso não é
  edição. Um arquivo igual ao modelo a menos do fim de linha fica
  `= sem mudança` (não é regravado). Hashes gravados até a 0.3.0 (bytes
  exatos) continuam aceitos.
- O `.gitignore` alterado pelo ship deixa de precisar de `*.bak` (manter a
  linha não faz mal; não remover em projetos existentes).

## 6. Tirar dos gerados o que é do projeto

Com a substituição, nada específico do projeto pode morar num arquivo
gerado. Os pontos em que o projeto hoje precisa editar um gerado ganham um
arquivo seu:

### 6.1 `ajustes.dart` (novo, seu)

> Desde a 0.5.0: `settings.dart`. Esta seção mantém o nome da época.

Hoje o projeto edita o `app_update.dart` gerado para trocar textos, informar
bateria (`UpdateDeviceInfo`) ou guardar o estado em outro lugar
(`UpdateStorage`). Isso passa para `<updater.dir>/ajustes.dart`, criado uma
vez:

```dart
// Ajustes da atualização deste projeto. Arquivo SEU: o ship cria uma vez e
// não mexe mais. O app_update.dart (gerado) lê tudo daqui.
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/widgets.dart';

/// Textos do modal e do rodapé (pode ler a tradução do app pelo context).
UpdateTexts appUpdateTexts(BuildContext context) =>
    UpdateTexts.pt(appName: '@@app_name@@');

/// Bateria e carregador (docs/12, "Do aparelho"). Padrão: não informa.
/// `final`, e não `const`: assim aceita closures.
final UpdateDeviceInfo appUpdateDevice = UpdateDeviceInfo();

/// Onde guardar o estado da atualização. null = padrão do kit.
UpdateStorage? appUpdateStorage() => null;
```

O `app_update.dart` gerado passa a usar `appUpdateTexts(context)` no
`appUpdateBuilder`, `device: appUpdateDevice` e `storage:
appUpdateStorage()` no `UpdateController`. Nada mais nele é para editar, e o
cabeçalho diz isso: "Gerado: substituído a cada `ship add updater`. O que é
seu fica em ajustes.dart, criterios.dart e update_ui.dart."

Os textos passam a ser uma **função do `context`** (hoje são uma variável
`appUpdateTexts`). Quem usa os textos fora do modal, como no exemplo do
[doc 05](05-integrar-no-app.md) §3 (`appUpdateTexts.newWorkBlocked`), passa
a escrever `appUpdateTexts(context).newWorkBlocked`. Isso entra no doc 05
(seção 11) e na tabela da seção 8.

Se algo que um projeto real precisa não couber em `ajustes.dart`, a saída é
**acrescentar o ponto em `ajustes.dart`** (no kit, numa versão nova), não
editar o gerado.

### 6.2 `installer/setup.extra.iss` (novo, seu)

Hoje o doc 08 diz que o `setup.iss` pode ser editado (ex.: ícones extras).
Passa a ser assim:

- o ship cria `installer/setup.extra.iss` uma vez, com seções vazias
  comentadas (`[Icons]`, `[Files]`, `[Run]`, `[Registry]`) e o aviso de não
  repetir `AppId` nem `AppMutexName`;
- o arquivo é criado em **UTF-8 com BOM**, como o `setup.iss` (sem o BOM, o
  Inno Setup lê acentos errado). O `createOnly` ganha a opção `bom`, como o
  `write` já tem;
- o `setup.iss` gerado traz `#include "setup.extra.iss"` **antes da seção
  `[Code]`** (que hoje é a última), para nenhuma seção ficar depois do
  script Pascal;
- teste: o `setup.iss` gerado com o `setup.extra.iss` padrão continua
  compilando no Inno Setup (`ISCC`; o teste de workflow atual cobre o
  build).

### 6.3 `build_installer.ps1` e `release.yml`

Não ganham arquivo seu. O que variar por projeto entra como campo do
`ship.yaml`. Se surgir uma necessidade, ela vira campo novo (e entra no
[03-ship-yaml.md](03-ship-yaml.md)).

## 7. Versão desta mudança

- **0.3.0.** Em `0.x`, o MINOR também marca mudança que exige ação. O
  CHANGELOG diz isso em "**Ação nos projetos:**" (seção 8).
- Publicação como no doc 10: versão igual nos três `pubspec.yaml` e em
  `kitVersion`, CHANGELOG com a data, CI verde, **validação manual** e
  `git tag v0.3.0 && git push origin v0.3.0`.
- A validação manual desta versão inclui, além do que o doc 10 já pede:
  regerar um projeto com `app_update.dart` e `setup.iss` editados e
  conferir o aviso e o `git diff`; e o fluxo da seção 3.3 de `v0.2.0` para
  `v0.3.0`.
- `ship --version` passa a mostrar também o commit do kit em uso (lido do
  lock do projeto, quando houver).

## 8. Projetos que já usam o kit

| Situação | O que acontece | O que fazer |
|---|---|---|
| `kit.ref: v0.1.0` no `ship.yaml` | a tag `v0.1.0` nunca foi criada no repositório: o `pub get` falha | trocar para a versão atual (`v0.3.0`) |
| `app_update.dart` editado | o próximo `add updater` **substitui** e avisa | com o kit novo no lock (depois do `pub get`, seção 3.3), rode `add updater --dry-run`; depois do `add`, leve as edições (o `git diff` mostra) para `ajustes.dart` / `update_ui.dart` / `criterios.dart` |
| `setup.iss` editado | substituído e avisado | leve o que for seu para `setup.extra.iss` |
| código do app usa `appUpdateTexts.xxx` (ex.: `newWorkBlocked`) | não compila: agora é função | troque por `appUpdateTexts(context).xxx`; textos personalizados vão para `ajustes.dart` |
| `release.yml` com `@vX.Y.Z` (formato antigo) | o `doctor` acusa SHA diferente do lock | `dart run ship:ship add release` |
| projeto com os pacotes **copiados** em `packages/` (`path:`) | nada automático | trocar as linhas por `git` com a tag (seção 3.1), apagar a cópia, `flutter pub get`, mover a personalização para os arquivos seus |

O `ship doctor` detecta todos os casos da tabela e diz o que fazer: o
`kit.ref: v0.1.0` (erro), o `release.yml` no formato antigo, os gerados
editados, o `app_update.dart` e o `setup.iss` de versão antiga (sem o
`ajustes.dart` / sem o `#include` do `setup.extra.iss`), o
`appUpdateTexts.xxx` no código do app e os pacotes do kit por `path:`,
`dependency_overrides` ou `desktop_updater` direto. Lista das mensagens:
[09-problemas.md](09-problemas.md#na-sua-máquina).

## 9. Testes

| Teste | O que prova |
|---|---|
| writer | gerado editado é substituído, saída `~ substituído (havia edição sua)`, sem `.bak`; `--dry-run` não grava; `--force` só avisa; `createOnly` continua sem tocar |
| generated.json | grava hashes, `kit_ref` e `kit_commit` |
| pubspec | `add release` / `add updater` escrevem o `kit.ref`, sem `desktop_updater` direto |
| workflow | `release.yml` com o SHA do `resolved-ref` do `ship` no lock e `# <ref do lock>`; sem lock ou sem `ship` nele → pula só o `release.yml`, mensagem certa e saída ≠ 0; `ship` por `path:` → mantém o SHA e avisa |
| workflow_test.dart | as regras de segurança passam a exigir `uses: ...windows-release.yml@<40 hex> # vX.Y.Z` no gerado (hoje conferem `@<tag>`) |
| doctor | SHA do workflow ≠ lock; gerado editado; `kit.ref` fora de `vX.Y.Z`; `dependency_overrides` ou `path:` para pacotes do kit |
| ci-check | falha se o SHA do workflow ≠ lock |
| ajustes.dart | criado uma vez; `app_update.dart` gerado compila usando os três símbolos, nos três modos de `updater.ui` e nas cinco gerências. `none` no teste de compilação atual (`--offline`, tag `flutter`); `provider`, `getx`, `bloc` e `mobx` baixam pacotes (o cache do CI só tem o que o `desktop_updater_flutter` usa), então ficam numa tag `flutter-net`, que roda com rede (CI) e fica de fora por padrão no local |
| setup.extra.iss | criado uma vez, com BOM; `setup.iss` traz o `#include` antes do `[Code]` |
| config | `kit.ref` aceita tag, branch e commit; padrão `v$kitVersion`; `kit.git` padrão = `kitDefaultGit` |

## 10. Ordem de implementação

Cada passo é um commit e deixa os testes passando. Tudo no `main`; a tag
`v0.3.0` só no fim.

1. **Conferir a dependência interna** (seção 3.1) num projeto de teste
   apontando para `v0.2.0`, e ajustar o `pubspec.yaml` do
   `desktop_updater_flutter` se preciso.
2. **`kitDefaultGit`** e **`kit.ref`** (aceita branch/commit, aviso no
   `doctor`) + testes de config.
3. **Pubspec do projeto** sem `desktop_updater` direto: já é assim, só o
   teste que garante.
4. **`ShipWriter`**: substituição sempre, sem `.bak`, `--force` sem efeito,
   `kit_ref`/`kit_commit` + testes. Junto, tirar o "antes" dos outros
   pontos: as sugestões de `--force` no `doctor`, o aviso "foram mantidos"
   do `add`, a ajuda do `--force` e o `anySkipped`.
5. **Workflow preso ao SHA do lock** (`@@kit_sha@@ # @@kit_ref@@`, com o
   comentário vindo do lock), `doctor`, `ci-check` e `workflow_test.dart` +
   testes. O `ship` não roda o `pub get` (seção 3.3).
6. **`ajustes.dart`** e o `app_update.dart` gerado lendo dele + testes.
7. **`setup.extra.iss`** e o `#include` + testes.
8. **`doctor`** para projetos antigos (seção 8).
9. **Documentos** (seção 11), CHANGELOG 0.3.0, validação manual (seção 7)
   e, por último, a tag `v0.3.0`. Tirar o aviso "Status: especificação" do
   topo deste documento e transformar em guia.

## 11. Outros documentos a atualizar (no passo 9)

| Documento | O que mudar |
|---|---|
| [00-visao-geral.md](00-visao-geral.md) | biblioteca via git presa a uma tag + gerador; os três tipos de arquivo em uma frase |
| [01-instalacao.md](01-instalacao.md) | manter o `--git-ref vX.Y.Z` como recomendado na instalação global; dentro do projeto, sempre `dart run ship:ship` |
| [03-ship-yaml.md](03-ship-yaml.md) | `kit.ref`: tag (padrão), branch/commit só para testar, com o aviso do `doctor` |
| [05-integrar-no-app.md](05-integrar-no-app.md) | textos, aparelho e armazenamento em `ajustes.dart`; "não edite o `app_update.dart`"; §3 e §4 com `appUpdateTexts(context)` (função, não variável) |
| [08-referencia-arquivos.md](08-referencia-arquivos.md) | "Como o ship trata o que gera" com a tabela da seção 5; coluna **Tipo** com os três tipos; `ajustes.dart` e `setup.extra.iss`; tirar "pode editar" dos gerados; `release.yml` com SHA + comentário da tag |
| [09-problemas.md](09-problemas.md) | "perdi uma edição no `setup.iss`/`app_update.dart`" (`git diff`, arquivos seus); "`release.yml` usa outro commit do kit" (`add release`); "`pub get` não acha a tag" (tag inexistente, ex.: `v0.1.0`) |
| [10-manter-o-kit.md](10-manter-o-kit.md) | **manter** "Versões" e "Publicar uma versão do kit"; "Atualizar um projeto" com a seção 3.3 (sem `.bak` nem `! mantido`, com o segundo `add release`); "Testes do kit" com o `dependency_overrides` para testar sem tag; regra da seção 2 (todo arquivo novo tem um tipo) |
| [11-referencia-cli.md](11-referencia-cli.md) | `add release` (SHA do lock, exige `pub get`), `add updater` (`ajustes.dart`), `--force` sem efeito, avisos novos do `doctor` e do `ci-check` |
| [13-interface-personalizada.md](13-interface-personalizada.md) | §2 "Mudar de nível depois": trocar "O `app_update.dart` só é regravado se você não o editou..." por "é gerado: o `add updater` o substitui sempre, já com os argumentos do modo novo; não o edite, o que é seu fica em `update_ui.dart`, `criterios.dart` e `ajustes.dart`". §6, parágrafo dos textos: montados em `appUpdateTexts(context)` no `ajustes.dart`. §8: linha "Uma mudança minha no `app_update.dart` sumiu" → `git diff`, levar para `ajustes.dart`/`update_ui.dart` |
| [15-como-funciona.md](15-como-funciona.md) | §2.1 com o `uses:` preso ao SHA + comentário da tag; §11 com o `ShipWriter` que substitui e os três tipos de arquivo; §12 se algum valor mudar |
| [16-riscos.md](16-riscos.md) | §2, linha do repositório do kit: a mitigação "prender por commit" deixa de ser planejada; novo risco residual "edição num gerado é perdida" (com `git diff` como saída) |
| `README.md` | começo rápido com o `pubspec` em git com a tag; tabela de documentação sem o "planejado" do doc 14 |
| `CHANGELOG.md` | 0.3.0 com este documento. **Ação nos projetos:** seção 8 |
