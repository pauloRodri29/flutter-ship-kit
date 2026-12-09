# 01. Instalação e primeira configuração

## Requisitos

| O quê | Para quê | Como conferir |
|---|---|---|
| Flutter 3.24+ (Dart 3.5+) | app e CLI | `flutter --version` |
| Projeto com a plataforma Windows | o kit é para Windows | existe a pasta `windows/`; senão `flutter create --platforms=windows .` |
| Git e um repositório no GitHub | pipeline e distribuição | `git remote -v` |
| Visual Studio com "Desenvolvimento para desktop com C++" | build Windows local | `flutter doctor` |
| Inno Setup 6 (só para gerar instalador local) | testar o instalador antes da tag | `winget install JRSoftware.InnoSetup --scope user` |

No GitHub Actions nada disso precisa ser instalado: o workflow do kit cuida.

## 1. Instalar o CLI (uma vez por máquina)

```powershell
dart pub global activate --source git https://github.com/pauloRodri29/flutter-ship-kit.git --git-path packages/ship
ship --version
```

- Se `ship` não for reconhecido, adicione `%LOCALAPPDATA%\Pub\Cache\bin` ao
  PATH, ou use `dart pub global run ship:ship` no lugar de `ship`.
- **Recomendado:** prenda numa versão publicada do kit com
  `--git-ref vX.Y.Z` (ex.: `--git-ref v0.3.3`). Sem isso, você instala o
  que estiver no `main` naquele momento, que pode não ter sido publicado. As
  versões existentes estão nas tags do repositório e no `CHANGELOG.md`.
- A tag `v0.1.0` **nunca foi publicada**: a primeira versão publicada do kit
  é a `v0.2.0`.

Depois do `ship add release`, o projeto passa a ter o `ship` como
`dev_dependency`: dentro dele prefira `dart run ship:ship ...`, que usa
**a mesma versão do kit que o pipeline**. O `dart run ship:ship --version`
mostra, na 2ª linha, a tag e o commit do kit no `pubspec.lock`.

## 2. Configurar um projeto

Na raiz do projeto (onde está o `pubspec.yaml`):

```powershell
ship init
```

O `init` detecta e sugere; tecle Enter para aceitar.

| Pergunta | Sugestão vem de | Atenção |
|---|---|---|
| Nome do app | `name` do pubspec | aparece no instalador e no modal |
| app_id | dono do remote + nome | **nunca mude depois da 1ª release** |
| Publicador | dono do remote | aparece em "Aplicativos instalados" |
| Idioma do instalador | `brazilianportuguese` | `english`, `portuguese`, `spanish` |
| Versão do Flutter no CI | `flutter --version` local | a mesma que você usa |
| Gerência de estado | dependências do pubspec | `mobx`, `getx`, `bloc`, `provider`, `none` |
| Repositório do kit | — | URL `https://github.com/pauloRodri29/flutter-ship-kit.git` |

Sem perguntas (CI, scripts): `ship init --yes --kit-git <url>`. Todas as
opções: [11-referencia-cli.md](11-referencia-cli.md#init).

Revise o `ship.yaml` gerado ([03-ship-yaml.md](03-ship-yaml.md)) e siga:

```powershell
ship add release      # instalador, script, notas, arquivo de chaves (o workflow ainda não)
ship add updater      # integração no app
flutter pub get
dart run ship:ship add release   # agora grava o workflow, preso ao commit do kit no pubspec.lock
dart run ship:ship keygen
dart run ship:ship doctor
```

- O primeiro `add release` termina com `ERRO: ... release.yml não foi
  gravado`: é esperado. O `release.yml` chama o workflow do kit **no commit
  do `ship` registrado no `pubspec.lock`**, e o lock só tem o `ship` depois
  do `flutter pub get`. Por isso o segundo `add release`
  ([15 §2.1](15-como-funciona.md#21-o-que-dispara)).
- `add release` e `add updater` aceitam `--dry-run` (mostra sem gravar).
- O que cada um cria e altera: [08-referencia-arquivos.md](08-referencia-arquivos.md).
- O `keygen` pede para você colar a chave privada no GitHub: faça a
  [configuração do GitHub](04-github.md) antes ou durante.

Por fim, ligue a interface no `main.dart`: o `add updater` imprime o trecho
exato para a sua gerência de estado ([05-integrar-no-app.md](05-integrar-no-app.md)).

## 3. Projeto que já tem instalador ou atualização própria

O `ship` não apaga nada seu. Antes de rodar:

1. **Instalador Inno Setup existente:** copie o `AppId` dele para
   `windows.installer_guid` no `ship.yaml`. Com outro GUID, o Windows trata
   como outro programa e instala em paralelo.
2. **Mutex de instância única existente:** use o mesmo nome em
   `windows.mutex`. Se o `main.cpp` já tiver `kSingleInstanceMutex` com outro
   nome, o `add release` só avisa (não altera).
3. **Pasta de dados:** `app.data_folder` é só a pasta do kit (downloads e
   estado). Os dados do seu app continuam onde estão.
4. Rode `ship add release --dry-run` e confira a lista antes de gravar.

Quem já tem o app instalado por `.zip` ou por outro instalador precisa
instalar o primeiro `.exe` do kit **manualmente uma vez**. Dali em diante,
atualiza sozinho.

## 4. Conferir

```powershell
dart run ship:ship doctor
```

Saída `Pronto para release` = pode seguir para a
[primeira release](06-fazer-release.md). Cada `[ERRO]` traz a correção (`→`).
