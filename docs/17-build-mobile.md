# Build mobile (Android e iOS), sem publicar

O `ship build` gera a build de release do app em celular e a guarda pronta
para entregar. Ele pergunta o tipo e o motivo da versão, roda o
`flutter build` com a versão nova, sobe a versão no `pubspec.yaml`, registra
no histórico e copia o arquivo com nome versionado para `release-project/`.
Não há pipeline, nem tag `v*`, nem envio de nada a lugar nenhum.

Ele substitui o trabalho manual: gerar a build, achar o arquivo em
`build/app/outputs/...`, trocar o nome e mover para uma pasta.

Diferente do resto do kit, **não precisa de `ship.yaml`** e funciona em
projeto só mobile. Lê só o `pubspec.yaml`.

## Instalar

Num projeto só mobile, que não tem o kit no pubspec:

```powershell
dart pub global activate --source git https://github.com/pauloRodri29/flutter-ship-kit.git --git-path packages/ship --git-ref v0.5.0
ship build
```

Num projeto que já usa o kit para Windows: `dart run ship:ship build`.

## Uso

```text
> ship build
transfer — versão atual: 1.0.0+8

Formato [apk/appbundle/ipa] (apk):
major = muda o uso ou quebra compatibilidade · minor = função nova · patch = correção, cor, texto, ajuste · build = mesma versão, build de teste
Tipo da versão [major/minor/patch/build] (patch):
Nome do arquivo final (Enter = "transfer"):
Motivo (uma frase com o porquê da build): Cores e bordas novas

Commits desde a última versão:
  - tema novo
Alterações, uma por linha (linha vazia termina; Enter direto usa os commits acima):

1.0.0+8 → 1.0.1+9 (patch), apk → release-project/1.0.1+9/transfer-1.0.1+9.apk
(a entrada do histórico)

Gerar a build? [s = sim / e = editar o texto / N = cancelar]: s
> flutter build apk --release --build-name=1.0.1 --build-number=9 --obfuscate --split-debug-info=...

Versão 1.0.1+9 gerada em release-project/1.0.1+9/:
  transfer-1.0.1+9.apk
Fazer commit de pubspec.yaml, docs/historico-versoes.md e criar a tag android/1.0.1+9? [s/N]:
```

| Pergunta | Enter direto |
|---|---|
| Formato | `apk` (ou o primeiro argumento: `ship build appbundle`) |
| Tipo da versão | `patch` |
| Nome do arquivo final | o `name` do pubspec.yaml (ou `--name`) |
| Motivo | **obrigatório**, pergunta de novo |
| Alterações | usa os commits desde a última build; sem commits, obrigatório |
| Gerar a build? | cancela sem alterar nada |
| Commit e tag? | sem commit (faça à mão) |

O número da versão não é digitado: ele sai do tipo, e o build sobe sempre.
Para uma versão exata use `--set-version X.Y.Z`. Ela precisa ser maior ou
igual à atual, e o `ship` avisa se pulou um número ou não zerou o que devia.

Sem perguntas (script):

```powershell
ship build apk --yes --type patch --name "Transfer" --reason "Cores novas" --change "Tema" --change "Bordas" --commit
```

Todas as opções: [11, build](11-referencia-cli.md#build-apkappbundleipa).

## Que número subir

Pelo versionamento semântico, o número não mede o tamanho da mudança. Ele diz
que **saiu uma entrega nova** e de que tipo:

| Sobe | Quando | Exemplo |
|---|---|---|
| PATCH (Z) | toda entrega sem função nova: correção, cor, borda, texto, ajuste visual | 1.0.0+8 → 1.0.1+9 |
| MINOR (Y) | função nova, compatível com o que existe | 1.0.1+9 → 1.1.0+10 |
| MAJOR (X) | muda o jeito de usar ou quebra compatibilidade (dados, servidor) | 1.1.0+10 → 2.0.0+11 |
| só BUILD (+N) | build de **teste**, que você mesmo instala | 1.0.1+9 → 1.0.1+10 |

O +N sobe em toda build e nunca repete. No Android ele vira o `versionCode`:
com um número menor que o instalado, a instalação por cima é recusada.

No Windows, só o +N não chega ao usuário, porque o pipeline publica por
X.Y.Z. No mobile sem loja, chega: o APK instala de qualquer jeito. Por isso
a regra é: **todo arquivo entregue a alguém sobe pelo menos o PATCH**. Assim,
o número na tela diz o que está instalado no aparelho.

## O que é gravado

Nada é alterado antes de a build dar certo. Se ela falhar, o texto digitado
fica em `.dart_tool/ship/build_draft.json` e é oferecido na próxima vez.

```
release-project/                  ← fora do git (o ship põe no .gitignore)
  1.0.1+9/
    transfer-1.0.1+9.apk
    transfer-1.0.1+9.apk.sha256   ← para conferir o arquivo depois de enviado
    NOTAS.md                      ← a entrada do histórico desta versão
    symbols/                      ← para ler os relatórios de crash desta versão
docs/historico-versoes.md         ← no git: todas as versões, a mais nova no topo
pubspec.yaml                      ← version: 1.0.1+9
```

O nome do arquivo é `<nome>-<X.Y.Z+N>.<ext>`. O nome padrão é o `name` do
pubspec.yaml, então o nome do projeto sempre está lá: no exemplo,
`transfer`; no amorimpcp, `amorimpcp-1.0.1+9.apk`. Para usar o nome de
exibição, responda à pergunta "Nome do arquivo final" ou passe
`--name "Amorim PCP"` (sai `Amorim PCP-1.0.1+9.apk`). Espaço e acento são
aceitos; `\ / : * ? " < > | + # % &` não. Com `--yes`, sem `--name`, fica
o do pubspec. Se a build falhar, o nome fica guardado no rascunho.

- **Por que não em `build/`:** o `flutter clean` apaga a pasta `build/`
  inteira, com todas as versões guardadas.
- **Símbolos:** por padrão a build sai com `--obfuscate`, que embaralha os
  nomes do código. Um crash só é legível com os símbolos **daquela** versão,
  e o `ship` os guarda junto com ela. Para ler um stack trace:
  `flutter symbolize -i <stack.txt> -d release-project/1.0.1+9/symbols/app.android-arm64.symbols`.
  Sem ofuscar: `--no-obfuscate`.
- **`--split-per-abi`:** um APK menor por arquitetura
  (`transfer-1.0.1+9-arm64-v8a.apk`...). Para instalar à mão em celulares
  atuais, use o `arm64-v8a`.
- **Configuração por arquivo** (`--dart-define-from-file=env/app.json`):
  repassada ao `flutter build`.

### Tag `android/1.0.1+9`, nunca `v1.0.1`

O workflow Windows do kit dispara com tags `v*.*.*`, e `v1.0.1+9` casa com
esse padrão. Num projeto com Windows e mobile, uma tag de build mobile
iniciaria a release do Windows. Por isso a tag é `<plataforma>/<versão>`. A
lista de commits sugerida parte da última tag da mesma plataforma.

## Assinatura do Android

O `flutter create` deixa o release assinado com a **chave de debug**:

```kotlin
release { signingConfig = signingConfigs.getByName("debug") }
```

Essa chave é de cada máquina (`~/.android/debug.keystore`). Um APK gerado em
outro PC, ou depois de formatar o seu, **não instala por cima** do que o
usuário tem: ele precisa desinstalar e perde os dados locais. A Play Store
também recusa.

Por isso o `ship build` **recusa** gerar uma versão de entrega (patch, minor,
major) com a chave de debug. A build de teste (`--type build`) sai com um
aviso. `--allow-debug-signing` gera assim mesmo, sabendo do risco.

Para criar a chave de release (uma vez):

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

1. Crie `android/key.properties` (**fora do git**: ponha no `.gitignore`):
   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=C:/Users/voce/upload-keystore.jks
   ```
2. Em `android/app/build.gradle.kts`, leia o arquivo e troque o
   `signingConfig` do release, conforme o guia oficial:
   https://docs.flutter.dev/deployment/android#sign-the-app
3. **Guarde a keystore e as senhas num lugar seguro, com cópia.** Perdida, as
   próximas versões não instalam por cima das antigas. É o mesmo cuidado da
   chave privada do updater ([02-seguranca.md](02-seguranca.md)).

Quem já tem usuários com um APK assinado pela chave de debug: a primeira
versão com a chave nova exige que eles desinstalem uma vez. Avise antes.

## iOS

- **Só num Mac com Xcode.** O Flutter não compila iOS no Windows ou no Linux,
  e o `ship build ipa` recusa fora do macOS.
- **Para instalar em outro aparelho, o `.ipa` precisa ser assinado** com uma
  conta Apple Developer (paga). Os caminhos são o TestFlight, ou um perfil
  ad hoc com os aparelhos cadastrados. Sem isso, o `flutter build ipa` gera
  só o `.xcarchive` e falha ao exportar o `.ipa`.
- O `--no-codesign` gera um `.app` que não instala em aparelho nenhum. Não
  serve para entrega.

## Projeto com Windows e mobile

A versão no `pubspec.yaml` é uma só. Depois de um `ship build` 1.0.1+9, a
próxima release Windows parte dela (`ship prepare 1.0.1` sobe para +10, ou
uma versão maior). O `ship build` mostra essa versão no fim. Se a `v1.0.1`
já foi publicada para Windows (ex.: depois de uma build de teste, que só
sobe o +N), ele sugere a `1.0.2`: o pipeline publica por X.Y.Z e não repete
uma versão. O histórico mobile (`docs/historico-versoes.md`) e as
notas Windows (`release-notes/`) ficam separados.

## Vindo do `tool/release.dart`

O `ship build` saiu do `tool/release.dart` do projeto transfer e mantém o
formato do histórico. Para usar o histórico de lá:

```powershell
ship build --history docs/historico/app.md --dart-define-from-file=env/app.json
```

| | `tool/release.dart` | `ship build` |
|---|---|---|
| Onde a build fica | `build/release/` (o `flutter clean` apaga) | `release-project/<versão>/`, fora do git |
| Símbolos de crash | `build/debug-info`, sobrescritos a cada build | por versão, em `symbols/` |
| Chave de debug | avisa e segue; olhava só o primeiro bloco `release {` | recusa entrega; olha todos os blocos |
| Tag | `v1.2.0+3` (dispararia o workflow Windows) | `android/1.2.0+3` |
| iOS | deixava o Flutter falhar | recusa fora do Mac, explicando |
| Versão exata | não tinha | `--set-version`, com aviso de número pulado |
| Conferir o arquivo entregue | não tinha | `.sha256` e `NOTAS.md` por versão |
| Entrada fechada (EOF) | repetia a pergunta para sempre | para com erro |
| Opções | `--tipo`, `--motivo`... | `--type`, `--reason`... (padrão do `ship`) |

Fica fora do `ship build`: o verificador do projeto
(`tool/docs_check.mjs`). Rode-o antes, à mão ou num script.
