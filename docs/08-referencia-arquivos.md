# 08. Arquivos gerados e alterados

## Como o ship trata o que gera

Cada arquivo **gerado** tem o hash registrado em `.ship/generated.json`
(vai para o git). Ao rodar `add release`/`add updater` de novo:

| Situação do arquivo | O que o ship faz | Saída |
|---|---|---|
| não existe | cria | `+ criado` |
| igual ao que o ship gerou (você não mexeu) | atualiza para o modelo atual | `~ atualizado` |
| já igual ao modelo | nada | `= sem mudança` |
| **você editou** | **mantém** e avisa | `! mantido` |
| você editou + `--force` | sobrescreve e guarda `<arquivo>.bak` | `~ atualizado` |

Arquivos **"só criar"** (notas, chaves) nunca são sobrescritos, nem com
`--force`. Arquivos **seus** (pubspec, main.cpp...) recebem só mudanças
pontuais, detectáveis e idempotentes.

`--dry-run` mostra tudo isso sem gravar.

## `ship init`

| Arquivo | Tipo | Pode editar? |
|---|---|---|
| `ship.yaml` | só criar | sim, é a sua configuração ([03](03-ship-yaml.md)) |

## `ship add release`

| Arquivo | Tipo | Para quê | Pode editar? |
|---|---|---|---|
| `.github/workflows/release.yml` | gerado | dispara na tag `v*` e chama o workflow do kit | prefira mudar o `ship.yaml`; editado, o ship mantém |
| `installer/setup.iss` | gerado (UTF-8 com BOM, CRLF) | instalador Inno Setup por usuário | sim (ex.: ícones extras); **não mude** `AppId` nem `AppMutexName` à mão |
| `installer/build_installer.ps1` | gerado (UTF-8 com BOM, CRLF) | build + runtime VC++ + Inno Setup → `dist\` | sim, com cuidado: o pipeline o chama com `-Version -BuildNumber` |
| `release-notes/_modelo.json` | só criar | modelo do `prepare` | sim |
| `release-notes/README.md` | só criar | explica os campos | sim |
| `assets/update/public_keys.json` | só criar | chaves públicas (o `keygen` preenche) | só via `ship keygen` |
| `.ship/generated.json` | registro | hashes dos gerados | não |
| `pubspec.yaml` | alterado | `ship` em `dev_dependencies` (git do kit) e o arquivo de chaves em `flutter.assets` | sim |
| `windows/runner/main.cpp` | alterado | mutex de instância única no início do `wWinMain` (o instalador depende dele) | sim; mantenha o nome do mutex |
| `windows/CMakeLists.txt` | alterado só com `webview_windows` | `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` (Visual Studio 2026) | sim |
| `.gitignore` | alterado | `/dist/`, `/chave-assinatura*.txt`, `*.bak` | sim; **não remova** a linha da chave |

## `ship add updater`

| Arquivo | Tipo | Para quê |
|---|---|---|
| `lib/app_update/app_update.dart` | gerado | `appUpdate`, `startAppUpdate()`, `appUpdateBuilder` (liga o estilo e, conforme `updater.ui`, as peças ou os builders de `update_ui.dart`), textos. Pode editar (o ship não sobrescreve arquivo alterado) |
| `lib/app_update/update_ui.dart` | criado uma vez, **do projeto** | aparência da atualização: `appUpdateStyle(context)` e, conforme `updater.ui`, `appUpdateComponents` ou `buildUpdateModal`/`buildWhatsNew`/`buildUpdateFooter` ([doc 13](13-interface-personalizada.md)). A 1ª linha (`// ship:ui=<modo>`) diz o modo. O ship nunca sobrescreve, nem com `--force` |
| `lib/app_update/update_ui_<modo>_exemplo.dart` | gerado só ao trocar `updater.ui` | o modelo do modo novo, para copiar para o `update_ui.dart`. Apague depois (o `doctor` avisa enquanto existir) |
| `lib/app_update/criterios.dart` | criado uma vez, **do projeto** | critérios de aceite e etapas ([doc 12](12-criterios-de-aceite.md)). O ship nunca sobrescreve, nem com `--force`; o `ship add criterion` só insere acima da marca `// ship:novos-criterios` |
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
