# 03. ship.yaml

Configuração única do projeto, na raiz. Lida pelo CLI (`ship`), pelos
arquivos gerados e pelo pipeline (`ship ci-check`). Criada pelo `ship init`.

**Depois de editar**, rode `dart run ship:ship add release` (e `add updater`)
para atualizar os arquivos gerados, e `ship doctor` para conferir.

Erros de validação aparecem **todos de uma vez**, com o campo e o formato
esperado.

## Exemplo completo

```yaml
ship: 1

app:
  name: Meu App
  id: com.empresa.meu_app
  binary: meu_app
  publisher: Empresa Ltda
  data_folder: com.empresa.meu_app

windows:
  installer_guid: 2270783E-5F18-45CC-BDB1-486292264365
  mutex: MeuApp.SingleInstance
  language: brazilianportuguese

release:
  flutter_version: 3.41.4
  channel: stable
  architectures: [x64]
  notes_dir: release-notes
  notes_history: 10
  public_keys: assets/update/public_keys.json
  dart_packages: []
  firebase_rtdb_path: ''

updater:
  state: provider
  dir: lib/app_update
  ui: default

kit:
  git: https://github.com/pauloRodri29/flutter-ship-kit.git
  ref: v0.7.0
```

## Campos

Legenda da coluna **Mudar depois?**: ✅ livre · ⚠️ com cuidado · ⛔ nunca
depois da 1ª release.

### `ship`

| Campo | Obrigatório | Valor | Mudar depois? |
|---|---|---|---|
| `ship` | sim | `1` (formato do arquivo) | só quando o kit pedir |

### `app`

| Campo | Obrigatório | Formato | Efeito | Mudar depois? |
|---|---|---|---|---|
| `name` | sim | até 60 caracteres, sem `" < > \| : * ? \ /` | nome no instalador, menu Iniciar, título do modal; sem espaços vira o prefixo do instalador (`MeuApp-Setup-1.0.0.exe`) | ⚠️ muda a pasta de instalação (`%LOCALAPPDATA%\Programs\<name>`): versões instaladas continuam na pasta antiga |
| `id` | sim | minúsculo com pontos: `com.empresa.app` | `app_id` do manifesto; o app recusa manifesto de outro id | ⛔ apps instalados param de aceitar as atualizações |
| `binary` | sim | igual ao `BINARY_NAME` de `windows/CMakeLists.txt` | nome do `.exe` que o instalador copia e abre | ⚠️ mude nos dois lugares juntos |
| `publisher` | sim | sem aspas | "Publicador" em Aplicativos instalados | ✅ |
| `data_folder` | sim | letras, números, `.`, `-`, espaço | pasta do kit em `%LOCALAPPDATA%` (downloads e estado do "Lembrar mais tarde"/"Novidades") | ⚠️ perde só o estado do kit |

### `windows`

| Campo | Obrigatório | Formato | Efeito | Mudar depois? |
|---|---|---|---|---|
| `installer_guid` | sim | GUID em MAIÚSCULAS, sem chaves | `AppId` do Inno Setup: é como o Windows reconhece "o mesmo programa" | ⛔ instala outro programa em paralelo |
| `mutex` | sim | letras, números, `.`, `-` | instância única no `main.cpp` e detecção do app aberto no instalador | ⚠️ rode `add release` (o `main.cpp` já existente precisa ser ajustado à mão: o ship só avisa) |
| `language` | não (`brazilianportuguese`) | `brazilianportuguese`, `english`, `portuguese`, `spanish` | idioma do instalador | ✅ |

### `release`

| Campo | Obrigatório | Formato | Efeito | Mudar depois? |
|---|---|---|---|---|
| `flutter_version` | sim | `X.Y.Z` | versão do Flutter no GitHub Actions (vai para o `release.yml`) | ✅ rode `add release` |
| `channel` | não (`stable`) | minúsculo | canal no manifesto; app e release precisam bater | ⚠️ apps de um canal ignoram releases de outro |
| `architectures` | não (`[x64]`) | `[x64]` | arquiteturas do instalador (ARM roda o x64 por emulação) | — |
| `notes_dir` | não (`release-notes`) | caminho relativo | pasta das notas de versão | ✅ mova os arquivos junto |
| `notes_history` | não (`10`) | número de 0 a 50 | quantas versões anteriores entram no `history` do manifesto, para o modal mostrar o que mudou nas versões puladas; `0` desliga. Ver [06](06-fazer-release.md#histórico-de-versões) | ✅ |
| `public_keys` | não (`assets/update/public_keys.json`) | caminho relativo | chaves públicas: asset do app e conferência no pipeline | ⚠️ mova o arquivo e rode `add release` |
| `dart_packages` | não (`[]`) | lista de caminhos | pacotes Dart puros do projeto testados no pipeline (`dart test`) | ✅ |
| `firebase_rtdb_path` | não (`''`) | `a/b/c` | caminho do aviso em tempo real; vazio desliga. Ver [07-firebase.md](07-firebase.md) | ✅ |

Caminhos: relativos à raiz, com `/`, sem `..` e sem espaço.

### `android`

| Campo | Obrigatório | Valores | Efeito | Mudar depois? |
|---|---|---|---|---|
| `enabled` | não (`false`) | `true`, `false` | o `.apk` (`<app.name>-<versão>.apk`) sai na mesma release do Windows e o app Android se atualiza pelo app, com a confirmação do usuário. O `add release` gera o workflow `app-release.yml` e o HTTP do ensaio só no debug; o `doctor` e o `ci-check` conferem o Gradle. Guia: [18-android.md](18-android.md) | ✅ rode `add release` (exige a chave de release do Android nos secrets) |

### `updater`

| Campo | Obrigatório | Valores | Efeito |
|---|---|---|---|
| `state` | não (`none`) | `mobx`, `getx`, `bloc`, `provider`, `none` | arquivo de integração gerado pelo `add updater` |
| `dir` | não (`lib/app_update`) | dentro de `lib/` | onde ficam os arquivos de integração |
| `ui` | não (`default`) | `default`, `components`, `custom` | nível de personalização da interface: modelo do `update_ui.dart` e argumentos no `app_update.dart` ([doc 13](13-interface-personalizada.md)). Mudar depois: o `update_ui.dart` (seu) não é tocado; o modelo novo vai para `update_ui_<modo>_example.dart` |

### `kit`

| Campo | Obrigatório | Formato | Efeito |
|---|---|---|---|
| `git` | não (padrão: `https://github.com/pauloRodri29/flutter-ship-kit.git`, o `kitDefaultGit` do `ship`) | URL `https://github.com/...` | de onde vêm os pacotes e o workflow reutilizável |
| `ref` | não (padrão: a versão do `ship` em uso, ex.: `v0.7.0`) | tag do kit `vX.Y.Z`; branch ou commit só para testar (o `doctor` avisa) | versão do kit usada no pubspec e no `release.yml` |

O `ref` precisa ser uma **tag que existe** no repositório do kit: com uma que
não existe, o `flutter pub get` falha. A `v0.1.0` nunca foi publicada. Uma
branch (`main`) também é aceita, mas o projeto passa a receber qualquer
commit do kit sem aviso, e quem escreve no kit passa a controlar o seu
pipeline ([16](16-riscos.md#2-raízes-de-confiança)). Use branch só para
testar.

Para atualizar o kit no projeto: [10-manter-o-kit.md](10-manter-o-kit.md#atualizar-um-projeto).

## Valores que NÃO ficam no ship.yaml

São do GitHub, configurados uma vez ([04-github.md](04-github.md)):

| Nome | Tipo no GitHub | Conteúdo |
|---|---|---|
| `UPDATE_DIST_REPO` | **variável** | `DONO/NOME` do repositório de distribuição |
| `FIREBASE_RTDB_URL` | variável (opcional) | `https://<projeto>-default-rtdb.firebaseio.com` |
| `UPDATE_SIGNING_KEY` | **secret** | chave privada |
| `DIST_TOKEN` | **secret** | token com escrita no repositório de distribuição |
| `FIREBASE_SA_KEY` | secret (opcional) | JSON da conta de serviço do Firebase |
