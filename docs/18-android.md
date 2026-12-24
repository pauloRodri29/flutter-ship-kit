# Atualização interna no Android

Desde a 0.6.0, o app Android se atualiza pelo próprio app, com o mesmo
manifesto, as mesmas notas e a mesma tag da release Windows. O `.apk` sai na
mesma release do `.exe`.

**A instalação não é silenciosa.** O app avisa, mostra as notas, baixa e
confere o `.apk` e abre a confirmação do Android. O usuário toca em
**Instalar**. Instalar sem o toque do usuário exige MDM ou a Play Store, que
estão fora do kit.

## 1. Como fica para o usuário

1. O app verifica nos mesmos momentos do Windows: ao abrir, ao voltar ao
   primeiro plano, nos gatilhos do projeto e no intervalo.
2. Com versão nova, o modal e o rodapé funcionam como no Windows: notas,
   avisos, "Versões anteriores" e critérios do projeto.
3. **Atualizar agora** baixa o `.apk` e confere o tamanho e o SHA-256.
   Depois roda as etapas `beforeInstall` do projeto.
4. Na primeira vez em cada aparelho, o Android pede a permissão "Instalar
   apps desconhecidos" para o app. O modal explica e mostra **Permitir**,
   que abre a tela do sistema. Quando o usuário volta com a permissão
   ligada, a instalação continua sozinha.
5. O Android mostra a confirmação:
   - **Instalar:** o sistema fecha o app e instala por cima. A assinatura é
     a mesma e os dados ficam.
   - **Cancelar:** o app continua aberto e o modal mostra "Instalação
     cancelada", com o botão para tentar de novo.
6. **O Android não reabre o app.** O modal avisa: "Depois de instalar, abra
   o aplicativo de novo". Na abertura seguinte, o "Novidades" aparece uma
   vez.

| Urgência | No Android |
|---|---|
| `normal`, `urgent` | Igual ao Windows: adiamentos, `auto_open`, download em segundo plano |
| `critical` (ou abaixo de `min_supported_version`) | Bloqueia o app até atualizar, como no Windows, mas **sem contagem regressiva**: a instalação depende do toque do usuário |

## 2. Pré-requisitos

| O quê | Por quê |
|---|---|
| Kit 0.6.0 ou mais novo | O `desktop_updater_flutter` traz o código Android: instala pela sessão do `PackageInstaller` e declara `INTERNET` e `REQUEST_INSTALL_PACKAGES` |
| **Chave de release do Android**, fixa | O Android só instala por cima um `.apk` com a mesma assinatura. Com a chave de debug, que é diferente em cada máquina, a atualização é recusada |
| Um formato de Gradle só (`.kts` **ou** `.gradle`) | Com dois arquivos, uma mudança num deles pode não valer. O `ship doctor` recusa |
| `versionCode` vindo do pubspec (`flutter.versionCode`) | O Android recusa instalar um `versionCode` igual ou menor. O `+N` do pubspec é o `versionCode` |
| Aparelho com Android 5.0 ou mais novo | Desde o Android 8, a permissão de instalar é dada por app (passo 4 do fluxo) |

## 3. Configurar (uma vez por projeto)

| Passo | Quem faz | Quando |
|---|---|---|
| [3.1](#31-criar-a-chave-de-release) Criar a chave (`ship android-keygen`) | **o responsável pelas releases**, no próprio computador | uma vez |
| [3.2](#32-gradle-chave-de-release-com-keyproperties-debug-sem-ele) Gradle: um formato só, chave de release com volta para debug | quem desenvolve | uma vez |
| [3.3](#33-ligar-o-android-no-shipyaml) `android.enabled: true` no `ship.yaml` | quem desenvolve | uma vez |
| [3.4](#34-regenerar-os-arquivos) `add release`, `add updater`, `doctor` | quem desenvolve | uma vez (e a cada versão do kit) |
| [3.5](#35-github) Secrets e variável no GitHub | **o responsável pelas releases** | **antes da primeira tag** com o Android ligado |
| [7](#7-primeira-versão-com-a-chave-de-release) Reinstalar o app em cada aparelho | quem cuida dos aparelhos | uma vez, na primeira versão com a chave de release |

Depois disso, cada release sai como sempre (seção 4).

### 3.1 Criar a chave de release

**A chave é criada e guardada por quem é responsável pelas releases, no
próprio computador. Nunca por um agente, nem em chat, e-mail ou pipeline.**
Na raiz do projeto:

```powershell
dart run ship:ship android-keygen
```

O comando:

1. pede a senha duas vezes, sem mostrar na tela (mínimo 8 caracteres, sem
   acento nem espaço). A mesma senha vale para o `.jks` e para a chave;
2. cria o `.jks` **fora do projeto**, em
   `chaves-android/<projeto>-release.jks` na pasta do usuário (outro lugar:
   `--keystore`). Recusa um caminho dentro do projeto ou de outro
   repositório git e nunca sobrescreve um `.jks` que já existe;
3. grava o `android/key.properties` (recusa se ele não estiver no
   `.gitignore` ou se já existir: a chave atual é a que os aparelhos
   aceitam);
4. mostra a impressão **SHA-256** do certificado (variável
   `ANDROID_CERT_SHA256`, passo 3.5);
5. copia o `.jks` em base64 para a área de transferência, espera você colar
   no secret `ANDROID_KEYSTORE_BASE64` e limpa;
6. lista os secrets que faltam cadastrar.

Ele usa o `keytool` do Java (o do `JAVA_HOME`, do PATH ou o do Android
Studio; outro: `--keytool`).

| Guarde | Onde |
|---|---|
| O `.jks` e a senha | Fora do computador também: cofre de senhas e uma cópia offline. Perder a chave significa que nenhum aparelho atualiza mais sem desinstalar o app, e desinstalar apaga os dados locais. Se acontecer: [seção 10](#10-chave-perdida-ou-vazada) |
| Impressão SHA-256 | Variável `ANDROID_CERT_SHA256` no GitHub (3.5). Para ver de novo: `keytool -list -v -keystore <arquivo.jks> -alias release` |

<details>
<summary>Sem o comando (keytool à mão)</summary>

No terminal, fora da pasta do projeto:

```powershell
keytool -genkeypair -v -keystore C:\chaves\meu-app-release.jks `
  -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 10000 -alias release
```

Depois, o `android/key.properties` do passo 3.2 e o base64 do passo 3.5.

</details>

### 3.2 Gradle: chave de release com `key.properties`, debug sem ele

**Antes: um formato só.** Se o projeto tem os dois arquivos em algum par
abaixo, unifique primeiro (logo a seguir, "Dois Gradle no projeto").

| Pasta | Par |
|---|---|
| `android/` | `settings.gradle` e `settings.gradle.kts` |
| `android/` | `build.gradle` e `build.gradle.kts` |
| `android/app/` | `build.gradle` e `build.gradle.kts` (o `doctor` recusa) |

<details>
<summary>Dois Gradle no projeto: como unificar</summary>

Projetos que passaram por versões diferentes do Flutter às vezes ficam com
o arquivo antigo (Groovy, `.gradle`) ao lado do novo (Kotlin, `.kts`). Uma
mudança feita no arquivo que o Gradle não lê não vale, sem erro nenhum.

1. Faça commit de tudo antes: o git é a cópia de segurança.
2. Para cada par, mantenha o `.kts` (o formato do Flutter atual). Compare
   os dois e leve para o `.kts` o que só existe no `.gradle`. Confira
   principalmente:
   - `applicationId` e `namespace`;
   - `minSdk`, `targetSdk`, `compileSdk`;
   - plugins (ex.: `com.google.gms.google-services`, do Firebase) e
     dependências;
   - `signingConfigs`, `buildTypes`, flavors e `resValue`.
3. Diferenças de escrita mais comuns:

   | Groovy (`.gradle`) | Kotlin (`.kts`) |
   |---|---|
   | `minSdkVersion 21` | `minSdk = 21` |
   | `applicationId 'com.exemplo.app'` | `applicationId = "com.exemplo.app"` |
   | `implementation 'grupo:nome:1.0'` | `implementation("grupo:nome:1.0")` |
   | `apply plugin: 'com.google.gms.google-services'` | `plugins { id("com.google.gms.google-services") }` |
   | `signingConfigs.release` | `signingConfigs.getByName("release")` |

4. Apague o `.gradle` de cada par.
5. Confira:
   - `flutter clean` e `flutter build apk --debug` terminam sem erro;
   - o `applicationId` continua **o mesmo**. Se mudar, o Android trata
     como outro app: não atualiza o instalado e fica com os dois;
   - instalado por cima do debug anterior, o app abre com os dados de
     antes;
   - `dart run ship:ship doctor` não acusa "dois Gradle".

Prefere manter o Groovy? Também funciona: apague o `.kts` de cada par e use
o trecho em Groovy abaixo. O importante é sobrar um formato só.

</details>

`android/key.properties`, ignorado pelo git (o `.gitignore` do Flutter já
ignora). O `android-keygen` grava este arquivo; à mão:

```properties
storeFile=C:/chaves/meu-app-release.jks
storePassword=...
keyAlias=release
keyPassword=...
```

`android/app/build.gradle.kts`:

```kotlin
import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    // ...
    defaultConfig {
        // ...
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        getByName("release") {
            // Com key.properties: chave de release. Sem ele (pipeline):
            // debug, e o kit reassina o .apk num job separado.
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else signingConfigs.getByName("debug")
        }
    }
}
```

<details>
<summary>O mesmo em Groovy (<code>android/app/build.gradle</code>)</summary>

```groovy
def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.withInputStream { keystoreProperties.load(it) }
}

android {
    // ...
    defaultConfig {
        // ...
        versionCode flutter.versionCode
        versionName flutter.versionName
    }

    signingConfigs {
        release {
            if (keystorePropertiesFile.exists()) {
                storeFile file(keystoreProperties['storeFile'])
                storePassword keystoreProperties['storePassword']
                keyAlias keystoreProperties['keyAlias']
                keyPassword keystoreProperties['keyPassword']
            }
        }
    }

    buildTypes {
        release {
            // Com key.properties: chave de release. Sem ele (pipeline):
            // debug, e o kit reassina o .apk num job separado.
            signingConfig keystorePropertiesFile.exists() ?
                signingConfigs.release : signingConfigs.debug
        }
    }
}
```

</details>

Por que a volta para debug: no pipeline, o job que compila o projeto **não
recebe segredos**. Ele gera o `.apk` com a chave de debug do runner. Um job
separado, que não roda código do projeto, troca essa assinatura pela de
release ([02-seguranca.md](02-seguranca.md)). O `ship build apk` local
reconhece esse formato: com o `key.properties` presente, sai com a chave de
release.

### 3.3 Ligar o Android no `ship.yaml`

```yaml
android:
  enabled: true
```

O `.apk` publicado se chama `<app.name>-<versão>.apk`, sem espaços (ex.:
`InduX-1.1.0.apk`).

### 3.4 Regenerar os arquivos

```powershell
dart run ship:ship add release
dart run ship:ship add updater
dart run ship:ship doctor
```

O `add release`:
- troca o `.github/workflows/release.yml` para o `app-release.yml` do kit
  (Windows e Android);
- cria `android/app/src/debug/res/xml/network_security_config.xml`;
- liga esse arquivo no `android/app/src/debug/AndroidManifest.xml`.

O arquivo libera HTTP **só para o `127.0.0.1` e só no debug**, para o ensaio
(seção 5). O release continua só com HTTPS.

Com `android.enabled`, o `doctor` confere:
- um Gradle só;
- a chave de release com volta para debug;
- o `versionCode` vindo do pubspec;
- HTTP liberado só no debug;
- nenhum `key.properties`, `.jks` ou `.keystore` no git.

### 3.5 GitHub

**Cadastre antes da primeira tag com `android.enabled: true`.** Sem eles, o
job `sign_android` para com `secret ANDROID_... não configurado` e nada é
publicado, nem o Windows. Cadastre os secrets e rode o pipeline de novo
(**Re-run jobs** na página da execução).

Em **Settings > Secrets and variables > Actions**. Se o projeto usa um
environment (`release`), os secrets podem ficar nele:

| Nome | Tipo | Valor |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | secret | o `.jks` em base64: o `android-keygen` copia para a área de transferência. À mão: `[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\chaves\meu-app-release.jks'))` |
| `ANDROID_KEYSTORE_PASSWORD` | secret | senha do `.jks` |
| `ANDROID_KEY_ALIAS` | secret | `release` (o `--alias` do passo 3.1) |
| `ANDROID_KEY_PASSWORD` | secret | senha da chave (com o `android-keygen`, a mesma do `.jks`) |
| `ANDROID_CERT_SHA256` | **variável** | impressão SHA-256 do certificado (3.1). Opcional, mas recomendada: o pipeline recusa um `.apk` assinado com outra chave |

Os segredos de sempre (`UPDATE_SIGNING_KEY`, `DIST_TOKEN`) continuam
iguais ([04-github.md](04-github.md)).

## 4. Release

Nada muda: `ship prepare X.Y.Z`, commit, push e a tag `vX.Y.Z`
([06-fazer-release.md](06-fazer-release.md)). O pipeline faz o resto:

| Job | Onde | Segredos | Faz |
|---|---|---|---|
| `build` | Windows | nenhum | confere tag, pubspec e notas, testa e gera o instalador |
| `build_android` | Ubuntu | nenhum | gera o `.apk` (chave de debug do runner) |
| `sign_android` | Ubuntu, environment | keystore | **sem checkout do projeto**: reassina com `apksigner`, confere que há uma assinatura só, que não é a de debug, e o certificado esperado |
| `publish` | Ubuntu, environment | chave do manifesto, token | gera e assina **um manifesto por plataforma** (`version.json` do Windows e `version-android.json`), publica `.exe`, `.apk` e manifestos na mesma release, confere o que os apps vão baixar |

Com aprovação manual no environment, o GitHub pede aprovação para o
`sign_android` e para o `publish`.

Os apps Windows continuam lendo o `version.json`, como em todas as versões
do kit. O app Android lê o `version-android.json`.

### 4.1 Versão só para uma plataforma

Por padrão, toda tag sai para Windows e Android, com a mesma versão. Para
publicar só numa (raro: uma correção que só existe numa delas), use
`platforms` nas notas. O `prepare` já cria as notas com as plataformas
habilitadas (com o Android ligado, `["windows", "android"]`): basta apagar
a que não sai. Sem o campo (notas antigas ou feitas à mão), a versão sai
para todas. Notas preparadas **antes** de ligar o Android têm só
`["windows"]`: o `check-notes` e o `ci-check` avisam "esta versão não sai
para android"; acrescente `"android"` à lista antes da tag.

```json
{
  "platforms": ["windows"],
  "urgency": "normal",
  "notes": ["Corrigida a impressão no Windows"]
}
```

| O que acontece | |
|---|---|
| Build | só o da plataforma da lista. A outra nem é gerada |
| Manifesto da outra | copiado da release anterior, **sem mudar nada** (mesma assinatura). Os aparelhos dela continuam vendo a última versão que saiu para eles, inclusive uma crítica que ainda não instalaram |
| Release no repositório de distribuição | título com "(só Windows)" ou "(só Android)"; tem os dois manifestos e só o instalador da plataforma da lista |
| Numeração | a outra plataforma pula esta versão. Ex.: Windows 1.0.1 → 1.0.2 → 1.0.3; Android 1.0.1 → 1.0.3 |
| Histórico de notas | cada manifesto só lista as versões da sua plataforma: o Android que pula para a 1.0.3 não vê as notas da 1.0.2 (só Windows) |

A primeira versão com o Android ligado precisa sair para as duas
plataformas: ainda não existe um `version-android.json` anterior para
manter.

## 5. Ensaio no Android

Como o ensaio do Windows ([15 §10](15-como-funciona.md#10-ensaio-local--rehearsalurl)),
com duas diferenças:

1. No aparelho, `127.0.0.1` é o próprio aparelho. Com o aparelho no USB,
   leve a porta do aparelho ao PC: `adb reverse tcp:8080 tcp:8080`.
2. O manifesto de ensaio é o `version-android.json`, com o `.apk`:
   `ship manifest --version X.Y.Z --build N --installer-android <apk>
   --base-url http://127.0.0.1:8080` (grava `dist/version-android.json`),
   assinado com a chave **de teste**
   (`ship sign --manifest dist/version-android.json --key-file ...`). O
   servidor do ensaio serve em `/latest/download/version-android.json`.

Rode o app pelo F5 com
`--dart-define=UPDATE_REHEARSAL_URL=http://127.0.0.1:8080
--dart-define=UPDATE_REHEARSAL_VERSION=0.9.0+1`. O `.apk` do ensaio precisa
estar assinado com a mesma chave do app instalado (a de debug da sua
máquina, no F5). Para testar só o modal, não toque em instalar.

Cenários para conferir: permissão pela primeira vez, cancelar, instalar,
"Novidades", crítica bloqueando, sem rede.

## 6. No código do projeto

| Ponto | No Android |
|---|---|
| `UpdateSteps.beforeExit` | **Não roda.** O app não fecha sozinho e o usuário pode cancelar. Fechar o banco ali quebraria o app aberto. Grave em disco (flush) o que for preciso em `beforeInstall`, sem fechar nada |
| `UpdateSteps.beforeInstall` | Roda igual, antes de abrir a confirmação |
| Pasta do kit (estado e downloads) | `getApplicationSupportDirectory()/<app.data_folder>`, privada do app |
| Espaço livre | Lido pelo código Android do kit (o critério de disco funciona) |
| Interface `default` e `components` | Já mostram tudo |
| Interface `custom` | Compila sem mudança. Para mostrar os estados novos, veja abaixo |

O que o `custom` recebe:

| Onde | O quê |
|---|---|
| `UpdateModalView.primary` | com a permissão faltando, vira **Permitir** (`controller.allowInstall`) |
| `UpdateStatusReady.attempt` | `LaunchResult.canceled` ou `LaunchResult.permissionRequired`. O `text` já explica |
| `UpdateStatusInstalling.text` | "Confirme a instalação na tela do Android" |
| `UpdateModalView.restartNotice` | "Depois de instalar, abra o aplicativo de novo" |
| `controller.installRequiresUserConfirmation` | `true` no Android |
| `controller.installAttempt` | o mesmo `attempt`, direto do controlador |
| `UpdateTexts` | `confirmInstall`, `installPermissionNeeded`, `allowInstall`, `installCanceled`, `reopenNotice` (opcionais, com padrão em português) |

## 7. Primeira versão com a chave de release

Um app instalado com a chave de debug **não aceita** a versão com a chave
de release por cima. Em cada aparelho, uma vez:

1. Conferir que não há sincronização pendente nem tarefa rodando.
2. Desinstalar. **Isso apaga os dados locais** (login, filas,
   configurações).
3. Instalar o `.apk` novo e fazer login.

Junte essa troca com a primeira versão que já tem a atualização pelo app.
Assim a reinstalação manual acontece uma vez só, e as versões seguintes
chegam pelo app.

## 8. Verificação de desenvolvedor do Android (Google)

Conferido em 2026-12-19 na [FAQ da Google](https://developer.android.com/developer-verification/guides/faq):
- a regra em vigor desde 30/09/2026 (Brasil, Indonésia, Singapura e
  Tailândia; Android 8+ certificado) cobre só instalações vindas das lojas
  participantes (Play, Galaxy Store, Xiaomi e outras);
- `.apk` instalado fora delas não é afetado ainda;
- `adb install` é livre.

A Google prevê estender a regra ao mundo todo a partir de 2027. Se passar a
valer para `.apk` fora de loja, um app não registrado vai pedir o "fluxo
avançado" no aparelho ou o registro do desenvolvedor. A conta gratuita de
distribuição limitada cobre até 50 aparelhos. Reconfira a cada versão do
kit.

## 9. Problemas

| Sintoma | Causa e solução |
|---|---|
| "App não instalado" / "o pacote entra em conflito" | Assinatura diferente da instalada (debug × release): seção 7 |
| O Android recusa por versão | `versionCode` igual ou menor que o instalado: suba o `+N` (`ship prepare` já faz) e use `flutter.versionCode` |
| O modal fica em "Permitir" | O usuário não ligou "Permitir desta fonte". Toque em **Permitir** de novo |
| `sign_android`: `secret ANDROID_... não configurado` | O secret não existe ou tem outro nome (3.5). Cadastre e rode o pipeline de novo; nada foi publicado |
| `sign_android`: "o apk ficou com a chave de debug" | Os secrets do Android estão errados (ex.: o base64 de outro arquivo) |
| `sign_android`: "certificado diferente do esperado" | A keystore dos secrets não é a da `ANDROID_CERT_SHA256`. Não publique: confira qual chave está nos aparelhos |
| `publish`: "a release anterior não tem version-android.json" | Versão com `"platforms": ["windows"]` antes de alguma versão com Android publicada pelo kit 0.6.0. Publique esta versão para as duas plataformas |
| `build_android` falha no Gradle sem `key.properties` | O Gradle exige a chave. Use a volta para debug (3.2) |
| Ensaio: `Cleartext HTTP traffic not permitted` | Falta a configuração de rede do debug: `ship add release` |
| O app não verifica no Android | Build sem `UPDATE_DIST_REPO`: só o pipeline (ou o ensaio) liga a atualização. Um `.apk` do `ship build` local fica com a atualização desligada |
| A versão nova só apareceu depois de tocar em "Verificar atualização" | É o normal. O app procura sozinho ao abrir, ao voltar ao primeiro plano, nos gatilhos do projeto (`notify`) e na reserva, de 2 a 4 h depois da última busca ([15 §4](15-como-funciona.md#4-quando-o-app-checa)). Com o app aberto e na frente, ele só procura de novo num desses momentos. No emulador, clicar na janela não muda nada para o Android: o app continua na frente. Para avisar quem fica com o app aberto o dia todo, use o aviso em tempo real ([07](07-firebase.md)) |
| Ao instalar, o Android mostra um aviso do Play Protect (app desconhecido, não verificado) | O `.apk` não vem de uma loja, e o Play Protect analisa apps instalados por fora. O texto muda conforme a versão do Android. Em geral há **Mais detalhes** e depois **Instalar mesmo assim**. Ele pode propor enviar o app para análise: aceitar ou recusar não muda a atualização. O aviso costuma aparecer na primeira instalação (seção 7) e pode voltar numa atualização. Se o aparelho **bloquear sem opção de instalar**, anote a mensagem e confira a seção 8: a regra da Google pode ter mudado. Não desligue o Play Protect nos aparelhos como solução fixa |
| Perdi a chave, esqueci a senha ou a chave vazou | [Seção 10](#10-chave-perdida-ou-vazada) |
| `ship android-keygen` recusou | A mensagem diz o motivo e o que fazer. As recusas estão no [09](09-problemas.md#na-sua-máquina) |

## 10. Chave perdida ou vazada

Esta é a chave que assina o `.apk` (`.jks`). A chave que assina o
manifesto (`UPDATE_SIGNING_KEY`) é outra e tem o próprio roteiro no
[02](02-seguranca.md#trocar-a-chave).

O kit não faz a rotação de chave do Android (a "linhagem" do APK Signature
Scheme v3). Por isso, trocar a chave sempre significa reinstalar o app à
mão em cada aparelho, como na seção 7.

### Perdida (sem o `.jks` ou sem a senha)

Sem a chave, não há como assinar um `.apk` que os aparelhos aceitem por
cima. Antes de trocar:
- **Há uma cópia** (cofre de senhas, cópia offline)? Recupere o `.jks` e
  continue com ele. Pare aqui.
- **Só o computador perdeu, e os secrets do GitHub estão certos?** As
  releases continuam saindo com a chave certa, porque o pipeline assina com
  os secrets. Mas o GitHub não deixa ler um secret, então não há mais
  cópia: se o secret for apagado, a chave se perde. Faça a troca abaixo
  numa hora tranquila, sem pressa.

Sem cópia:
1. Apague o `android/key.properties`, que aponta para a chave antiga.
2. Rode `ship android-keygen`. Se o `.jks` antigo ainda estiver no lugar
   padrão (senha esquecida), use `--keystore` com outro nome. Não apague o
   antigo: se a senha aparecer, ele volta a servir.
3. No GitHub, troque `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_PASSWORD` e a variável `ANDROID_CERT_SHA256` (3.5).
4. Publique a versão seguinte. Nos aparelhos instalados, o app oferece a
   versão, mas o Android **recusa** instalar por cima (assinatura
   diferente). Ponha um aviso nas notas (`warnings`), por exemplo "Esta
   versão precisa ser reinstalada: fale com o suporte".
5. Em cada aparelho, siga a seção 7: desinstalar (apaga os dados locais) e
   instalar o `.apk` novo. Depois disso, as atualizações voltam a chegar
   pelo app.

### Vazada

O que quem tem a chave consegue fazer:
- **Pela atualização do app, nada sozinho.** O app só instala o `.apk`
  descrito num manifesto assinado com a `UPDATE_SIGNING_KEY`, baixado do
  seu repositório de distribuição e com o SHA-256 conferido
  ([02](02-seguranca.md#o-que-o-app-confere-qualquer-falha--não-instala)).
- **Fora do app, sim.** Pode assinar um `.apk` falso que o Android aceita
  por cima do seu, com acesso aos dados do app, se alguém o instalar à mão
  (um arquivo enviado por mensagem, por exemplo).

O que fazer:
1. Veja o que vazou. Só o `.jks`, sem a senha: o PKCS12 é cifrado com a
   senha, e com uma senha forte o risco é baixo. Ainda assim, planeje a
   troca. O `.jks` **e** a senha: trate como vazamento completo.
2. Avise quem usa os aparelhos: instalar o app só pela atualização do
   próprio app ou pelo `.apk` que você entregar, nunca por arquivo
   recebido.
3. Troque a chave como em "Perdida", passos 1 a 5.
4. Se o vazamento veio do GitHub (secrets, conta), troque também a
   `UPDATE_SIGNING_KEY` e o `DIST_TOKEN` ([02](02-seguranca.md#chave-privada-vazou)).
