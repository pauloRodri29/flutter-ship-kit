# 15. Como funciona por dentro

Os outros documentos dizem **o que fazer**. Este diz **o que acontece**: cada
etapa, do `git tag` até o app reaberto na versão nova, com os valores reais
do código (tempos, limites, nomes de arquivo). Leia quando precisar depurar,
revisar a segurança ou mudar o kit.

Os números citados aqui estão no código. Se mudar um, atualize este
documento junto (ver [10-manter-o-kit.md](10-manter-o-kit.md)).

## 1. As três partes e quem chama quem

```
packages/ship  (CLI, Dart)            roda na sua máquina e no GitHub Actions
   gera arquivos no projeto, chaves, manifesto, assinatura
.github/workflows/windows-release.yml roda no GitHub Actions
   build (Windows) → publish (Linux)
packages/desktop_updater (Dart puro)  roda dentro do app instalado
   manifesto, assinatura, download, urgência, instalador
packages/desktop_updater_flutter      roda dentro do app instalado
   UpdateController (ChangeNotifier), modal, rodapé, "Novidades"
```

- O `desktop_updater` não conhece Flutter nem interface: expõe estados
  (`UpdateState`) e ações (`check`, `download`, `install`).
- O `desktop_updater_flutter` liga o motor ao app. O `UpdateController`
  decide **quando** checar, guarda o estado entre aberturas, avalia os
  critérios do projeto e alimenta a interface.
- O `ship` nunca roda dentro do app. Ele gera o código de integração
  (`lib/app_update/`) e, no pipeline, monta e assina o manifesto.

## 2. Da tag à release publicada

### 2.1 O que dispara

O `release.yml` gerado no seu projeto escuta `push` de tags `v*.*.*` e chama
o workflow reutilizável do kit **preso a um commit**, com a tag em
comentário:

```yaml
uses: <dono>/flutter-ship-kit/.github/workflows/windows-release.yml@<sha de 40 caracteres> # v0.3.0
```

- O commit e a tag vêm do `ship` no `pubspec.lock` do projeto (`resolved-ref`
  e `ref`). Assim, o workflow que roda é o do **mesmo** commit do `ship` que
  o job usa depois do `pub get`: o pipeline roda o kit que o projeto testou.
- Um commit não pode ser movido; uma tag pode. Mesmo que alguém mova a tag
  do kit, o projeto continua no commit gravado.
- O `ship add release` escreve essa linha (sem o `ship` no lock, ele não
  grava o `release.yml`). O `doctor` e o `ship ci-check` (passo 4 do
  `build`) dão erro se o commit do `release.yml` não for o do lock.

Ele passa **um a um** os três secrets (`UPDATE_SIGNING_KEY`, `DIST_TOKEN`,
`FIREBASE_SA_KEY`) e as duas variáveis (`UPDATE_DIST_REPO`,
`FIREBASE_RTDB_URL`). Nunca usa `secrets: inherit`.

### 2.2 Job `build` (Windows, sem nenhum segredo)

| # | Passo | O que faz | Falha quando |
|---|---|---|---|
| 1 | checkout | código na tag, com o histórico inteiro (`fetch-depth: 0`, para conferir a branch) | — |
| 2 | Flutter | instala a versão de `release.flutter_version` | versão inexistente |
| 3 | `flutter pub get` | baixa as dependências, **inclusive o `ship` na versão do `pubspec.lock`** | `kit.ref` aponta para tag que não existe |
| 4 | `ship ci-check` | tag = `version` do pubspec; tag num commit da branch padrão; `UPDATE_DIST_REPO` válido; ≥ 1 chave pública; notas da versão existem e são válidas; `release.yml` no commit do `ship` do lock. Lista **todos** os erros de uma vez | qualquer item acima |
| 5 | testes dos `dart_packages` | `dart pub get` + `dart test` em cada pacote listado no `ship.yaml` | teste falhando |
| 6 | `flutter test` | só se existir a pasta `test/` | teste falhando |
| 7 | Inno Setup | `choco install innosetup` | — |
| 8 | `build_installer.ps1` | `flutter build windows` com os `--dart-define` (seção 3.1), confere a versão do `.exe`, junta o runtime do Visual C++, compila o `setup.iss` | build, antivírus, versão do `.exe` diferente |
| 9 | `ship manifest` | monta o `dist/version.json` (seção 2.4), com tamanho e SHA-256 do instalador | notas inválidas |
| 10 | upload | guarda `dist/*.exe` e `dist/version.json` como artefato por 7 dias | arquivo faltando |

Este job roda código de terceiros (as dependências do app e do build). Por
isso ele **não vê nenhum segredo**.

### 2.3 Job `publish` (Linux, environment `release`)

| # | Passo | O que faz |
|---|---|---|
| 1 | checkout + Flutter + `flutter pub get` | o mesmo `ship` do lock |
| 2 | baixa o artefato | instalador e `version.json` do `build` |
| 3 | `ship sign` | assina os bytes exatos do `version.json` com `UPDATE_SIGNING_KEY` e grava `version.json.sig`. **Recusa** se a chave não é par de nenhuma pública do projeto |
| 4 | `ship verify` | confere a assinatura com as públicas do projeto, como o app faria |
| 5 | `gh release create` | cria `vX.Y.Z` no repositório de distribuição, com os 3 arquivos, marcada como *latest*. Usa `DIST_TOKEN` |
| 6 | conferência | baixa `releases/latest/download/version.json` e `.sig` e compara byte a byte com o que foi assinado (até 5 tentativas, 10 s entre elas) |
| 7 | Firebase (opcional) | só com `FIREBASE_RTDB_URL` e `firebase_rtdb_path`: grava `{"version", "published_at"}` no caminho |

Se o passo 5 já criou a release e um passo seguinte falhou, a release
**está publicada**. Ver [06](06-fazer-release.md#refazer-uma-tag-build-falhou-antes-do-publish).

### 2.4 O manifesto (`version.json`, schema 1)

```json
{
  "schema": 1,
  "app_id": "com.empresa.meu_app",
  "channel": "stable",
  "version": "1.2.0",
  "build": 14,
  "urgency": "normal",
  "auto_open": false,
  "min_supported_version": null,
  "published_at": "2026-12-08T12:00:00.000Z",
  "installers": {
    "x64": {
      "url": "https://github.com/dono/meu-app-dist/releases/download/v1.2.0/MeuApp-Setup-1.2.0.exe",
      "size": 17045574,
      "sha256": "9f2c...64 caracteres hexadecimais minúsculos"
    }
  },
  "notes": ["Novo relatório por turno"],
  "warnings": [{ "level": "check", "text": "Confirme que não há pedido sendo impresso" }],
  "history": [
    { "version": "1.1.0", "urgency": "critical", "notes": ["Corrigido o total duplicado"], "warnings": [] }
  ]
}
```

| Campo | Origem | Regra no app |
|---|---|---|
| `schema` | fixo `1` | diferente de `1` = manifesto recusado |
| `app_id`, `channel` | `app.id`, `release.channel` | precisam ser iguais aos do app |
| `version`, `build` | tag e pubspec | precisa ser maior que a instalada |
| `urgency`, `auto_open`, `min_supported_version`, `notes`, `warnings` | `release-notes/X.Y.Z.json` | ver [06](06-fazer-release.md) |
| `installers.<arq>` | `ship manifest` | `url` HTTPS absoluta, `size` > 0, `sha256` com 64 hex minúsculos |
| `history` (opcional, desde a 0.5.0) | `release-notes/` das versões anteriores com tag, até `release.notes_history` | só exibição e urgência: entra quem está entre a versão instalada e a nova. Entrada inválida é ignorada (não recusa o manifesto). Ver [06](06-fazer-release.md#histórico-de-versões) |

- Com o Android ligado (desde a 0.6.0), há **um manifesto por
  plataforma**, no mesmo formato: `version.json` (Windows, `x64`/`arm64`) e
  `version-android.json` (`android`). Cada um tem a última versão publicada
  para a sua plataforma e o histórico só dela. Numa versão só para uma
  plataforma (`platforms` nas notas), o manifesto da outra é copiado da
  release anterior sem mudar nada. Ver
  [18 §4.1](18-android.md#41-versão-só-para-uma-plataforma).
- `history` é campo novo, sem mudar o schema: apps de até a 0.4.0 o
  ignoram e mostram só a versão nova. Sem histórico (`notes_history: 0` ou
  nenhuma nota anterior), o campo nem aparece.
- Campos desconhecidos são **ignorados** pelo app. Um pipeline mais novo pode
  acrescentar campos sem quebrar apps antigos.
- Mudar o sentido de um campo existente exige `schema: 2`, e todos os apps
  antigos passam a recusar o manifesto. Ver
  [10-manter-o-kit.md](10-manter-o-kit.md#versões).

### 2.5 Assinatura e chaves

| Arquivo | Formato |
|---|---|
| `version.json.sig` | assinatura **Ed25519** (64 bytes) em base64, sobre os **bytes exatos** do `version.json` |
| `assets/update/public_keys.json` | `{"comment": "...", "keys": ["<base64 de 32 bytes>", ...]}`. Vai dentro do app como asset |
| `UPDATE_SIGNING_KEY` | a privada (semente Ed25519 de 32 bytes) em base64 |

Como a assinatura cobre os bytes exatos, **qualquer** mudança no
`version.json` depois de assinado (um espaço, uma quebra de linha) invalida o
arquivo. Por isso o `ship manifest` grava JSON indentado com `\n` no fim, e
ninguém mais mexe nele.

## 3. Dentro do app: ligar

### 3.1 O que vem do build (`--dart-define`)

O `build_installer.ps1` passa estes valores ao `flutter build windows`. Eles
ficam **compilados** no app (não são segredo: qualquer um lê no `.exe`).

| Nome | Vem de | Efeito |
|---|---|---|
| `UPDATE_DIST_REPO` | variável `UPDATE_DIST_REPO` | `dono/repo` das releases. Vazio = atualização desligada |
| `UPDATE_CHANNEL` | `release.channel` | padrão `stable` |
| `UPDATE_RTDB_URL`, `UPDATE_RTDB_PATH` | variável `FIREBASE_RTDB_URL` e `release.firebase_rtdb_path` | aviso em tempo real; os dois precisam existir e a URL precisa ser `https://` |
| `UPDATE_REHEARSAL_URL` | só `-RehearsalUrl` local | **ensaio**: troca o GitHub por `http://127.0.0.1` ou `localhost`. O script recusa outro host e avisa que o instalador não pode ser distribuído |
| `UPDATE_REHEARSAL_VERSION` | só ensaio pelo F5 (`flutter run`) | finge a versão instalada (`X.Y.Z+N`); ignorada sem um `UPDATE_REHEARSAL_URL` local ([§10](#10-ensaio-local--rehearsalurl)) |

Um `flutter run` não passa nada disso: a atualização fica desligada, como
deve ser.

### 3.2 `startAppUpdate()` passo a passo

1. `UpdateSettings.load` lê os `--dart-define`, as chaves do asset
   (descarta as que não são base64 de 32 bytes) e a versão instalada
   (`package_info_plus`).
2. `UpdateController.start` abre o armazenamento (seção 6) e carrega o
   "Novidades" guardado, se houver (seção 5.5).
3. Se a atualização está **desligada**, para aqui e grava no log o motivo:

   | Motivo no log | Causa |
   |---|---|
   | `plataforma não suportada (só Windows e Android)` | nem Windows nem Android |
   | `pasta do app indisponível` | Android: `path_provider` não devolveu a pasta de suporte |
   | `build sem UPDATE_DIST_REPO` | `flutter run` ou build sem `-DistRepo` |
   | `UPDATE_REHEARSAL_URL não é local` | ensaio com host que não é a própria máquina |
   | `nenhuma chave pública válida` | asset ausente, vazio ou com chave inválida |
   | `versão instalada desconhecida` | `package_info_plus` falhou |

   Desligado, o rodapé mostra só a versão e o "Novidades" ainda aparece.
4. Ligada: cria o `DesktopUpdater`, o agendador, o detector de volta
   (primeiro plano e fim da suspensão) e, com Firebase, a escuta em tempo
   real. Dispara a primeira checagem (`startup`).

O `start` não lança exceção: qualquer erro vira log
(`desktop_updater_flutter: falhou ao iniciar`) e o app abre normalmente.
Por isso ele é chamado **sem `await`** no `main`.

### 3.3 URLs que o app monta

Com `UPDATE_DIST_REPO = dono/meu-app-dist`:

| Para | URL |
|---|---|
| manifesto | `https://github.com/dono/meu-app-dist/releases/latest/download/version.json` (Android: `version-android.json`) |
| assinatura | o mesmo + `.sig` |
| instalador (permitido) | precisa começar por `https://github.com/dono/meu-app-dist/releases/download/` |

## 4. Quando o app checa

| Gatilho | Quando | Respeita o intervalo mínimo? |
|---|---|---|
| `startup` | ao ligar | sim |
| `foreground` | a janela voltou ao primeiro plano | sim |
| `wakeFromSleep` | o relógio saltou mais de 2 min entre dois ticks de 30 s (o Flutter no Windows não avisa a suspensão) | sim |
| `fallback` | reserva: um tempo aleatório entre **2 e 4 h** depois da última checagem | sim |
| `taskFinished`, `taskPaused`, `login` | o app chama `appUpdate.notify(...)` | sim |
| `realtimeHint` | o Firebase avisou uma versão diferente da instalada | **não** |
| `manual` | "Verificar atualização" ou abrir o modal sem versão conhecida | **não** |

- Intervalo mínimo entre checagens: **1 min**.
- No máximo **uma** checagem rodando e **uma** na fila. Pedidos a mais são
  descartados.
- Toda checagem reinicia o relógio da reserva. O atraso aleatório evita que
  todas as máquinas batam no GitHub ao mesmo tempo.
- O "Verificar atualização" repetido em menos de 1 min mostra o resultado
  anterior, sem nova requisição. O resultado fica na tela por 4 s.

## 5. Uma checagem, do começo ao fim

### 5.1 Buscar

- `GET` do manifesto e da assinatura **em paralelo**, com cliente HTTP
  próprio (sem cabeçalhos nem cookies do app), `User-Agent:
  desktop_updater` e `Cache-Control: no-cache`.
- Tempo limite: **30 s**. Resposta precisa ser `200`. Mais de **256 KB** é
  recusado (o manifesto real tem ~1 KB).
- Durante um download ou uma instalação, a checagem não faz nada.

### 5.2 Validar (nesta ordem; qualquer falha recusa tudo)

| # | Confere | Falha → |
|---|---|---|
| 1 | assinatura Ed25519 sobre os bytes exatos, contra **cada** chave do asset (basta uma conferir) | `UpdateFailed(rejected)`, nada é baixado |
| 2 | o JSON: `schema` 1, campos obrigatórios e tipos | `rejected` |
| 3 | `app_id` igual ao do app | `rejected` |
| 4 | `channel` igual ao do app | `rejected` |
| 5 | `version`+`build` **maiores** que os instalados (compara `X.Y.Z`; se iguais, o `build`) | não é erro: `UpdateUpToDate` (inclui tentativa de downgrade) |
| 6 | há instalador para a arquitetura do app (`x64`) | `rejected` |
| 7 | URL do instalador: `https`, sem usuário/senha, sem `?` ou `#`, sem `/..`, `%2e` ou `%2f`, e começando pelo prefixo da seção 3.3 | `rejected` |

A assinatura vem **antes** do parse: o app não interpreta nenhum byte que
você não assinou.

Se `min_supported_version` é maior que a versão instalada, a versão vale
como `critical`, qualquer que seja a `urgency`.

### 5.3 Estados

```
Idle ─► Checking ─► UpToDate
                 └► Available ─► Downloading ─► Ready ─► Installing ─► (app fecha)
                         ▲            │            │
                         └────────────┘ cancelou   └─ falhou ao iniciar → Ready
Qualquer passo pode ir para Failed(network | rejected | download | install)
```

| Estado | Significa |
|---|---|
| `UpdateAvailable` | versão nova validada, ainda não baixada. Tem a lista de bloqueios |
| `UpdateDownloading` | baixando (progresso em bytes; a interface só muda a cada 1%) |
| `UpdateReady` | instalador baixado **e conferido**. Tem a lista de bloqueios |
| `UpdateInstalling` | o instalador foi iniciado e o app está saindo |
| `UpdateFailed` | `network` (sem rede, servidor fora), `rejected` (falhou na segurança), `download`, `install` |

### 5.4 Bloqueios

Bloqueio é o motivo de não baixar ou não instalar agora. Cada um tem um
`code`, e `blocking: false` quer dizer "não impede, mas exige *Estou
ciente*".

| Código | Impede | Quando |
|---|---|---|
| `metered_connection` | baixar | rede limitada e a urgência não permite (só `normal`) |
| `low_disk_space` | baixar | espaço livre na pasta de downloads menor que **3 ×** o tamanho do instalador |
| `low_battery` | instalar | bateria abaixo de 30% (15% na `critical`) **e** sem carregador |
| critério do projeto | instalar | um critério de `criteria.dart` recusou, deu erro ou passou do `timeout` (padrão 5 s) |
| `release_warning_check` | nada (pede *Estou ciente*) | a release tem aviso de nível `check` |

- Valor desconhecido (desktop sem bateria, app que não informa a rede)
  **nunca** bloqueia.
- Bateria e rede limitada vêm do app (`UpdateDeviceInfo`); o kit só mede o
  disco, por chamada direta ao Windows (`GetDiskFreeSpaceExW`). Ver
  [12](12-criterios-de-aceite.md#5-dados-do-aparelho).
- Com o modal aberto, os bloqueios são reavaliados a cada **10 s**. Ações
  automáticas (`fix` com `auto: true`) rodam no máximo a cada **2 min**.

### 5.5 Baixar

Baixa sozinho nas urgências `urgent` e `critical` (se nada impede baixar).
Na `normal`, só quando o usuário clica.

| Item | Valor |
|---|---|
| Pasta | `%LOCALAPPDATA%\<data_folder>\updates\` |
| Nome | o último trecho da URL, se for `[A-Za-z0-9._-]+.exe`; senão `update-<versão>.exe` |
| Parcial | `<nome>.part`, retomado com `Range` depois de queda de rede, suspensão ou reinício do app |
| Redirecionamentos | seguidos à mão, até **5**, exigindo HTTPS em cada salto (o GitHub redireciona para o CDN) |
| Tempo de conexão / sem dados | **30 s** / **45 s** |
| Tentativas | até **6** seguidas sem nenhum progresso; espera de 2 s dobrando até 1 min |
| Erro definitivo | HTTP 4xx (menos 408 e 429) para na hora |
| Conferência | tamanho e SHA-256 no fim. Errado: apaga e baixa do zero **uma** vez; errado de novo: `UpdateFailed(download)` |
| Limpeza | a cada checagem, apaga da pasta tudo que não é o instalador da versão atual (e o `.part` dele). Sem versão nova, apaga tudo |

### 5.6 Urgência, "Lembrar mais tarde" e abrir sozinho

A tabela de comportamento por urgência está em
[06](06-fazer-release.md#urgência). Os detalhes que ela não mostra:

- **Urgência efetiva:** a maior entre a versão nova e as que o usuário pulou
  (`UpdateCandidate.urgency`; as puladas são `UpdateCandidate.skipped`, do
  `history`). `UpdateCandidate.urgencyRaisedBy` diz qual versão pulada
  elevou a urgência. O "Estou ciente" continua só para o `check` da versão
  nova (`UpdateManifest.requiresAcknowledgement`).

- **"Lembrar mais tarde"** fecha o modal por **4 h** (`normal`) ou **10 min**
  (`urgent`). Conta por versão: o número de adiamentos e o horário do
  primeiro aviso ficam guardados (seção 6), então fechar e abrir o app não
  zera o limite.
- **Os 30 min do `urgent` contam da primeira vez que o modal aparece**, não
  de quando o app acha a versão (desde a 0.3.3). Se o download demorar ou for
  barrado (ex.: bateria abaixo de 30%), o prazo não corre enquanto isso. O
  prazo continua correndo durante o "Lembrar mais tarde".
- **Prazo ou vezes esgotados no `urgent`:** o modal abre sozinho, sem
  "Lembrar mais tarde", com o subtítulo `postponeExpiredSubtitle` ("O prazo
  para adiar terminou. Atualize agora."). O app **não** trava trabalho novo
  (isso é só do `critical`, que usa o `requiredSubtitle`). Textos montados à
  mão sem esse campo (anteriores à 0.3.3) mostram o `requiredSubtitle`.
- **Abrir sozinho:**
  - `critical` (ou abaixo do mínimo) e quem esgotou os adiamentos: sempre;
  - `urgent`: quando o download em segundo plano termina;
  - `normal`: só com `auto_open: true`, **e** com todos os critérios do
    projeto aceitos (não interrompe trabalho), **e** fora do "Lembrar mais
    tarde".
- **Contagem da `critical`:** **60 s**, começa só com o instalador pronto,
  nenhum bloqueio e o *Estou ciente* marcado (se houver aviso `check`). Ao
  zerar, instala.
- **`blocksNewWork`** fica `true` com versão `critical` pendente. O kit não
  impede nada sozinho: o seu código consulta e decide
  ([05](05-integrar-no-app.md#3-bloquear-trabalho-novo-durante-atualização-crítica)).

### 5.7 Instalar

1. Reavalia os bloqueios. Precisa estar `Ready`, sem bloqueio e com o
   *Estou ciente* marcado, se houver aviso `check`.
2. Confere **de novo** tamanho e SHA-256 do arquivo baixado. Mudou desde o
   download: apaga e volta para `Available`.
3. Estado `Installing`.
4. Roda as etapas `beforeInstall` do projeto, em ordem. Uma falhou: nada é
   executado, o modal mostra qual etapa (`failedStep`) e o estado volta para
   `Ready`.
5. Grava o "Novidades" (versão, build, notas, a versão que estava
   instalada e as notas das versões puladas) no armazenamento.
6. Inicia o instalador **desacoplado** do app, com
   `/SILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS`.
7. Roda as etapas `beforeExit` com **10 s** no total (a que passar do tempo
   é abandonada, com log) e encerra o processo (`exit(0)`).

No Android os passos 1 a 5 são iguais; depois, o app não sai sozinho:

6. Confere a permissão "Instalar apps desconhecidos". Sem ela, volta para
   `Ready` com `lastAttempt = permissionRequired` e o modal mostra
   "Permitir".
7. Abre uma sessão do `PackageInstaller` com o `.apk` e espera a resposta do
   Android: confirmação do usuário (`installed`, o sistema fecha o app e
   instala) ou cancelamento (`canceled`, volta para `Ready` com o aviso).
   Ao voltar para o app sem resposta (a sessão sumiu), conta como cancelado.
8. `beforeExit` não roda: quem fecha o app é o sistema.

### 5.8 O instalador (Inno Setup)

| Fase | O que faz |
|---|---|
| Início | o app está aberto? (mutex `windows.mutex`). Em modo silencioso, espera até **30 s** ele fechar e **segue** mesmo assim: o Restart Manager (`CloseApplications=force`) fecha o que sobrou. Instalação manual: pede para fechar, com OK/Cancelar |
| Pasta | `%LOCALAPPDATA%\Programs\<app.name>`, por usuário, **sem admin e sem UAC** |
| Limpeza | apaga `{app}\data` (assets do Flutter da versão anterior) antes de copiar |
| Cópia | todo o build, menos `*.pdb`, `*.lib`, `*.exp`, e o runtime do Visual C++ ao lado do `.exe` |
| Fim | reabre o app (`[Run]` sem `skipifsilent`) |
| Desinstalar | remove só a pasta do programa. Os dados do app e a pasta do kit ficam |

O mutex é a ligação entre o app e o instalador: o `main.cpp` cria o mutex ao
abrir (e impede uma segunda instância), o instalador o procura. Nomes
diferentes = o instalador não percebe o app aberto.

### 5.9 Depois de reabrir: "Novidades"

Ao ligar, o controlador lê o "Novidades" gravado no passo 5.7:

- versão **e** build iguais aos instalados, e notas não vazias: mostra
  "Novidades da versão X" até o usuário clicar em "Entendi", com as versões
  puladas num bloco "Versões anteriores (N)";
- diferente (a instalação falhou e reabriu a versão antiga): descarta em
  silêncio.

## 6. O que fica na máquina do usuário

| Caminho | Conteúdo |
|---|---|
| `%LOCALAPPDATA%\Programs\<app.name>\` | o app |
| `%LOCALAPPDATA%\<data_folder>\updates\` | instalador baixado e o `.part` |
| `%LOCALAPPDATA%\<data_folder>\state.json` | `postpone` (`version`, `first_prompt_at`, `count`) e `whats_new` (`version`, `build`, `notes`) |
| Android: `<pasta de suporte do app>/<data_folder>/` | o mesmo: `updates/` (o `.apk` baixado) e `state.json`. Some ao desinstalar |

- O `state.json` é gravado num `.tmp` e trocado de uma vez: desligar no meio
  não corrompe. Arquivo ilegível é ignorado (começa do zero).
- Para guardar em outro lugar (Hive, SharedPreferences), passe o seu
  `UpdateStorage` em `appUpdateStorage()`, no `settings.dart`.
- Nada disso tem dado pessoal: só versões, horários e as notas publicadas.

## 7. Aviso em tempo real (Firebase)

- Conexão de streaming (Server-Sent Events) em
  `<FIREBASE_RTDB_URL>/<firebase_rtdb_path>.json`, sem SDK e sem login.
- O primeiro evento traz o valor atual. Cada `put`/`patch` com uma `version`
  diferente da instalada dispara uma checagem `realtimeHint`.
- Reconecta com espera de 5 s dobrando até **5 min**. Sem nenhum dado por
  **90 s** (o Firebase manda *keep-alive* a cada ~30 s), refaz a conexão. Ao
  voltar da suspensão, reconecta na hora.
- `cancel`/`auth_revoked` (regras mudaram) encerram a escuta.
- O valor do Firebase **nunca** decide nada: só antecipa a checagem do
  manifesto assinado.

## 8. Rede e privacidade

| Destino | Quando | O que vai |
|---|---|---|
| `github.com` | cada checagem | `GET` do manifesto e da assinatura |
| `objects.githubusercontent.com` (CDN do GitHub) | download | `GET` do instalador, com `Range` |
| `*.firebaseio.com` / `*.firebasedatabase.app` | com Firebase | uma conexão aberta enquanto o app roda |

- Nenhum dado do usuário ou da máquina é enviado. Não há telemetria.
- Os servidores veem o IP e o `User-Agent: desktop_updater`, como em
  qualquer download.
- **Proxy:** o cliente HTTP do Dart não usa o proxy configurado no Windows;
  ele conecta direto. Numa rede que **exige** proxy, a checagem falha
  ("Não foi possível verificar") e o app não se atualiza. Libere os destinos
  acima no firewall ([07](07-firebase.md#rede-corporativa)). Suporte a proxy
  ainda não existe no kit.

## 9. Logs

O kit escreve com `dart:developer` `log`, prefixo `desktop_updater_flutter:`
(ligado/desligado e motivo, cada checagem e gatilho, critério com erro,
etapa que falhou, falha ao instalar). Aparecem no console do `flutter run`
e no DevTools. **Num build de release eles não vão para arquivo:** se
precisar de diagnóstico em produção, registre `appUpdate.state` e
`appUpdate.lastError` no log do seu app.

O instalador grava o log do Inno Setup em `%TEMP%\Setup Log*.txt`.

## 10. Ensaio local (`-RehearsalUrl`)

Para ver o fluxo inteiro (detectar, baixar, instalar, reabrir) sem publicar
no GitHub. Com `-RehearsalUrl http://127.0.0.1:8080`, o app busca:

| O quê | URL |
|---|---|
| manifesto e assinatura | `http://127.0.0.1:8080/latest/download/version.json` e `.sig` |
| instalador (prefixo permitido) | `http://127.0.0.1:8080/download/...` |

Ainda não há um comando único para o ensaio (`ship rehearsal` está na lista
de pendências), mas desde a 0.5.0 o `ship` dispensa as edições à mão:

1. **Use uma chave só de teste**, numa branch descartável. O ensaio exige
   assinar na sua máquina, e a chave de produção nunca deve sair do secret e
   da cópia offline:
   `dart run ship:ship keygen --replace --backup C:\fora-do-projeto\teste.txt`.
   Apague a branch no fim: essa chave não pode ir para um build distribuído.
2. Gere e instale a versão "antiga":
   `build_installer.ps1 -RehearsalUrl http://127.0.0.1:8080`.
3. Suba a versão (`ship prepare`), gere de novo o instalador com o mesmo
   `-RehearsalUrl` e gere o manifesto já com a URL local:
   `ship manifest --version X.Y.Z --build N --installer-x64 <instalador>
   --base-url http://127.0.0.1:8080` (monta
   `http://127.0.0.1:8080/download/vX.Y.Z/<instalador>`; só aceita endereço
   local).
4. Assine com a chave de teste direto do `.txt`, sem copiar a privada:
   `ship sign --key-file C:\fora-do-projeto\teste.txt`.
5. Sirva a pasta com essa estrutura num servidor HTTP local (ex.:
   `dart pub global run dhttpd --port 8080`) e abra o app instalado.

**Ensaio pelo F5 (`flutter run`).** O `flutter run` não aceita
`--build-name`, então o app de debug tem sempre a versão do `pubspec`. Para
fingir a versão instalada, passe junto com o endereço local:
`--dart-define=UPDATE_REHEARSAL_URL=http://127.0.0.1:8080
--dart-define=UPDATE_REHEARSAL_VERSION=0.9.0+1`. A versão fingida só vale
com um `UPDATE_REHEARSAL_URL` local (sem ele, ou fora do formato `X.Y.Z+N`,
é ignorada e o log diz por quê).

O ensaio só aceita `127.0.0.1` ou `localhost` (o script e o app recusam
outro host) e libera `http` só nesse modo. O pipeline do kit nunca passa
`UPDATE_REHEARSAL_URL` (garantido por `workflow_test.dart`). **Nunca
distribua** um instalador de ensaio: ele não se atualiza pelo GitHub.

## 11. O `ship` por dentro

| Peça | Arquivo | Faz |
|---|---|---|
| Configuração | `lib/src/config.dart` | lê o `ship.yaml`, valida tudo e junta todos os erros numa mensagem |
| Modelos | `lib/src/templates/*.dart` | texto dos arquivos gerados, com marcadores `@@nome@@` (não `{{ }}`, que conflita com o Actions e o Inno Setup). Marcador sem valor é erro |
| Gravação | `lib/src/writer.dart` | `write` (gerado: substitui sempre; hash, `kit_ref` e `kit_commit` em `.ship/generated.json`, só para avisar edição) e `createOnly` (arquivo seu: cria uma vez) |
| Alterações | `lib/src/patches.dart` | mudanças pontuais e idempotentes em `pubspec.yaml`, `main.cpp`, `CMakeLists.txt`, `.gitignore`, mantendo CRLF/LF |
| Projeto | `lib/src/project.dart` | detecta nome, `BINARY_NAME`, gerência de estado, pacotes do `pubspec.lock`, remote do git |
| Nomes do updater | `lib/src/updater_names.dart` | lê os nomes que o projeto tem (`settings.dart`/`criteria.dart` ou os de até a 0.4.0, e os símbolos declarados) para gerar o `app_update.dart`; monta o link da doc do kit na tag do `kit.ref` (`@@kit_docs@@`) |
| Release | `lib/src/release.dart` | valida notas, monta o manifesto, assina e confere |
| Comandos | `lib/src/commands/` | um arquivo por grupo (setup, release, doctor, keygen) |

Regras de saída: `0` ok, `1` erro esperado (`ERRO:` no stderr, sem stack
trace), `64` uso errado. A chave privada só entra por `UPDATE_SIGNING_KEY` (no ensaio local, também
por `ship sign --key-file`) e nunca é impressa.

## 12. Tabela de valores

| Valor | Onde mudar |
|---|---|
| Reserva de checagem: 2–4 h aleatório | `UpdateCheckScheduler` (`desktop_updater`) |
| Intervalo mínimo entre checagens: 1 min | `UpdateCheckScheduler` |
| Suspensão detectada: salto > 2 min em ticks de 30 s | `ResumeNotifier` |
| Tempo limite do manifesto: 30 s; tamanho máximo: 256 KB | `ManifestFetcher` |
| Histórico no manifesto: 10 versões; corte acima de 192 KB | `release.notes_history` (ship.yaml) / `historyMaxManifestBytes` (`ship`) |
| Download: conexão 30 s, sem dados 45 s, 6 tentativas sem progresso, espera 2 s → 1 min, 5 redirecionamentos | `InstallerDownloader` |
| Espaço livre exigido: 3 × instalador | `diskFactor` |
| Bateria mínima: 30% / 30% / 15% | `UrgencyPolicies` |
| Adiar: `urgent` 2 vezes em 30 min; `critical` nenhuma | `UrgencyPolicies` |
| Contagem da `critical`: 60 s | `UrgencyPolicies` |
| "Lembrar mais tarde": 4 h / 10 min | `UpdateController.snoozeNormal` / `snoozeUrgent` |
| Reavaliar com modal aberto: 10 s; ação automática: 2 min | `UpdateController.refreshEvery` / `autoFixEvery` |
| Resultado do "Verificar atualização": 4 s; repetição: 1 min | `UpdateController.manualResultFor` / `manualMinInterval` |
| Timeout padrão de critério: 5 s | `UpdateCriterion.timeout` |
| Etapas `beforeExit`: 10 s no total | `UpdateController._exit` |
| Instalador espera o app fechar: 30 s | `setup.iss` (`WaitForAppToClose`) |
| Firebase: 5 s → 5 min de espera, 90 s sem dados | `ReleaseHintListener` |
