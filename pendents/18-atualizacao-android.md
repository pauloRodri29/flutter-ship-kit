[← Pendências do kit](17-pendencias-kit.md)

# 18. Plano: atualização interna no Android (APK)

> Plano de implementação, sem código. Origem: AmorimPCP (nome exibido InduX), 2026-12-19, kit na **v0.5.0**. Versão-alvo do kit: **0.6.0**. Plano conferido com o código e aprovado em 2026-12-19 (ajustes incorporados abaixo). O plano do lado do projeto está no AmorimPCP, em `docs/25-atualizacao-android.md`.

## 1. Objetivo e regras definidas

O app Android passa a encontrar versões novas sozinho, mostrar as notas e levar o usuário até a instalação, com o mesmo manifesto, as mesmas notas e a mesma tag da release Windows.

| Regra | Definição |
|---|---|
| Instalação | **Não é silenciosa.** O app baixa e confere o `.apk` e abre a confirmação do Android; o usuário toca em **Instalar** |
| Notas | Modal com notas, avisos e "Versões anteriores", como no Windows |
| "Novidades" | Ao abrir a versão nova pela primeira vez, uma vez |
| Urgência `normal` e `urgent` | Iguais ao Windows (adiamentos, `auto_open`, download em segundo plano) |
| Urgência `critical` (ou abaixo de `min_supported_version`) | **Bloqueia o uso do app** até atualizar: o modal não fecha. Sem contagem regressiva, porque a instalação depende do toque do usuário |
| Distribuição | Mesmo repositório público de distribuição, mesma release da tag `vX.Y.Z` |
| Fora do escopo | Instalação silenciosa (exige MDM ou Play Store), Play Store, iOS |

## 2. Fluxo para o usuário

1. O app verifica nos mesmos momentos do Windows (abrir, voltar ao primeiro plano, gatilhos do projeto, intervalo).
2. Versão nova: o rodapé mostra o botão; o modal mostra notas, avisos e as regras de bloqueio do projeto.
3. **Baixar e instalar:** download com progresso, conferência de tamanho e SHA-256, etapas `beforeInstall` do projeto.
4. Primeira vez no aparelho: o Android exige a permissão "Instalar apps desconhecidos" para o app. O modal mostra o motivo e o botão **Permitir**, que abre a tela do sistema; ao voltar, o fluxo continua.
5. O Android mostra a confirmação. **Instalar:** o sistema encerra o app e instala por cima (mesma assinatura, dados mantidos). **Cancelar:** o app continua; o modal volta com "Instalação cancelada" e o botão de instalar.
6. O usuário abre o app: o "Novidades" aparece uma vez.

O Android **não reabre o app** depois de instalar (diferente do instalador do Windows). A documentação e o texto do modal precisam dizer isso.

## 3. O que já serve e o que muda

### 3.1 Manifesto (`desktop_updater`, `manifest.dart`)

- **Formato:** o `.apk` entra em `installers` com a chave `android`, ao lado de `x64`/`arm64`:
  ```json
  "installers": {
    "x64":     { "url": ".../InduX-Setup-1.1.0.exe", "size": "...", "sha256": "..." },
    "android": { "url": ".../InduX-1.1.0.apk",       "size": "...", "sha256": "..." }
  }
  ```
- **Compatibilidade com apps Windows até a 0.5.0:** o parser valida cada entrada (`url` absoluta, `size > 0`, `sha256` hexadecimal) e o validador escolhe só a arquitetura configurada (`config.architectures`). Uma entrada `android` válida não muda nada para eles. **Teste obrigatório:** manifesto com `android` lido pelo código da 0.5.0.
- **APK único (universal)**, não um por ABI: menos peças no manifesto e no pipeline. Tamanho maior, aceitável para aparelhos controlados. Split por ABI fica como melhoria.

### 3.2 Motor (`desktop_updater`, Dart puro)

| Ponto | Hoje | Muda para |
|---|---|---|
| `InstallerLauncher.launch` | `Process.start` destacado, sem retorno | Retorna o resultado: `started` (Windows), `installed`, `canceled`, `failed`, `permissionRequired` (Android). A implementação Android vem do pacote Flutter (3.3) |
| `install()` | Lança o instalador e chama `exitApp` | Sai do app só quando a configuração pede (`exitAfterLaunch`, padrão `true`; `false` no Android). Com `canceled`/`permissionRequired`, volta para `UpdateReady` com o motivo |
| Estados | `UpdateInstalling` → app sai | Novo resultado visível: instalação cancelada e permissão necessária (campos no estado, para o modal) |
| `installerArguments` | Argumentos do Inno Setup | Não usados no Android |
| `UrgencyPolicy.autoInstallCountdown` (crítica) | 60 s e instala | Desligado quando a instalação depende do usuário (Android). O resto do bloqueio já existe (crítica sem "Lembrar mais tarde", barreira que não fecha) |
| Validação (assinatura Ed25519, canal, downgrade, prefixo da URL, SHA-256) | — | **Sem mudança.** Vale igual para o `.apk` |

O nome `desktop_updater` fica, para não quebrar projetos. Renomear é assunto separado.

### 3.3 Pacote Flutter (`desktop_updater_flutter`)

**Passa a ser plugin Flutter com código Android (Kotlin).** Decisão recomendada: `PackageInstaller.Session`, não `ACTION_VIEW` com `FileProvider`:

| | `PackageInstaller.Session` (recomendado) | `ACTION_VIEW` + `FileProvider` |
|---|---|---|
| Resultado | Sucesso, cancelado e falha voltam para o app | Sem retorno confiável |
| Arquivo | Copiado para a sessão; não expõe o arquivo a outros apps | Precisa expor o arquivo por `FileProvider` |
| Suporte | API atual do Android | Caminho antigo, com variações por fabricante |
| Botão "Abrir" ao final | Não | Algumas versões mostram |

**Código Kotlin (mínimo):**
- `canRequestPackageInstalls()` e abrir `ACTION_MANAGE_UNKNOWN_APP_SOURCES` com o pacote do app.
- Sessão: criar, gravar o `.apk` (já conferido no Dart), `commit` com `PendingIntent`; tratar `STATUS_PENDING_USER_ACTION` (abrir a confirmação) e o status final, devolvido por `MethodChannel`.
- Manifesto do plugin (mesclado no app): `REQUEST_INSTALL_PACKAGES`, `INTERNET` (declarada explicitamente, para não depender de outra dependência do projeto) e o receptor do resultado.
- Sem código nativo no Windows: o plugin declara só a plataforma Android.

**Dart:**

| Ponto | Mudança |
|---|---|
| `UpdateSettings.disabledReason` | Aceitar Android, além do Windows |
| `UpdateSettings.dataDir` | Android: `getApplicationSupportDirectory()/updates` pelo `path_provider` (dependência nova do pacote; hoje `%LOCALAPPDATA%`/`HOME`, que não servem no Android) |
| `architectures` | Android: `['android']` |
| `UpdateController` | Não sair do app no Android; crítica sem contagem; tratar `canceled` e `permissionRequired`; conferir a permissão de novo ao voltar ao primeiro plano, reaproveitando o `ResumeNotifier` (já observa `AppLifecycleState.resumed`) |
| `UpdateSteps` | `beforeInstall` roda igual. **`beforeExit` não roda no Android:** o app não sai sozinho e o usuário pode cancelar; fechar o banco nesse ponto quebraria o app. Documentar: no Android, gravar em disco (flush) em `beforeInstall` |
| "Novidades" | Já gravado antes de abrir o instalador; se a instalação for cancelada, a versão não bate na próxima abertura e é descartado (comportamento atual) |
| Interface | Campos novos nas views: permissão necessária (texto + ação **Permitir**), instalação cancelada, crítica sem "Lembrar mais tarde" e sem contagem. **Opcionais**, para o modo `custom` continuar compilando |
| Textos | Novos textos em `UpdateTexts` (pt-BR e en), com valores padrão |
| Aparelho (`DeviceProbe`) | Espaço livre no Android: implementar pelo plugin ou devolver `null` (não bloqueia) |
| Ensaio (`UPDATE_REHEARSAL_URL`) | Continua só loopback. Ver 3.6 |

### 3.4 CLI `ship`

| Comando | Mudança |
|---|---|
| `ship.yaml` | Seção `android:` com `enabled` e o nome do arquivo (padrão `<app.name>-<versão>.apk`) |
| `ship manifest` | `--installer-android <apk>`, com `--base-url` no ensaio. O `buildManifest` passa a aceitar a chave `android` além de `x64`/`arm64` (`release.architectures` continua só Windows) |
| `ship ci-check` | Conferir `versionCode` = build do `pubspec` |
| `ship doctor` | Com Android ligado: um só formato de Gradle (`.kts` ou `.gradle`), assinatura de release lida do `key.properties` com volta para debug quando ele não existe (o build do CI não pode falhar sem a chave), `applicationId` presente, cleartext liberado só no debug |
| `ship add release` | Gera o `release.yml` com as entradas e segredos do Android quando `android.enabled`, e o `android/app/src/debug/res/xml/network_security_config.xml` do ensaio (um plugin não consegue liberar HTTP só no debug: o manifesto dele entra em todos os builds) |
| `ship build apk` | Reaproveitar nomes e conferência de assinatura do comando atual |

### 3.5 Pipeline (`windows-release.yml` ou workflow novo `release.yml` do kit)

Regra atual que precisa continuar valendo: **o job que roda código do projeto (testes, build) não recebe segredos.** A chave do Android não pode entrar no job de build.

| Job | Runner | Segredos | Faz |
|---|---|---|---|
| `build` (Windows) | windows | nenhum | Como hoje |
| `build-android` | ubuntu | nenhum | Testes (ou reaproveita os do `build`), `flutter build apk --release` sem `key.properties` (sai assinado com a chave de debug do runner, descartada no próximo job) |
| `sign-android` | ubuntu | keystore Android | Não roda código do projeto: `apksigner sign` por cima (substitui a assinatura de debug; validar na fase 5), confere com `apksigner verify --print-certs` e o certificado esperado |
| `publish` | ubuntu | chave do manifesto, token | Manifesto com `x64` e `android`, assina, publica os dois arquivos, baixa de volta e confere |

**Segredos novos:** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. **Variável nova (recomendada):** impressão SHA-256 do certificado esperado, conferida no `sign-android`.

O gatilho continua só nas tags `vX.Y.Z`: as tags `android/...` criadas pelo `ship build` não disparam o workflow. O workflow reutilizável continua preso por commit no projeto. As regras de segurança novas entram no `workflow_test.dart` (sem segredo no build, actions presas por SHA, sem `pull_request`).

### 3.6 Ensaio no Android

- O build de ensaio aceita só loopback. No aparelho, `127.0.0.1` é o próprio aparelho: usar **`adb reverse tcp:8787 tcp:8787`**, que leva o `127.0.0.1:8787` do aparelho ao PC. A regra do loopback continua.
- O Android bloqueia HTTP sem TLS por padrão. O ensaio precisa de `network_security_config` **só no build de debug** (`src/debug`), liberando `127.0.0.1`. O `ship doctor` confere que o release não libera.
- Instalador falso do ensaio: um `.apk` de ensaio assinado com a mesma chave de debug do aparelho, ou só o modal (sem tocar em instalar), como no Windows.

## 4. Segurança

| Garantia | Windows | Android |
|---|---|---|
| Manifesto autêntico | Ed25519 | Ed25519 (igual) |
| Arquivo íntegro | SHA-256 | SHA-256 + verificação da assinatura do APK pelo Android |
| Mesmo publicador | — | O Android recusa atualizar com assinatura diferente |
| Sem downgrade | Validador | Validador + `versionCode` do Android |
| Origem do arquivo | Prefixo da URL | Prefixo da URL (igual) |

**Riscos a verificar antes de liberar:**
1. **Verificação de desenvolvedor do Android (Google): não bloqueia hoje, acompanhar.** Conferido em 2026-12-19 na [FAQ da Google](https://developer.android.com/developer-verification/guides/faq): a regra que vale desde 30/09/2026 (Brasil, Indonésia, Singapura, Tailândia; Android 8+ certificado) cobre só instalações vindas das "lojas participantes" (Play, Galaxy Store, Xiaomi e outras). APK instalado fora delas "não é afetado ainda", e `adb install` fica livre. A distribuição do kit não passa por loja nem por conta Google. A Google prevê estender a proteção a todo o mundo **a partir de 2027**: se passar a valer para APK fora de loja, um app não registrado pede o "fluxo avançado" no aparelho ou o registro do desenvolvedor (a conta gratuita de distribuição limitada cobre até 50 aparelhos). Reconferir a cada versão do kit.
2. **Play Protect** pode avisar ou bloquear apps de fora da loja. Testar em aparelho real com Play Protect ligado.
3. **Keystore perdida** = nenhum aparelho atualiza mais. Cópia offline obrigatória (mesma regra da chave do manifesto).

## 5. Testes

| Tipo | O quê |
|---|---|
| Unitário (motor) | Manifesto com `android`; escolha da arquitetura; resultado do launcher (`canceled`, `permissionRequired`) volta para `UpdateReady`; `exitAfterLaunch: false` não sai; crítica sem contagem quando a instalação depende do usuário |
| Compatibilidade | Manifesto novo lido pelo código da 0.5.0 (Windows ignora `android`) |
| Pacote Flutter | `disabledReason` no Android; `dataDir`; `beforeExit` não roda no Android; views com os campos novos |
| CLI | `ship manifest --installer-android`; `ci-check` do `versionCode`; `doctor` com debug/release |
| Workflow | `workflow_test.dart`: nenhum segredo nos jobs que rodam código do projeto |
| Manual | Ensaio com `adb reverse` em tablet real: permissão, cancelar, instalar, "Novidades", crítica bloqueando, sem rede, pouco espaço |

## 6. Fases

| # | Fase | Pronto quando |
|---|---|---|
| 0 | Pré-requisitos: regra da Google conferida (risco 1, ✅ 2026-12-19); aparelho de teste com Play Protect; keystore de teste do ship-teste criada pelo responsável | `.apk` assinado instalando à mão no aparelho |
| 1 | Motor: manifesto `android`, launcher com resultado, `exitAfterLaunch`, crítica sem contagem | Testes unitários e de compatibilidade verdes |
| 2 | Plugin Android (Kotlin): permissão, sessão, resultado | App de exemplo instala um `.apk` local e recebe sucesso e cancelamento |
| 3 | Pacote Flutter: settings, controller, steps, views, textos | Exemplo completo no Android com o modal padrão e o `custom` |
| 4 | CLI: `ship.yaml`, `manifest`, `ci-check`, `doctor`, `add release` | Testes do `ship` verdes |
| 5 | Pipeline: `build-android`, `sign-android`, `publish` com dois arquivos | Release de teste num repositório de distribuição de teste |
| 6 | Ensaio Android e documentação (03, 05, 06, 09, 11, 13 e guia novo) | Ensaio documentado executado do zero |
| 7 | Versão 0.6.0: CHANGELOG com o que o projeto precisa fazer (segredos, `ship.yaml`, interface `custom`) | Tag `v0.6.0` |

## 7. Decisões (fechadas em 2026-12-19)

| # | Decisão | Escolha |
|---|---|---|
| 1 | Sessão do `PackageInstaller` × `ACTION_VIEW` | Sessão (3.3) |
| 2 | APK universal × por ABI | Universal |
| 3 | Workflow: estender o `windows-release.yml` × workflow novo com as duas plataformas | Workflow novo (`release.yml` do kit), mantendo o atual para quem só tem Windows |
| 4 | Assinar no `sign-android` sem rodar código do projeto | Sim (3.5) |
| 5 | Notificação do sistema ao terminar o download em segundo plano (`urgent`) | Fora da 0.6.0 |
| 6 | Pasta de dados no Android | `path_provider` como dependência do pacote |
| 7 | HTTP do ensaio liberado só no debug | Arquivo no projeto, gerado pelo `ship add release` e conferido pelo `doctor` |

## 8. Melhorias depois da 0.6.0

- **Atualização sem a confirmação (Android 12+):** quando o próprio app é o instalador de registro, a sessão pode pedir `USER_ACTION_NOT_REQUIRED` e o Android dispensa o toque em **Instalar**. Validar em aparelho real antes de prometer; a regra "não silenciosa" da 0.6.0 continua.
- APK por ABI (menor), notificação ao terminar o download em segundo plano.

## 9. Andamento (lançada na 0.6.0)

| Fase | Estado em 2026-12-23 |
|---|---|
| 0 | ✅ regra da Google conferida (risco 1); keystore de teste do ship-teste criada pelo responsável; emulador de teste |
| 1. Motor | ✅ `LaunchResult`, `UpdateReady.lastAttempt`, crítica sem contagem, `.apk` baixado com a extensão certa, correção da checagem durante a instalação. Testes: app Windows ignora `android`; app Android escolhe o `.apk`; cancelar, permissão e instalar; checagem com a confirmação aberta |
| 2. Plugin Kotlin | ✅ escrito, compilado e validado no emulador (fase 6) |
| 3. Pacote Flutter | ✅ settings (`path_provider`), launcher, controller (Permitir e retomada), views, textos e modal padrão. Testes com o canal simulado |
| 4. CLI | ✅ `android.enabled`, `manifest --installer-android`, `ci-check`, `doctor`, `add release`, `ship build apk` com volta para debug e `android-keygen` (chave de release no computador do responsável) |
| 5. Pipeline | ✅ rodou no ship-teste (0.0.10 a 0.0.12). Correção: a conferência do `apksigner` aceita o formato novo do build-tools (`V3.0 Signer: ...`) |
| 6. Validação | ✅ ship-teste: instalar o `.apk` da release (0.0.10); atualização normal com Permitir, cancelar e instalar (0.0.11); crítica sem contagem e sem pedir a permissão de novo (0.0.12); sem internet; Windows 0.0.9 → 0.0.12 com a contagem e as versões anteriores |
| 7. Docs e lançamento | ✅ docs completas (guia 18, 00, 02, 03, 04, 05, 06, 09, 11, 13, 15, README e README do pacote). Validado no ship-teste: manifestos por plataforma e `platforms` (0.0.13 a 0.0.15), presets do `UpdateAccess` (0.0.16 a 0.0.19). **0.6.0 lançada em 2026-12-23** (tag `v0.6.0`) |

**Diferenças em relação ao plano (decididas na implementação):**

- Sem `exitAfterLaunch`: o `LaunchResult` decide. O app só sai com
  `started` (Windows). `InstallerLauncher.run` é método novo, com padrão
  `launch` + `started`, para não quebrar launchers existentes.
- `InstallerLauncher.requiresUserConfirmation` (no lugar de uma flag na
  configuração) tira a contagem da crítica.
- Estados: o resultado entrou como campo (`UpdateReady.lastAttempt`,
  `UpdateStatusReady.attempt`), não como subclasse nova. Subclasse nova
  quebraria os `switch` exaustivos dos projetos `custom`.
- Workflow novo chamado `app-release.yml` (jobs `build_android` e
  `sign_android`, com sublinhado nas expressões). O manifesto passa a ser
  gerado no `publish`.
- Plugin com `minSdk 21`, para não subir o mínimo do app; a permissão por
  app vale do Android 8 em diante.
- `ship android-keygen` (não estava no plano): a chave continua sendo
  criada só pelo responsável, no computador dele, mas por um comando do kit
  em vez do `keytool` à mão. A senha não aparece nem vai como argumento, o
  `.jks` fica fora de qualquer repositório e o base64 vai da área de
  transferência direto para o secret.
- Um manifesto por plataforma (`version.json` do Windows,
  `version-android.json`) e `platforms` nas notas (não estava no plano):
  versão só para uma plataforma, rara; sem o campo, todas. Com um manifesto
  só, uma versão só para Windows esconderia dos aparelhos Android a última
  versão deles (inclusive uma crítica ainda não instalada). Separados, a
  plataforma de fora mantém o manifesto anterior, com a mesma assinatura.
