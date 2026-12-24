# 09. Problemas e soluções

Primeiro passo, sempre: `dart run ship:ship doctor`. Ele aponta a maioria dos
problemas de configuração com a correção.

No GitHub: Actions → execução → job vermelho → passo vermelho → leia as
últimas linhas (as mensagens do `ship` começam com `ERRO:`).

## Pipeline: job `build`

| Mensagem | Causa | Solução |
|---|---|---|
| `setup.sh: line 54: unzip: command not found` e `exit code 127` no passo do `flutter-action` | a imagem `windows-latest` daquela execução veio sem `unzip`, que o `flutter-action` usa para descompactar o Flutter | projeto com o kit **antes da 0.3.2**: "Re-run failed jobs" (pode cair numa máquina com `unzip`) ou atualizar o kit. Desde a 0.3.2 o passo "Garantir o unzip" resolve |
| `dist-repo inválido: ""` ... `Crie a VARIÁVEL` | `UPDATE_DIST_REPO` não existe ou foi criada como **secret** | Criar em *Variables* (não *Secrets*). Ver [04](04-github.md#3-variáveis-e-secrets-no-repositório-do-código) |
| `tag v1.2.0 diferente do pubspec (1.1.0)` | tag não bate com `version:` | `ship prepare 1.2.0`, commit, refazer a tag ([06](06-fazer-release.md#refazer-uma-tag-build-falhou-antes-do-publish)) |
| `a tag precisa apontar para um commit da branch main` | tag criada antes do push, ou em outra branch | push na branch padrão e refazer a tag |
| `faltou release-notes/X.Y.Z.json` | notas não commitadas | criar, `check-notes`, commit, refazer a tag |
| `release-notes/...: "urgency" deve ser...` | notas inválidas | `ship check-notes X.Y.Z` localmente |
| `... sem chaves públicas (rode ship keygen)` | arquivo de chaves vazio | `ship keygen`, commit |
| `ship.yaml inválido` | campo errado | `ship doctor` lista todos |
| `release.yml ... chama o kit no commit X, mas o pubspec.lock está em Y` (`ci-check` ou `doctor`) | o kit mudou no `pubspec.lock` (outra tag, `pub get`) e o `release.yml` não foi regerado | `dart run ship:ship add release`, commit, refazer a tag |
| `release.yml chama o kit por "@vX.Y.Z" (formato antigo)` | projeto gerado antes da 0.3.0 | `dart run ship:ship add release` |
| `pubspec.lock sem o ship` / `o ship do pubspec.lock não vem do git do kit` | lock fora do git, ou `dependency_overrides` do kit commitado | `flutter pub get` com o `ship` por git; remova o override; `add release` |
| `Could not find package "ship"` / `dart run ship:ship` falha | `ship` fora do `dev_dependencies`, ou `kit.git`/`kit.ref` errados | `ship add release`; conferir se a tag do kit existe |
| `pub get` falha com `could not find git ref 'v0.1.0'` (ou outra tag) | a tag não existe no repositório do kit (a `v0.1.0` nunca foi publicada) | `kit.ref` com uma tag existente (ex.: `v0.3.0`) e o passo a passo de [10, "Atualizar um projeto"](10-manter-o-kit.md#atualizar-um-projeto) (com o segundo `add release` depois do `pub get`) |
| Falha em "Testes do app" | teste quebrado | `flutter test` localmente |
| `error C2338 ... STL1011` (`<experimental/coroutine>`) | Visual Studio 2026 no GitHub recusa cabeçalho antigo de plugin (ex.: `webview_windows`) | `ship add release` adiciona a definição quando detecta `webview_windows` (direto no pubspec ou transitivo, pelo `pubspec.lock`: rode `flutter pub get` antes). Com outro plugin: a mesma linha no `windows/CMakeLists.txt` ([08](08-referencia-arquivos.md)) |
| `Failed to run ... cppwinrt` | antivírus travando arquivo do build | o script já tenta 3 vezes; rode de novo (Re-run) |
| `EndUpdateResource failed (110)` | antivírus travando o `.exe` do ISCC | o script já compila em pasta temporária; rode de novo |
| `O <app>.exe é da versão X, esperado Y` | build antigo reaproveitado com `-SkipBuild` | rodar sem `-SkipBuild` |
| `Build não encontrado: ...\<binary>.exe` | `app.binary` diferente do `BINARY_NAME` | igualar os dois |
| `Inno Setup 6 (ISCC.exe) não encontrado` (local) | sem Inno Setup | `winget install JRSoftware.InnoSetup --scope user` |
| ISCC: `File not found: setup.extra.iss` | o `installer/setup.extra.iss` foi apagado | `dart run ship:ship add release` recria o modelo (comentado, não muda nada) |
| ISCC com erro numa linha do `setup.extra.iss` | sintaxe do Inno Setup errada nos seus extras | o erro diz a linha; confira a seção no manual do Inno Setup |
| Acentos errados nos atalhos ou no registro vindos do `setup.extra.iss` | arquivo salvo sem BOM | salve em "UTF-8 com BOM" (o `doctor` avisa) |
| `Runtime do Visual C++ não encontrado` (local) | Visual Studio sem C++ | instalar a carga "Desenvolvimento para desktop com C++" |

## Pipeline: job `publish`

| Mensagem | Causa | Solução |
|---|---|---|
| `UPDATE_SIGNING_KEY ausente` | secret não existe (ou nome diferente) | criar o secret ([04](04-github.md)) |
| `a chave do UPDATE_SIGNING_KEY ... NÃO é par` | o secret e `public_keys.json` são de pares diferentes | colar no secret a privada do par certo (`chave-assinatura.local.txt`), **ou** gerar par novo com `ship keygen --replace` (aí precisa novo build e quem já instalou precisa reinstalar) |
| `ASSINATURA INVÁLIDA` | idem (versão antiga do kit) | idem |
| 401/403/404 no `gh release create` | `DIST_TOKEN` vencido, sem *Contents: Read and write* ou de outro repositório | gerar token novo ([04](04-github.md#2-token-dist_token)) |
| `Repository is empty` | repositório de distribuição sem commit | criar um README nele |
| `release already exists` | tentativa anterior criou a release | apagar a release **e a tag** no repositório de distribuição, depois refazer |
| `releases/latest NÃO aponta para esta versão` | outra release marcada como *latest*, ou CDN lenta | conferir em Releases qual é a *Latest*; rodar o job de novo |
| Falha no Firebase | `FIREBASE_SA_KEY` inválida ou sem permissão | ver [07](07-firebase.md). A release **já foi publicada**: os apps descobrem pela checagem normal |

## No app

| Sintoma | Causa provável | Como conferir / resolver |
|---|---|---|
| Rodapé mostra só a versão, sem "Verificar atualização" | atualização desligada: `flutter run`, build sem `-DistRepo`, sem chave pública no asset, ou não é Windows nem Android | log `desktop_updater_flutter: desligado (motivo)` |
| "Não foi possível verificar" | sem internet, firewall, ou repositório de distribuição sem release | abrir `https://github.com/DONO/DIST/releases/latest/download/version.json` (no Android, `version-android.json`) no navegador do aparelho |
| Nunca acha a versão nova | release com versão/build não maior; outro `app_id`/canal; chave do app não é par do secret | conferir `version.json` publicado; `ship doctor` |
| "não passou na verificação de segurança" | assinatura não confere com as chaves embutidas (app construído com outro `public_keys.json`) | instalar manualmente um build com a chave atual |
| Botão "Atualizar agora" desabilitado | critério de aceite recusado (✗), `acknowledge` ou aviso `check` sem "Estou ciente", bateria, rede limitada | o modal lista o motivo em "Antes de atualizar" ([12](12-criterios-de-aceite.md)) |
| Critério sempre "não foi possível verificar" / "não respondeu a tempo" | o `check` lança exceção ou passa do `timeout` (padrão 5 s) | ver o log (`desktop_updater_flutter: critério ...`); tratar o erro dentro do `check` ou aumentar o `timeout` |
| Não foi possível concluir "X" antes de atualizar | a etapa `beforeInstall` "X" lançou exceção; nada foi instalado | corrigir a etapa; "Tentar novamente" roda tudo de novo |
| Instalou mas não reabriu | o instalador falhou ou foi barrado (antivírus, arquivo em uso). O app fechado demais não é a causa: depois de 30 s o instalador segue e o Windows fecha o que sobrou | abrir pelo menu Iniciar; ver `%TEMP%\Setup Log*.txt` |
| "Não foi possível verificar" só na rede da empresa | a rede exige proxy; o app conecta direto (não usa o proxy do Windows) | liberar no firewall os destinos de [15 §8](15-como-funciona.md#8-rede-e-privacidade) |
| Atualização recusada ("não passou na verificação de segurança") logo depois de trocar a chave | o secret foi trocado antes de os apps receberem a pública nova | ver a ordem em [02](02-seguranca.md#troca-planejada-rotação); máquinas que ficaram para trás precisam reinstalar |
| Windows mostra "O Windows protegeu o computador" na 1ª instalação | o instalador não tem certificado de código (Authenticode) | "Mais informações" → "Executar assim mesmo"; ver [16 §4](16-riscos.md#4-instalador-sem-certificado-de-código-authenticode) |
| Duas instalações em "Aplicativos" | `installer_guid` mudou | desinstalar a errada; nunca mude o GUID |
| "Novidades" não apareceu | a instalação falhou e reabriu a versão antiga (descartado de propósito), ou notas vazias | — |
| Abre duas janelas do app | `main.cpp` sem o mutex | `ship doctor` / `ship add release` |
| Mudei `updater.ui` e a aparência não mudou | o `update_ui.dart` é do projeto: o ship não sobrescreve | o modelo novo está em `update_ui_<modo>_example.dart`: copie o que quiser, troque a 1ª linha para `// ship:ui=<modo>` e apague o exemplo ([13](13-interface-personalizada.md)) |
| `Undefined name 'buildUpdateModal'` (ou `appUpdateComponents`, `appUpdateStyle`) no `app_update.dart` | o `app_update.dart` já está no modo novo e o `update_ui.dart` ainda no antigo | passe para o `update_ui.dart` o que o aviso do `add updater` listou (estão no exemplo) |
| Android: problemas da instalação (permissão, cancelamento, "app não instalado", assinatura, aviso do Play Protect) ou versão nova que só aparece ao tocar em "Verificar atualização" | ver a tabela do guia | [18 §9](18-android.md#9-problemas) |
| Android: chave de release perdida, senha esquecida ou chave vazada | troca da chave, com reinstalação em cada aparelho | [18 §10](18-android.md#10-chave-perdida-ou-vazada) |
| Erro de compilação num `switch` do `update_ui.dart` depois de atualizar o kit | o kit ganhou um status ou ação novos, e os `switch` do modelo `custom` não têm caso genérico de propósito | trate o caso novo (veja o `CHANGELOG.md`) |

## Na sua máquina

| Mensagem | Solução |
|---|---|
| `ship: command not found` | adicionar `%LOCALAPPDATA%\Pub\Cache\bin` ao PATH, ou `dart pub global run ship:ship` |
| `keygen`: `... NÃO está no .gitignore` | `ship add release` (adiciona `/chave-assinatura*.txt`) ou `--backup` fora do projeto |
| `keygen`: `já tem N chave(s)` | escolha `--add` (rotação) ou `--replace` ([02](02-seguranca.md#trocar-a-chave)) |
| `android-keygen`: `o projeto não tem a pasta android` | `flutter create --platforms=android .` na pasta do projeto |
| `android-keygen`: `android/key.properties já existe` | o projeto já tem chave, e é ela que os aparelhos instalados aceitam: não troque. Trocar obriga todos a reinstalar ([18 §7](18-android.md#7-primeira-versão-com-a-chave-de-release)). Para trocar mesmo assim (chave perdida ou vazada), siga o [18 §10](18-android.md#10-chave-perdida-ou-vazada) |
| `android-keygen`: `android/key.properties NÃO está no .gitignore` | acrescente `key.properties` ao `android/.gitignore` (o do Flutter já traz) e rode de novo |
| `android-keygen`: `não consigo conferir o .gitignore` / `git não encontrado` | o projeto precisa estar num repositório git, com o git no PATH |
| `android-keygen`: `... está dentro do projeto` / `fica dentro do repositório git` | a chave fica fora de qualquer repositório: `--keystore` com uma pasta fora (o padrão, `chaves-android` na pasta do usuário, já é) |
| `android-keygen`: `... já existe: nunca sobrescrevo uma chave` | já há um `.jks` com esse nome. Se for a chave do projeto, guarde-a e não crie outra. Para outra chave, use outro `--keystore` |
| `android-keygen`: `A senha precisa de 8 caracteres ou mais` / só ASCII sem espaço | o Gradle lê o `key.properties` em ISO-8859-1: use letras sem acento, números e símbolos, sem espaço |
| `android-keygen`: `sem terminal para digitar a senha` | rode num terminal de verdade, ou defina `ANDROID_KEYSTORE_PASSWORD` só nessa sessão |
| `android-keygen`: `keytool não encontrado` | o `keytool` vem com o Java e com o Android Studio: defina `JAVA_HOME` ou use `--keytool <caminho>` |
| `android-keygen`: `o keytool falhou` | a mensagem do `keytool` vem junto. Nada foi gravado no projeto: corrija e rode de novo |
| `prepare`: `o build (N) precisa ser maior` | o build já está à frente: use `--build` com um número maior |
| `~ substituído ... (havia edição sua)` / perdi uma mudança num gerado | os gerados são sempre substituídos (sem `.bak`): `git diff` mostra o que mudou; leve para o `ship.yaml` ou os arquivos seus ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)). Antes do próximo `add`, o `doctor` avisa quais gerados têm edição |
| PowerShell: erro estranho em `#` ou `param` no `.ps1` | arquivo salvo com BOM duplicado/sem BOM por um editor: `ship doctor` detecta; `ship add release` regrava |
| `doctor`: `kit.ref "v0.1.0": essa tag nunca foi publicada` | `kit.ref: v` + a versão atual no `ship.yaml`, `flutter pub get`, `add release` (de novo, para prender o workflow ao lock) e `add updater` |
| `doctor`: `<pacote> por path: (...)` | o projeto usa uma cópia do kit. Troque a linha por `git` com o `kit.ref` (o `add release`/`add updater` regravam), apague a cópia, `flutter pub get`, e leve a personalização para os arquivos seus ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)) |
| `doctor`: `<pacote> em dependency_overrides` | só para testar o kit localmente; remova antes da release e rode `flutter pub get` |
| `doctor`: `desktop_updater direto nas dependências` | remova a linha: ele já vem pelo `desktop_updater_flutter` |
| `doctor`: `app_update.dart de versão antiga do kit` | `add updater --dry-run`; leve o que você tinha mudado no `app_update.dart` para o `settings.dart` (criado pelo `add`) e rode `add updater` |
| `doctor`: `appUpdateTexts.xxx em lib/...` / `The getter 'newWorkBlocked' isn't defined for the type 'UpdateTexts Function(BuildContext)'` | desde a 0.3.0 os textos são função: `appUpdateTexts(context).xxx`, importando o `settings.dart` ([05 §4](05-integrar-no-app.md#4-textos-aparelho-e-armazenamento-settingsdart)) |
| `doctor`: `.../settings.dart não existe` | `add updater` cria o modelo |
| `doctor`: `app_update.dart não usa os nomes do projeto` (ex.: depois de renomear `ajustes.dart`/`criterios.dart` ou os símbolos à mão) | `add updater`: ele lê os nomes que o projeto tem e regera o `app_update.dart` com eles ([05](05-integrar-no-app.md)) |
| `doctor`: `nomes de até a 0.4.0 em uso` | só informação: funcionam. Para passar aos nomes novos (`settings.dart`, `criteria.dart`, `acceptanceCriteria`, `stages`), renomeie arquivos e símbolos e rode `add updater` |
| `doctor`: `modo custom com aparência que ainda vem do kit` | o `update_ui.dart` `custom` de até a 0.4.0 usa `s.icons`, `.tone(`, `UpdatePulse` ou `.resolve(context)`; traga as partes do modelo novo ([13 §5](13-interface-personalizada.md#o-que-é-do-kit-e-o-que-é-do-projeto-no-custom)) |
| `add criterion`: `não achei onde inserir` | o arquivo de critérios não tem a marca `// ship:new-criteria` nem uma lista `final X = <UpdateCriterion>[` sem recuo, terminando em `];` (e com o último item terminado em `,`): cole o trecho impresso |
| `manifest`: `--base-url só aceita endereço local` | o `--base-url` é só para o ensaio: use `http://127.0.0.1:<porta>` ou `http://localhost:<porta>`; para publicar, `--dist-repo` |
| `sign`: `não achei a chave privada em ...` | o `--key-file` aceita o `.txt` do `keygen` (linha depois de "PRIVADA") ou um arquivo só com a chave |
| `running scripts is disabled on this system` | política do PowerShell: `powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1` |
