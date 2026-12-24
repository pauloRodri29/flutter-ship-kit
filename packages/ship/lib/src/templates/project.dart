/// Arquivos do projeto: ship.yaml, workflow que chama o kit, notas de versão.
library;

const shipYamlTemplate =
    r'''# Configuração do flutter-ship-kit. Referência: @@kit_docs@@/03-ship-yaml.md
# Depois de mudar, rode: dart run ship:ship add release  (atualiza os gerados)
ship: 1

app:
  # Nome exibido (instalador, menu Iniciar, título do modal).
  name: @@app_name@@
  # Identificador do app no manifesto. NUNCA mude depois da 1ª release:
  # instalações antigas rejeitam manifesto com outro id.
  id: @@app_id@@
  # Nome do .exe: igual ao BINARY_NAME do windows/CMakeLists.txt.
  binary: @@binary@@
  publisher: @@publisher@@
  # Pasta dos dados do kit em %LOCALAPPDATA% (downloads e estado).
  data_folder: @@data_folder@@

windows:
  # AppId do Inno Setup. NUNCA mude: trocar instala outro programa em paralelo.
  installer_guid: @@installer_guid@@
  # Mutex de instância única (main.cpp e instalador usam o mesmo).
  mutex: @@mutex@@
  # brazilianportuguese | english | portuguese | spanish
  language: @@language@@

release:
  # Versão do Flutter usada no GitHub Actions.
  flutter_version: @@flutter_version@@
  channel: stable
  architectures: [x64]
  notes_dir: release-notes
  # Versões anteriores mostradas junto com a nova no modal (0 desliga).
  notes_history: 10
  # Chaves PÚBLICAS de assinatura (asset do app e conferência no pipeline).
  public_keys: assets/update/public_keys.json
  # Pacotes Dart puros do projeto para testar no pipeline (dart test).
  dart_packages: []
  # Aviso em tempo real pelo Firebase RTDB (vazio = desligado).
  # Ex.: releases/@@binary@@/stable. Ver @@kit_docs@@/07-firebase.md
  firebase_rtdb_path: ''

android:
  # true: o .apk sai na mesma release do Windows e o app Android se atualiza
  # pelo app (o usuário confirma a instalação). Exige a chave de release do
  # Android nos secrets. Guia: @@kit_docs@@/18-android.md
  enabled: false

updater:
  # mobx | getx | bloc | provider | none
  state: @@state@@
  # Pasta da integração gerada por "ship add updater".
  dir: lib/app_update
  # Aparência: default (tokens) | components (peças suas) | custom (do zero).
  # Guia: @@kit_docs@@/13-interface-personalizada.md
  ui: default

kit:
  git: @@kit_git@@
  ref: @@kit_ref@@
''';

const callerWorkflowTemplate =
    r'''# Release Windows com atualização interna (flutter-ship-kit).
# Gerado por "ship add release": os valores vêm do ship.yaml.
#
# Para publicar (@@kit_docs@@/06-fazer-release.md):
#   1. dart run ship:ship prepare X.Y.Z   (versão + notas)
#   2. commit + push na @@default_branch@@
#   3. git tag vX.Y.Z && git push origin vX.Y.Z
#
# Configuração no GitHub (uma vez): @@kit_docs@@/04-github.md
name: Release

on:
  push:
    tags: ['v*.*.*']

permissions:
  contents: read

concurrency:
  group: release
  cancel-in-progress: false

jobs:
  release:
    # Preso ao commit do ship no pubspec.lock (o comentário é a tag): o
    # pipeline roda o mesmo kit que o projeto usa. Mude o kit.ref no
    # ship.yaml e rode "ship add release", nunca à mão.
    uses: @@kit_repo@@/.github/workflows/windows-release.yml@@@kit_sha@@ # @@kit_ref@@
    with:
      flutter-version: '@@flutter_version@@'
      # VARIÁVEIS do repositório (Settings > Secrets and variables > Actions >
      # Variables), não secrets.
      dist-repo: ${{ vars.UPDATE_DIST_REPO }}
      rtdb-url: ${{ vars.FIREBASE_RTDB_URL }}
    secrets:
      UPDATE_SIGNING_KEY: ${{ secrets.UPDATE_SIGNING_KEY }}
      DIST_TOKEN: ${{ secrets.DIST_TOKEN }}
      FIREBASE_SA_KEY: ${{ secrets.FIREBASE_SA_KEY }}
''';

/// Workflow do projeto com Android (`android.enabled: true`): chama o
/// `app-release.yml` do kit, que publica o `.exe` e o `.apk` na mesma release.
const callerAppWorkflowTemplate =
    r'''# Release Windows + Android com atualização interna (flutter-ship-kit).
# Gerado por "ship add release": os valores vêm do ship.yaml.
#
# Para publicar (@@kit_docs@@/06-fazer-release.md):
#   1. dart run ship:ship prepare X.Y.Z   (versão + notas)
#   2. commit + push na @@default_branch@@
#   3. git tag vX.Y.Z && git push origin vX.Y.Z
#
# Configuração no GitHub (uma vez): @@kit_docs@@/04-github.md e
# @@kit_docs@@/18-android.md (chave de release do Android).
name: Release

on:
  push:
    tags: ['v*.*.*']

permissions:
  contents: read

concurrency:
  group: release
  cancel-in-progress: false

jobs:
  release:
    # Preso ao commit do ship no pubspec.lock (o comentário é a tag): o
    # pipeline roda o mesmo kit que o projeto usa. Mude o kit.ref no
    # ship.yaml e rode "ship add release", nunca à mão.
    uses: @@kit_repo@@/.github/workflows/app-release.yml@@@kit_sha@@ # @@kit_ref@@
    with:
      flutter-version: '@@flutter_version@@'
      # VARIÁVEIS do repositório (Settings > Secrets and variables > Actions >
      # Variables), não secrets.
      dist-repo: ${{ vars.UPDATE_DIST_REPO }}
      rtdb-url: ${{ vars.FIREBASE_RTDB_URL }}
      android-cert-sha256: ${{ vars.ANDROID_CERT_SHA256 }}
    secrets:
      UPDATE_SIGNING_KEY: ${{ secrets.UPDATE_SIGNING_KEY }}
      DIST_TOKEN: ${{ secrets.DIST_TOKEN }}
      FIREBASE_SA_KEY: ${{ secrets.FIREBASE_SA_KEY }}
      ANDROID_KEYSTORE_BASE64: ${{ secrets.ANDROID_KEYSTORE_BASE64 }}
      ANDROID_KEYSTORE_PASSWORD: ${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
      ANDROID_KEY_ALIAS: ${{ secrets.ANDROID_KEY_ALIAS }}
      ANDROID_KEY_PASSWORD: ${{ secrets.ANDROID_KEY_PASSWORD }}
''';

/// Configuração de rede do build de DEBUG do Android: libera HTTP só para o
/// servidor local do ensaio (`adb reverse`). O release não usa este arquivo.
const androidDebugNetworkConfigPath =
    'android/app/src/debug/res/xml/network_security_config.xml';
const androidDebugNetworkConfig = '''<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado pelo flutter-ship-kit (ship add release). SÓ NO BUILD DE DEBUG:
     libera HTTP para o servidor local do ensaio da atualização
     (adb reverse tcp:8787 tcp:8787). O release continua só com HTTPS. -->
<network-security-config>
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">127.0.0.1</domain>
        <domain includeSubdomains="false">localhost</domain>
    </domain-config>
</network-security-config>
''';
const androidDebugManifestPath = 'android/app/src/debug/AndroidManifest.xml';

const releaseNotesModel = '''{
  "urgency": "normal",
  "auto_open": false,
  "min_supported_version": null,
  "notes": [
    "Escreva aqui, para o usuário final, o que mudou"
  ],
  "warnings": []
}
''';

const releaseNotesReadme = r'''# Notas de versão

Um arquivo por versão: `X.Y.Z.json` (ex.: `1.2.0.json`). Crie com
`dart run ship:ship prepare X.Y.Z` (parte de `_modelo.json`). O pipeline
recusa a tag se o arquivo faltar ou estiver inválido; confira antes com
`dart run ship:ship check-notes X.Y.Z`.

| Campo | Obrigatório | Valores | Efeito |
|---|---|---|---|
| `urgency` | sim | `normal`, `urgent`, `critical` | normal: usuário escolhe; urgent: baixa sozinho e limita adiamentos; critical: obrigatória, contagem regressiva |
| `auto_open` | não | `true`/`false` (padrão `false`) | só para `normal`: abre o modal sozinho ao achar a versão |
| `min_supported_version` | não | `"X.Y.Z"` ou `null` | quem estiver abaixo trata a versão como crítica |
| `notes` | sim | lista de textos | aparece no modal e no "Novidades" depois de atualizar |
| `warnings` | não | `[{"level": "info" \| "action_required" \| "check", "text": "..."}]` | `check` exige "Estou ciente" antes de instalar |
| `platforms` | não | `["windows"]`, `["windows", "android"]` (sem o campo: todas) | o `prepare` já preenche com as plataformas habilitadas; com as duas, apague a que não sai e ela continua com a anterior |

Mantenha os arquivos antigos no git: quem pula versões vê as notas delas no
modal (até `release.notes_history` versões com tag, no ship.yaml).

Dicas: escreva para o usuário final (não para o dev), frases curtas, uma
mudança por linha. Detalhes: @@kit_docs@@/06-fazer-release.md
''';

const publicKeysTemplate = '''{
  "comment": "Chaves PÚBLICAS Ed25519 que o app aceita para o manifesto de atualização. Gere com: dart run ship:ship keygen. A privada NUNCA entra aqui.",
  "keys": []
}
''';
