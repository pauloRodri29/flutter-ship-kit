# 11. Referência do CLI (`ship`)

```
ship <comando> [opções]
dart run ship:ship <comando> [opções]     # dentro do projeto (mesma versão do pipeline)
ship <comando> --help                     # ajuda de cada comando
```

**Opções comuns:** `--root <pasta>` (raiz do projeto; padrão: pasta atual).
Comandos que gravam aceitam `--dry-run` (mostra sem gravar). Arquivos
gerados são sempre substituídos, mesmo editados (sem `.bak`; o aviso final
lista os que tinham edição sua). `--force` ainda é aceito, mas não tem
efeito ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).

**`ship --version`:** a 1ª linha é a versão do `ship` em execução (só o
número, para scripts). Dentro de um projeto com o `ship` no
`pubspec.lock`, a 2ª linha diz o kit que o projeto usa:
`kit do projeto (pubspec.lock): v0.3.0, commit 1a2b3c4` (ou "por path"
com `dependency_overrides`). Se as duas versões diferem, você está rodando
um `ship` global diferente do projeto: use `dart run ship:ship`.

**Códigos de saída:** `0` ok · `1` erro esperado (mensagem `ERRO:` no stderr,
sem stack trace) · `64` uso errado (opção faltando/inválida).

**Segredos:** só `UPDATE_SIGNING_KEY`, sempre por variável de ambiente.
Nenhum comando imprime a chave privada.

---

## init

Cria o `ship.yaml` detectando o projeto.

| Entrada | Descrição |
|---|---|
| `--name`, `--id`, `--publisher` | nome exibido, app_id, publicador |
| `--state` | `mobx` \| `getx` \| `bloc` \| `provider` \| `none` |
| `--language` | idioma do instalador |
| `--flutter-version` | versão do Flutter no CI |
| `--kit-git`, `--kit-ref` | repositório e tag do kit |
| `--yes` / `-y` | não pergunta: usa opções e padrões |
| lê | `pubspec.yaml` (nome, versão, dependências), `windows/CMakeLists.txt` (`BINARY_NAME`), `git remote origin`, `flutter --version` |

| Saída | |
|---|---|
| cria | `ship.yaml` (nunca sobrescreve; se existir, avisa e sai com 0) |
| gera | `windows.installer_guid` aleatório, `windows.mutex` = `<Nome>.SingleInstance` |
| recusa | valores inválidos (não grava nada e lista os erros) |

## add release

Instalador, pipeline, notas, chaves e ajustes no runner Windows.

| Entrada | `ship.yaml` (todo), `pubspec.yaml`, `windows/`, `git` (branch padrão) |
|---|---|
| Cria/atualiza | `.github/workflows/release.yml` (chama o workflow do kit `@<commit do ship no pubspec.lock> # <tag>`: o `windows-release.yml` ou, com `android.enabled`, o `app-release.yml`), `installer/setup.iss`, `installer/build_installer.ps1`, `.ship/generated.json` |
| Com `android.enabled` | só cria `android/app/src/debug/res/xml/network_security_config.xml` (HTTP só para `127.0.0.1`, para o ensaio) e liga no `android/app/src/debug/AndroidManifest.xml` ([18](18-android.md)) |
| Sem o `ship` no `pubspec.lock` | grava o resto, **pula só o `release.yml`** e sai com código `1` ("rode `flutter pub get` e depois `add release`"). Com o `ship` por `path:` (override), mantém o commit que já está no `release.yml` e avisa |
| Só cria | `installer/setup.extra.iss` (extras do instalador, seu; UTF-8 com BOM), `release-notes/_modelo.json`, `release-notes/README.md`, `assets/update/public_keys.json` |
| Altera | `pubspec.yaml` (dev_dependency `ship`, asset das chaves), `windows/runner/main.cpp` (mutex), `windows/CMakeLists.txt` (só com `webview_windows`), `.gitignore` |
| Avisa | `app.binary` ≠ `BINARY_NAME`; `main.cpp` com outro mutex; gerado com edição sua substituído (`git diff` mostra o que mudou) |
| Erro | `ship.yaml` inválido; `kit.git` fora do GitHub; não é projeto Flutter |

Detalhes de cada arquivo: [08-referencia-arquivos.md](08-referencia-arquivos.md).

## add updater

Integração no app para `updater.state`.

| Entrada | `ship.yaml` (`app`, `updater`, `release.public_keys`, `kit`), `pubspec.yaml` |
|---|---|
| Cria/atualiza | `<updater.dir>/app_update.dart` (com `style:` e os argumentos do modo `updater.ui`; importa e usa os nomes que o projeto tem: `settings.dart`/`criteria.dart`, ou os de até a 0.4.0, `ajustes.dart`/`criterios.dart`, e os símbolos declarados no arquivo de critérios) e o arquivo da gerência de estado |
| Cria (só se não existir) | `<updater.dir>/settings.dart` (textos, aparelho e armazenamento; o `app_update.dart` lê dele), `<updater.dir>/criteria.dart` e `<updater.dir>/update_ui.dart` (modelo do modo `updater.ui`: `default` = tokens comentados; `components` = cada peça em esqueleto; `custom` = modal, "Novidades" e rodapé completos) |
| Grava ao trocar de modo | `<updater.dir>/update_ui_<modo>_example.dart`, quando o `update_ui.dart` existe com outra marca `// ship:ui=` (o seu não é tocado) |
| Altera | `pubspec.yaml` (dependência `desktop_updater_flutter`, asset das chaves) |
| Imprime | o trecho para o `main.dart` (o ship não edita o seu) e onde fica a aparência |
| Informa | nomes de até a 0.4.0 em uso (funcionam; diz como passar aos novos) |
| Avisa | pacote da gerência de estado ausente no pubspec; troca de modo (copie do exemplo, troque a 1ª linha e apague o exemplo; lista os símbolos que o `update_ui.dart` precisa ter) |

## add criterion `<id>`

Esqueleto de critério de aceite em `<updater.dir>/criteria.dart` (ou no
`criterios.dart` de até a 0.4.0)
([doc 12](12-criterios-de-aceite.md)).

| Entrada | Descrição |
|---|---|
| `<id>` | minúsculas, números e `_`, começando por letra (ex.: `fila_vazia`) |
| `--label "Texto"` | texto no modal (padrão `TODO: <id>`) |
| `--dry-run` | mostra o que faria |

| Saída | |
|---|---|
| altera | o arquivo de critérios: insere o esqueleto acima de `// ship:new-criteria` (ou da marca antiga `// ship:novos-criterios`), mantendo CRLF/LF |
| sem a marca | insere antes do `];` que fecha a lista de critérios (declarada sem recuo), se o último item terminar em `,` |
| sem marca nem lista reconhecível | avisa e imprime o trecho para colar (código 0) |
| Erro 1 | `criteria.dart` não existe (rode `ship add updater`); id já usado (linhas comentadas não contam) |
| Erro 64 | id inválido ou ausente |

## keygen

Novo par Ed25519.

| Entrada | Descrição |
|---|---|
| `--replace` | troca todas as públicas pela nova |
| `--add` | acrescenta a nova (rotação) |
| `--backup <arquivo>` | onde gravar o par (padrão `chave-assinatura.local.txt`) |
| `--[no-]clipboard` | copiar a privada para a área de transferência (padrão: sim, se houver terminal) |

| Saída | |
|---|---|
| altera | `release.public_keys` (lista `keys`) |
| cria/sobrescreve | o `--backup` com pública e **privada** |
| área de transferência | a privada; espera Enter e limpa |
| terminal | só a pública |
| Erro | lista não vazia sem `--add`/`--replace`; `--backup` dentro do projeto e não ignorado pelo git; git ausente com backup dentro do projeto |

## android-keygen

Chave de release do Android. Roda no computador de quem cuida das releases.

| Entrada | Descrição |
|---|---|
| senha | digitada duas vezes, sem aparecer; sem terminal, da variável `ANDROID_KEYSTORE_PASSWORD`. Mínimo 8 caracteres, ASCII sem espaço. Vale para o `.jks` e para a chave |
| `--keystore <arquivo.jks>` | onde criar (padrão: `chaves-android/<projeto>-release.jks` na pasta do usuário) |
| `--alias <nome>` | padrão `release` |
| `--dname <dono>` | padrão `CN=<app.name>` (ou o nome do pacote, sem `ship.yaml`) |
| `--keytool <caminho>` | padrão: `JAVA_HOME`, PATH ou o Java do Android Studio |
| `--[no-]clipboard` | copiar o `.jks` em base64 (padrão: sim, se houver terminal) |

| Saída | |
|---|---|
| cria | o `.jks` (RSA 4096, PKCS12, validade de 10000 dias) e `android/key.properties` |
| terminal | a impressão SHA-256 e os secrets a cadastrar; **nunca** a senha |
| área de transferência | o `.jks` em base64; espera Enter e limpa |
| Erro | sem a pasta `android`; `key.properties` já existe ou fora do `.gitignore`; `.jks` dentro do projeto ou de um repositório git, ou já existente; senha fraca; `keytool` não encontrado. O que fazer em cada um: [09](09-problemas.md#na-sua-máquina) |

Chave perdida, senha esquecida ou chave vazada: [18 §10](18-android.md#10-chave-perdida-ou-vazada).

## doctor

Confere tudo; não grava nada.

| Confere | |
|---|---|
| configuração | `ship.yaml`, `version: X.Y.Z+N` |
| Windows | pasta, `BINARY_NAME`, mutex no `main.cpp`, definição de coroutine (com `webview_windows`) |
| instalador | `AppId` e mutex do `setup.iss` iguais ao `ship.yaml`; `.ps1` com exatamente 1 BOM; `setup.iss` com o `#include` do `setup.extra.iss` (aviso se faltar), `setup.extra.iss` existente (erro se faltar) e com 1 BOM (aviso) |
| pipeline | `kit.ref` é uma tag `vX.Y.Z` (branch ou commit: aviso "fora de uma versão do kit"; `v0.1.0`, que nunca foi publicada: erro); kit do `pubspec.lock` na mesma tag do `kit.ref` (aviso); `release.yml` existe e chama o kit **no commit do `ship` do lock** (erro se diferente, sem lock ou no formato antigo `@tag`; aviso com override por `path:`) |
| chaves | ≥ 1 pública válida; com `UPDATE_SIGNING_KEY` definida, se é par |
| pubspec | asset das chaves, `ship`, `desktop_updater_flutter`, pacote da gerência; pacotes do kit fora da tag: `path:` (cópia do kit), `dependency_overrides` ou `desktop_updater` direto (avisos) |
| ajustes | depois do `add updater`: `app_update.dart` de versão antiga, sem o `settings.dart` (aviso); `settings.dart` ausente (erro); `app_update.dart` que não usa os nomes de arquivo e de símbolo do projeto (aviso); nomes de até a 0.4.0 em uso (informação); `appUpdateTexts.xxx` no código do app (erro com o `app_update.dart` novo, que não compila; aviso com o antigo) |
| aparência | depois do `add updater`: `update_ui.dart` existe, tem a marca `// ship:ui=` e ela bate com `updater.ui`; nenhum `update_ui_*_example.dart` esquecido (só avisos); no modo `custom`, aparência que ainda vem do kit: `s.icons`, `.tone(`, `UpdatePulse` ou `.resolve(context)` (aviso, [doc 13](13-interface-personalizada.md#o-que-é-do-kit-e-o-que-é-do-projeto-no-custom)) |
| gerados | algum arquivo gerado editado à mão (hash diferente do `.ship/generated.json`): aviso "será substituído no próximo `add`" |
| Android | só com `android.enabled` ([18](18-android.md)): um Gradle só em `android/app` (erro com os dois); release com a chave do `key.properties` e volta para debug sem ele (erro: só debug; aviso: sem a volta, o build do pipeline pode falhar); `versionCode` fixo (erro); `usesCleartextTraffic` no manifesto principal (erro); configuração de rede do ensaio no debug (aviso se faltar); `key.properties`, `*.jks` ou `*.keystore` no git (erro) |
| notas | modelo e notas da versão atual |
| git | remote; nenhum `chave-assinatura*`/`*.private` versionado; `.txt` da chave esquecido no projeto; `.gitignore` |

Saída: `[ok]`, `[!]` (aviso), `[ERRO]` com `→ correção`. Código `1` se houver erro.

## prepare `X.Y.Z`

| Entrada | `X.Y.Z` (sem `v`), `--build N` (padrão: atual + 1), `--dry-run` |
|---|---|
| Altera | `pubspec.yaml` → `version: X.Y.Z+N` |
| Só cria | `release-notes/X.Y.Z.json` (do `_modelo.json`) |
| Imprime | os comandos de commit e tag (não os executa) |
| Erro | versão menor que a atual; build não maior que o atual |

## check-notes `X.Y.Z`

Valida `release-notes/X.Y.Z.json`: `urgency`, `auto_open` (booleano),
`notes` (lista não vazia), `warnings` (`level` + `text`),
`min_supported_version` (≤ versão), `platforms` (opcional: `windows` e/ou `android`), sem campos desconhecidos. Lista todos os
erros.

## manifest

| Entrada | Descrição |
|---|---|
| `--version X.Y.Z`, `--build N` | versão |
| `--installer-x64 <arquivo>` | instalador (calcula tamanho e SHA-256) |
| `--installer-android <arquivo>` | `.apk` já assinado, na chave `android` do manifesto ([18](18-android.md)). Um manifesto por plataforma: informe **um** dos dois |
| `--dist-repo DONO/NOME` | monta a URL `https://github.com/DONO/NOME/releases/download/vX.Y.Z/<arquivo>` |
| `--base-url http://127.0.0.1:<porta>` | **só ensaio**: no lugar do `--dist-repo`, monta `<base>/download/vX.Y.Z/<arquivo>`. Só aceita `127.0.0.1` ou `localhost`, e avisa que o manifesto não pode ser publicado ([15 §10](15-como-funciona.md#10-ensaio-local--rehearsalurl)) |
| `--out` | padrão `dist/version.json` (Windows) ou `dist/version-android.json` (Android) |
| lê | `app.id`, `release.channel`, `release.notes_history`, `release-notes/X.Y.Z.json` e as notas anteriores, as tags `vX.Y.Z` do git |

Saída: o manifesto da plataforma (JSON indentado + `\n`; esses bytes exatos são assinados).
Recusa os dois instaladores juntos e uma plataforma fora do `platforms` das notas.

Com notas anteriores, o manifesto ganha o campo `history` (as versões
lançadas antes desta para a mesma plataforma, até `release.notes_history`; ver
[06](06-fazer-release.md#histórico-de-versões)). Avisa, sem falhar: nota
antiga inválida (fica de fora), nenhuma tag no git (usa todas as notas) e
histórico cortado por tamanho.

## sign

| Entrada | `UPDATE_SIGNING_KEY` (ambiente), `--manifest` (padrão `dist/version.json`), `release.public_keys`; **só ensaio**: `--key-file <arquivo>` lê a privada do `.txt` do `keygen` (ou de um arquivo só com a chave) em vez da variável |
|---|---|
| Saída | `<manifesto>.sig` (base64); imprime a pública usada |
| Erro | variável ausente/inválida; `--key-file` inexistente ou sem a chave; **chave não é par de nenhuma pública do projeto** (os apps rejeitariam) |

## verify

| Entrada | `--manifest`, `--keys` (padrão `release.public_keys`) |
|---|---|
| Saída | `Assinatura OK` ou erro `ASSINATURA INVÁLIDA` (mesma verificação do app) |

## public-key

Imprime **só** a pública da privada em `UPDATE_SIGNING_KEY`. Para conferir
qual chave está num secret sem expô-la.

## ci-check

Primeiro passo do pipeline (rode local para simular).

| Entrada | Descrição |
|---|---|
| `--tag vX.Y.Z` | `github.ref_name` |
| `--dist-repo` | `vars.UPDATE_DIST_REPO` |
| `--default-branch` | se informado, exige a tag num commit dessa branch (`git merge-base`) |
| `--github-output <arquivo>` | onde escrever as saídas (`$GITHUB_OUTPUT`) |

| Confere | tag = pubspec (`X.Y.Z+N`), `dist-repo` válido, branch, ≥ 1 chave pública, notas existem e são válidas; com `android.enabled`, o Gradle existe e usa o build do pubspec como `versionCode` — **todos os erros de uma vez**. Notas **anteriores** inválidas só geram AVISO (ficam fora do histórico) |
|---|---|
| Saídas | `version`, `build`, `setup`, `windows` e `android` (`true`/`false`: a versão sai para a plataforma, conforme `platforms` das notas), `android_enabled`, `apk` (nome do `.apk`, vazio quando a versão não sai para o Android), `notes`, `channel`, `app_name`, `rtdb_path`, `dart_packages` |

## build `[apk|appbundle|ipa]`

Build local de Android ou iOS, **sem publicar**. Não precisa de `ship.yaml`.
Guia: [17-build-mobile.md](17-build-mobile.md).

| Entrada | Descrição |
|---|---|
| `apk`, `appbundle`, `ipa` | formato (padrão `apk`; sem argumento, pergunta). `ipa` só no macOS |
| `--type major\|minor\|patch\|build` | tipo da versão (padrão `patch`; `build` = só o +N, build de teste) |
| `--set-version X.Y.Z` | versão exata em vez do tipo; ≥ atual, o build sobe sozinho |
| `--name <nome>` | nome do arquivo final (padrão: `name` do pubspec; sem a opção, pergunta). Aceita espaço e acento |
| `--reason`, `--change` (repetível) | motivo e alterações do histórico |
| `--history <arquivo>` | padrão `docs/historico-versoes.md` (criado na 1ª build) |
| `--out <pasta>` | padrão `release-project` (posta no `.gitignore`) |
| `--dart-define-from-file`, `--split-per-abi` | repassados ao `flutter build` |
| `--[no-]obfuscate` | padrão ligado; símbolos em `<out>/<versão>/symbols` |
| `--allow-debug-signing` | aceita a chave de debug do Android numa versão de entrega |
| `--yes`, `--commit` | sem perguntas; com `--commit`, faz commit e a tag `<plataforma>/<versão>` |
| `--dry-run` | mostra a versão e a entrada, sem gerar nem gravar |

| Altera (só depois de a build dar certo) | `pubspec.yaml`, o histórico, `.gitignore` |
|---|---|
| Cria | `<out>/<X.Y.Z+N>/`: `<nome>-<X.Y.Z+N>[-<abi>].<ext>`, `.sha256`, `NOTAS.md`, `symbols/` |
| Erro | histórico ≠ pubspec; versão menor; chave de debug numa entrega; `ipa` fora do Mac; pasta da versão já existe; `--yes` sem motivo ou alterações; `--name` com caractere proibido; build falhou (texto guardado em `.dart_tool/ship/build_draft.json`) |
