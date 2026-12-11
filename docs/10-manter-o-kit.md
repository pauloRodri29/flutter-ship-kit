# 10. Manter o kit

## Versões

O kit segue `MAJOR.MINOR.PATCH` numa única versão para tudo (os três pacotes,
o workflow e o CLI), publicada como tag `vX.Y.Z` neste repositório.

| Muda | Quando |
|---|---|
| PATCH | correção sem mudar arquivos gerados nem `ship.yaml` |
| MINOR | recurso novo compatível (campo opcional novo, comando novo, modelo melhorado) |
| MAJOR | exige ação nos projetos (formato do `ship.yaml`, manifesto, API do controlador) |

Enquanto o kit está em `0.x`, o MINOR também pode exigir ação nos projetos.
O `CHANGELOG.md` diz isso em "**Ação nos projetos:**" a cada versão.

O manifesto (`schema: 1`) só muda em MAJOR e com período de transição: apps
instalados precisam entender o manifesto publicado.

## Publicar uma versão do kit

1. `CHANGELOG.md`: o que mudou e se exige ação, com a data.
2. Versão igual em `packages/*/pubspec.yaml` e em
   `packages/ship/lib/src/version.dart` (`kitVersion`).
3. CI verde (`.github/workflows/ci.yml`).
4. **Validação manual, antes da tag,** num projeto de teste que usa o kit
   por git (não o projeto em produção), apontando para o commit do `main`
   que vai virar a tag (`kit.ref` com o commit; o `doctor` avisa que não é
   uma tag, e é esperado):
   - o fluxo de "Atualizar um projeto" abaixo, a partir da versão anterior;
   - o ciclo real: tag `v*` no projeto de teste, pipeline, publicação e o
     app instalado atualizando ("Novidades da versão");
   - o que o `CHANGELOG.md` da versão pedir (ex.: `urgent` com adiamentos;
     `ship build` do Android com a keystore de release).

   Achou um problema: corrija no `main`, aponte o projeto de teste para o
   commit novo e valide de novo. **A tag sai só no fim, com todas as
   correções numa versão só:** cada tag é uma versão que os projetos
   precisam adotar, e corrigir depois da tag gera uma versão por achado
   (foi o que aconteceu na 0.3.1 a 0.3.3).
5. `git tag vX.Y.Z && git push origin vX.Y.Z`.

**Uma tag do kit nunca deve ser movida ou apagada:** projetos apontam para
ela no pubspec e no `release.yml`, e o workflow dela roda com a chave
privada de cada projeto ([16](16-riscos.md#2-raízes-de-confiança)). Restrinja
quem tem escrita neste repositório e use autenticação em dois fatores.

**Primeira publicação:** a `0.1.0` existiu só no código, sem tag. A primeira
tag é a `v0.2.0`, que também passou a ter `kitDefaultGit` (em
`packages/ship/lib/src/version.dart`) com a URL deste repositório: o
`ship init` sugere sozinho. Se o repositório mudar de endereço, atualize
esse valor.

Antes da tag, confira a documentação: valores que mudaram no código (tempos,
limites, nomes de arquivo) aparecem na tabela de
[15 §12](15-como-funciona.md#12-tabela-de-valores), e riscos novos entram em
[16](16-riscos.md).

## Atualizar um projeto

Leia o `CHANGELOG.md` da versão nova ("**Ação nos projetos:**") e comece
com **tudo commitado**: o `git diff` do fim é o que mostra o que foi
substituído.

1. (Opcional) CLI global na versão nova:
   `dart pub global activate --source git <url> --git-path packages/ship --git-ref vX.Y.Z`.
2. `ship.yaml` → `kit.ref: vX.Y.Z`.
3. No projeto:
   ```powershell
   dart run ship:ship add release   # ainda o ship antigo: troca a tag do ship no pubspec
   flutter pub get                  # daqui em diante roda o ship da versão nova
   dart run ship:ship doctor        # o que a versão nova pede no seu projeto
   dart run ship:ship add release --dry-run   # opcional: o que será substituído
   dart run ship:ship add updater --dry-run
   dart run ship:ship add release   # regera com os modelos novos e prende o workflow ao commit do lock
   dart run ship:ship add updater   # regera a integração e troca a tag do desktop_updater_flutter
   flutter pub get
   dart run ship:ship doctor
   git diff
   ```
   Por que nessa ordem:
   - quem roda o `dart run ship:ship` é o `ship` do `pubspec.lock`. Até o
     `pub get`, é a versão **antiga**: o 1º `add release` só serve para
     trocar a tag no `pubspec.yaml`, e um `doctor` ou `--dry-run` rodado
     antes disso mostra o comportamento antigo;
   - o `dart run` também resolve as dependências sozinho quando o
     `pubspec.yaml` mudou, então um comando logo depois do 1º `add release`
     já pode rodar o `ship` novo. Por isso o `pub get` explícito: deixa
     claro a partir de onde vale a versão nova;
   - o commit da tag nova só entra no `pubspec.lock` depois do `pub get`, e o
     `release.yml` é preso a ele. Sem o 2º `add release`, o `doctor` e o
     `ci-check` do pipeline acusam o `release.yml` num commit diferente do
     lock. O `ship` não roda o `pub get` sozinho: ele mesmo é trocado pelo
     `pub get`.
4. Os gerados são sempre substituídos. Um que você editou aparece como
   `~ substituído (havia edição sua)` e no aviso final: veja o que perdeu
   com `git diff` e leve para o `ship.yaml` ou os arquivos seus
   ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).
5. `flutter analyze` (mudança de API na integração aparece aqui e no
   `doctor`), `doctor` sem erros, commit. A próxima tag já usa o kit novo.

## Testes do kit

```powershell
cd packages\desktop_updater;         dart test
cd packages\desktop_updater_flutter; flutter test
cd packages\ship;                    dart test                 # tudo que der na máquina
cd packages\ship;                    dart test -x flutter -x flutter-net -x iscc   # rápido
```

Tags do `ship`: `flutter` (precisa do Flutter), `flutter-net` (baixa
pacotes; só roda com `CI=true` ou `SHIP_TEST_NET=1`) e `iscc` (precisa do
Inno Setup 6). Sem a ferramenta, o teste fica pulado, não falha.

**Testar uma mudança do kit num projeto, sem tag:** no `pubspec.yaml` do
projeto,

```yaml
dependency_overrides:
  ship:
    path: ../flutter-ship-kit/packages/ship
  desktop_updater_flutter:
    path: ../flutter-ship-kit/packages/desktop_updater_flutter
```

e `flutter pub get`. O `doctor` avisa enquanto o override existir, e o
`add release` mantém o commit que já estava no `release.yml`. Remova antes
de qualquer release. Para testar o caminho real (git), use `kit.ref` com o
commit ou a branch, como na validação manual.

| Suíte | Cobre |
|---|---|
| `desktop_updater` | assinatura, manifesto, download retomável, urgência, agendador, RTDB |
| `desktop_updater_flutter` | modal (checklist), rodapé, "Novidades", critérios de aceite, etapas, armazenamento |
| `desktop_updater_flutter/test/views_test.dart` | as regras da interface (botão por estado, status, checklist, rodapé), sem widgets |
| `desktop_updater_flutter/test/style_test.dart`, `components_test.dart`, `level3_test.dart` | os três níveis de personalização: tokens, peças, builders do zero |
| `desktop_updater_flutter/test/settings_test.dart` | `UPDATE_REHEARSAL_VERSION`: só vale com ensaio local e no formato `X.Y.Z+N` |
| `ship/test/unit_test.dart` | `ship.yaml`, patches (idempotência, CRLF), registro de gerados, BOM |
| `ship/test/update_ui_test.dart` | `updater.ui` e os modelos de `update_ui.dart` / `app_update.dart` por modo; `custom` sem aparência do kit (mesmo critério do `doctor`); nomes em inglês e leitura dos nomes de até a 0.4.0; link da doc na tag |
| `ship/test/update_ui_compile_test.dart` | o que o `add updater` gera (`app_update.dart`, `settings.dart`, `criteria.dart`, `update_ui.dart`, gerência de estado) passa no `flutter analyze` com `flutter_lints`. Também com os nomes de até a 0.4.0 (`ajustes.dart`, `criterios.dart`, `criteriosDeAceite`, `etapas`). Tag `flutter`: os três modos de `updater.ui` com `none` (`--offline`, só com o que o `desktop_updater_flutter` já baixa; precisa do `flutter pub get` nele antes). Tag `flutter-net`: `provider`, `getx`, `bloc` e `mobx`, que baixam pacotes (não estão no cache do CI); roda no CI (`CI=true`) ou com `SHIP_TEST_NET=1`, senão fica pulado. Os dois são pulados sem Flutter. Se o `flutter` cai porque outro processo `flutter` segurava o cache do SDK (Windows, `errno = 32`), o teste tenta de novo até 3 vezes |
| `ship/test/cli_test.dart` | fluxo inteiro num projeto falso, como processo: init → add → keygen → prepare → manifest → sign/verify → ci-check → doctor; e que a privada nunca sai no terminal; nomes de até a 0.4.0 e renomeados à mão; `add criterion` com e sem marca; links da doc nos gerados; ensaio (`manifest --base-url`, `sign --key-file`); aviso do `custom` |
| `ship/test/mobile_build_test.dart` | `ship build` em funções: versão e tipo de mudança, chave de debug do Android, histórico, nome e arquivos guardados |
| `ship/test/build_cli_test.dart` | `ship build` como processo, num projeto falso com um `flutter` falso (`SHIP_FLUTTER`): recusas, rascunho, arquivos em `release-project/`, commit e tag `android/` |
| `ship/test/release_test.dart` | notas da versão, manifesto e assinatura; `http` local só com `allowLoopbackHttp` (ensaio); chave do `--key-file` |
| `ship/test/workflow_test.dart` | regras de segurança do workflow reutilizável e do gerado |
| `ship/test/installer_compile_test.dart` | o `setup.iss` gerado compila no Inno Setup com o `setup.extra.iss` do modelo e com um preenchido (acentos, seções repetidas), e um erro no `setup.extra.iss` faz o ISCC falhar (prova que é incluído). Tag `iscc`; pulado sem o Inno Setup 6 (o `ci.yml` o instala) |

## Interface: onde entra cada regra

- **Regra nova de interface** (qual botão, habilitado ou não, qual texto,
  qual status) entra numa **visão** (`lib/src/ui/views.dart`, no `from(...)`)
  e no `views_test.dart`. **Nunca no widget**: o padrão e os personalizados
  dos projetos usam a mesma visão, e a regra precisa valer para todos.
- **Peça nova** (um bloco que o projeto pode trocar) entra em
  `UpdateComponents`, no widget padrão (pela peça) e nos **três modelos**
  do `update_ui.dart` (`packages/ship/lib/src/templates/update_ui.dart`):
  esqueleto comentado no `components`, desenho no `custom`.
- **Status ou ação nova** numa classe selada (`UpdateStatusView`,
  `UpdateFooterAction`) quebra a compilação do `custom` dos projetos, de
  propósito: trate no modelo `custom` e diga no `CHANGELOG.md` o que os
  projetos precisam acrescentar.
- **Token novo** entra no `UpdateStyle` (opcional, com o valor de hoje como
  padrão), no `resolve`, no `copyWith`/`==` e comentado no modelo `default`.

Validação manual antes de MINOR/MAJOR: `flutter create` um app de exemplo,
`ship init/add`, `flutter analyze` com cada gerência de estado e cada
`updater.ui`, o
`build_installer.ps1` gerando o instalador de verdade.

## Onde mexer

| Quero mudar | Arquivo |
|---|---|
| Texto padrão da interface | `packages/desktop_updater_flutter/lib/src/texts.dart` |
| Comportamento de urgência | `packages/desktop_updater/lib/src/urgency_policy.dart` |
| Modelo do instalador / script | `packages/ship/lib/src/templates/windows.dart` |
| Modelo do workflow do projeto | `packages/ship/lib/src/templates/project.dart` |
| Integração por gerência de estado | `packages/ship/lib/src/templates/updater.dart` |
| Regras da interface (o que mostrar) | `packages/desktop_updater_flutter/lib/src/ui/views.dart` |
| Tokens / peças | `packages/desktop_updater_flutter/lib/src/ui/style.dart` / `components.dart` |
| Modelos do `update_ui.dart` | `packages/ship/lib/src/templates/update_ui.dart` |
| Validação do `ship.yaml` | `packages/ship/lib/src/config.dart` |
| Pipeline | `.github/workflows/windows-release.yml` (+ `workflow_test.dart`) |

Modelos usam `@@nome@@` (não `{{ }}`, que conflita com o GitHub Actions e com
o Inno Setup). Marcador sem valor é erro: nunca sai arquivo pela metade.

**Todo arquivo novo que o `ship` escreve tem um dos três tipos**
([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)):

| Tipo | No código | Regra |
|---|---|---|
| gerado | `GeneratedFiles.write` | nada específico do projeto pode morar nele: o que variar vira campo do `ship.yaml` ou ponto num arquivo seu |
| seu | `GeneratedFiles.createOnly` | o modelo vem comentado e funciona sem edição; os nomes que o gerado usa dele são contrato (mudar exige ação no CHANGELOG e aviso no `doctor`) |
| alterado | `applyPatch` + um `Patch` em `patches.dart` | mudança pontual e idempotente, testada no `unit_test.dart` |

E entra no doc 08, com o tipo.
