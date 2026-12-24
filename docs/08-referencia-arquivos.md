# 08. Arquivos gerados e alterados

## Como o ship trata o que gera

Todo arquivo que o ship escreve é de um destes três tipos:

| Tipo | Regra | Exemplos |
|---|---|---|
| **gerado** | o ship escreve o arquivo inteiro e, ao rodar de novo, **substitui sempre**, mesmo que você tenha editado | `release.yml`, `setup.iss`, `build_installer.ps1`, `app_update.dart`, arquivo da gerência de estado |
| **seu** | criado **uma vez**, se não existir, com um modelo comentado; depois o ship **nunca mais toca** | `ship.yaml`, `settings.dart`, `criteria.dart`, `update_ui.dart`, `setup.extra.iss`, notas, `public_keys.json` |
| **alterado** | arquivo do projeto que recebe só mudanças **pontuais e idempotentes** | `pubspec.yaml`, `main.cpp`, `CMakeLists.txt`, `.gitignore` |

**Links para a doc.** Os comentários dos arquivos gerados e dos modelos
apontam para a doc do kit no GitHub, **na tag do `kit.ref`** (ex.:
`https://github.com/<dono>/flutter-ship-kit/blob/v0.7.0/docs/06-fazer-release.md`),
e não para um caminho `docs/...` que não existe no projeto. Os gerados
acompanham a tag a cada `add`; os seus ficam com a tag de quando foram
criados.

**Não edite os gerados.** O que é do projeto vai no `ship.yaml` ou nos
arquivos seus. Assim as correções do kit (no workflow, no instalador, na
integração) chegam ao projeto a cada `add`, sem ninguém precisar comparar
arquivo.

Cada gerado tem o hash registrado em `.ship/generated.json` (vai para o
git), com o `kit_ref` e o commit do `ship` no `pubspec.lock` (`kit_commit`)
usados na geração. O hash serve só para perceber edição à mão e avisar. Ao
rodar `add release`/`add updater`:

| Situação do arquivo gerado | O que o ship faz | Saída |
|---|---|---|
| não existe | cria | `+ criado` |
| já igual ao modelo | nada | `= sem mudança` |
| diferente do modelo, e ninguém mexeu desde a última geração | atualiza | `~ atualizado` |
| diferente do modelo **e editado à mão** | **substitui** e avisa no fim | `~ substituído (havia edição sua)` |

- **Não há `.bak`**: o git é o histórico. O aviso final lista os arquivos
  editados que foram substituídos; veja o que mudou com `git diff`.
- `--dry-run` mostra tudo sem gravar (`~ substituiria (havia edição sua)`).
  Rode antes de atualizar o kit num projeto.
- `--force` não tem mais efeito: só avisa que não é necessário.
- O `ship doctor` avisa cada gerado editado à mão ("será substituído no
  próximo `add`").

Onde vai cada personalização:

| Quero mudar | Arquivo (seu) |
|---|---|
| nome, ids, versão do Flutter, idioma do instalador, kit | `ship.yaml` |
| textos, bateria/rede, onde guardar o estado | `lib/app_update/settings.dart` |
| critérios de aceite e etapas | `lib/app_update/criteria.dart` |
| aparência | `lib/app_update/update_ui.dart` |
| ícones, arquivos, registro e outros extras do instalador | `installer/setup.extra.iss` |

## `ship init`

| Arquivo | Tipo | Pode editar? |
|---|---|---|
| `ship.yaml` | seu | sim, é a sua configuração ([03](03-ship-yaml.md)) |

## `ship add release`

| Arquivo | Tipo | Para quê | Pode editar? |
|---|---|---|---|
| `.github/workflows/release.yml` | gerado | dispara na tag `v*` e chama o workflow do kit `@<commit do ship no pubspec.lock> # <tag>`. Só é gravado com o `ship` no lock (rode `flutter pub get` antes) | não: mude o `kit.ref` no `ship.yaml` |
| `installer/setup.iss` | gerado (UTF-8 com BOM, CRLF) | instalador Inno Setup por usuário. Inclui o `setup.extra.iss` (`#include`) antes da seção `[Code]` | não: os valores vêm do `ship.yaml` (`AppId`, mutex, idioma, nome); extras vão no `setup.extra.iss` |
| `installer/setup.extra.iss` | seu (UTF-8 com BOM, CRLF) | extras do instalador: `[Files]`, `[Icons]`, `[Run]`, `[Registry]`... Seções repetidas somam com as do `setup.iss`. O modelo vem todo comentado (não muda nada) | sim. **Não** coloque `[Setup]` com `AppId`/`AppMutexName`, a diretiva `AppMutex`, `[Code]` nem nada que apague `{userappdata}`/`{localappdata}`. Salve em UTF-8 **com BOM** (sem ele, os acentos saem errados; o `doctor` avisa). Não apague: o `setup.iss` o inclui e o Inno Setup falha sem ele (o `add release` recria o modelo) |
| `installer/build_installer.ps1` | gerado (UTF-8 com BOM, CRLF) | build + runtime VC++ + Inno Setup → `dist\` (o pipeline o chama com `-Version -BuildNumber`) | não |
| `release-notes/_modelo.json` | seu | modelo do `prepare` | sim |
| `release-notes/README.md` | seu | explica os campos | sim |
| `assets/update/public_keys.json` | seu | chaves públicas (o `keygen` preenche) | só via `ship keygen` |
| `.ship/generated.json` | registro | hashes dos gerados, `kit_ref` e `kit_commit` | não (commit no git) |
| `pubspec.yaml` | alterado | `ship` em `dev_dependencies` (git do kit) e o arquivo de chaves em `flutter.assets` | sim |
| `windows/runner/main.cpp` | alterado | mutex de instância única no início do `wWinMain` (o instalador depende dele); título da janela = `app.name` enquanto ainda for o padrão do `flutter create` (o nome do executável), também no `FindWindowW` que traz a janela aberta para frente | sim; mantenha o nome do mutex. Título que você mudou fica como está |
| `windows/CMakeLists.txt` | alterado só com `webview_windows` | `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` (Visual Studio 2026) | sim |
| `.gitignore` | alterado | `/dist/`, `/chave-assinatura*.txt` (projetos antigos também têm `*.bak`: pode ficar) | sim; **não remova** a linha da chave |

## `ship add updater`

| Arquivo | Tipo | Para quê |
|---|---|---|
| `lib/app_update/app_update.dart` | gerado | `appUpdate`, `startAppUpdate()`, `appUpdateBuilder`, `appUpdateOverlay` e `appUpdatePreview()` (a pré-visualização, só para debug; o overlay liga o estilo e, conforme `updater.ui`, as peças ou os builders de `update_ui.dart`; os textos, o aparelho e o armazenamento vêm do `settings.dart`). **Não edite**: substituído a cada `add updater` |
| `lib/app_update/settings.dart` | criado uma vez, **do projeto** | `appUpdateTexts(context)` (textos), `appUpdateDevice` (bateria, carregador, rede limitada) e `appUpdateStorage()` (onde guardar o estado) ([doc 05 §4](05-integrar-no-app.md#4-textos-aparelho-e-armazenamento-settingsdart)). O ship nunca sobrescreve; mantenha os três nomes e tipos |
| `lib/app_update/update_ui.dart` | criado uma vez, **do projeto** | aparência da atualização: `appUpdateStyle(context)` e, conforme `updater.ui`, `appUpdateComponents` ou `buildUpdateModal`/`buildWhatsNew`/`buildUpdateAccess` ([doc 13](13-interface-personalizada.md)). A 1ª linha (`// ship:ui=<modo>`) diz o modo. O ship nunca sobrescreve |
| `lib/app_update/update_ui_<modo>_example.dart` | gerado só ao trocar `updater.ui` | o modelo do modo novo, para copiar para o `update_ui.dart`. Apague depois (o `doctor` avisa enquanto existir) |
| `lib/app_update/criteria.dart` | criado uma vez, **do projeto** | critérios de aceite e etapas ([doc 12](12-criterios-de-aceite.md)). O ship nunca sobrescreve; o `ship add criterion` só insere acima da marca `// ship:new-criteria` |
| `lib/app_update/app_update_provider.dart` | gerado (`provider`) | `AppUpdateProvider` |
| `lib/app_update/app_update_service.dart` | gerado (`getx`) | `AppUpdateService` |
| `lib/app_update/app_update_cubit.dart` | gerado (`bloc`) | `AppUpdateCubit` / `AppUpdateView` |
| `lib/app_update/app_update_store.dart` | gerado (`mobx`) | `appUpdateStore` (sem codegen) |
| `pubspec.yaml` | alterado | `desktop_updater_flutter` (git do kit) e o asset das chaves |

## `ship keygen`

| Arquivo | Para quê | Cuidado |
|---|---|---|
| `assets/update/public_keys.json` | recebe a pública | commit |
| `chave-assinatura.local.txt` (ou `--backup`) | pública + **privada** | fora do git (o ship confere); guarde offline e **apague** |

## `ship prepare X.Y.Z`

| Arquivo | Muda |
|---|---|
| `pubspec.yaml` | `version: X.Y.Z+N` |
| `release-notes/X.Y.Z.json` | criado a partir do `_modelo.json` (se não existir) |

## Gerados pelo build/pipeline (fora do git)

| Arquivo | Quem gera |
|---|---|
| `dist/<App>-Setup-X.Y.Z.exe` | `build_installer.ps1` |
| `dist/version.json` | `ship manifest` |
| `dist/version.json.sig` | `ship sign` |

## Na máquina do usuário

| Caminho | O quê |
|---|---|
| `%LOCALAPPDATA%\Programs\<App>\` | o app instalado (sem admin) |
| `%LOCALAPPDATA%\<data_folder>\updates\` | o instalador da versão nova e o download parcial (`.part`). Versões antigas são apagadas a cada checagem |
| `%LOCALAPPDATA%\<data_folder>\state.json` | "Lembrar mais tarde" (`postpone`) e "Novidades" (`whats_new`). Gravado via `state.json.tmp` |
| Menu Iniciar e Área de Trabalho | atalhos |
| `%TEMP%\Setup Log*.txt` | log do instalador |

A desinstalação remove só a pasta do programa; os dados do app e a pasta do
kit ficam. Cada arquivo em detalhe: [15 §6](15-como-funciona.md#6-o-que-fica-na-máquina-do-usuário).
