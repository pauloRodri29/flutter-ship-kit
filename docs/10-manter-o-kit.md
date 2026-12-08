# 10. Manter o kit

## Versões

O kit segue `MAJOR.MINOR.PATCH` numa única versão para tudo (os três pacotes,
o workflow e o CLI), publicada como tag `vX.Y.Z` neste repositório.

| Muda | Quando |
|---|---|
| PATCH | correção sem mudar arquivos gerados nem `ship.yaml` |
| MINOR | recurso novo compatível (campo opcional novo, comando novo, modelo melhorado) |
| MAJOR | exige ação nos projetos (formato do `ship.yaml`, manifesto, API do controlador) |

O manifesto (`schema: 1`) só muda em MAJOR e com período de transição: apps
instalados precisam entender o manifesto publicado.

## Publicar uma versão do kit

1. `CHANGELOG.md`: o que mudou e se exige ação.
2. Versão igual em `packages/*/pubspec.yaml` e em
   `packages/ship/lib/src/version.dart` (`kitVersion`).
3. CI verde (`.github/workflows/ci.yml`).
4. `git tag vX.Y.Z && git push origin vX.Y.Z`.

**Uma tag do kit nunca deve ser movida ou apagada:** projetos apontam para
ela no pubspec e no `release.yml`.

Na primeira publicação, ajuste `kitDefaultGit` em
`packages/ship/lib/src/version.dart` para a URL deste repositório (o
`ship init` passa a sugerir sozinho).

## Atualizar um projeto

1. `ship.yaml` → `kit.ref: vX.Y.Z` (leia o `CHANGELOG.md`).
2. Atualizar o CLI global (opcional):
   `dart pub global activate --source git <url> --git-path packages/ship --git-ref vX.Y.Z`.
3. No projeto:
   ```powershell
   dart run ship:ship add release --dry-run   # veja o que muda
   dart run ship:ship add release
   dart run ship:ship add updater
   flutter pub get
   dart run ship:ship doctor
   ```
4. Arquivos que você editou aparecem como `! mantido`: compare e ajuste à mão,
   ou `--force` (guarda `.bak`).
5. Commit. A próxima tag já usa o kit novo.

## Testes do kit

```powershell
cd packages\desktop_updater;         dart test
cd packages\desktop_updater_flutter; flutter test
cd packages\ship;                    dart test
```

| Suíte | Cobre |
|---|---|
| `desktop_updater` | assinatura, manifesto, download retomável, urgência, agendador, RTDB |
| `desktop_updater_flutter` | modal (checklist), rodapé, "Novidades", critérios de aceite, etapas, armazenamento |
| `ship/test/unit_test.dart` | `ship.yaml`, patches (idempotência, CRLF), registro de gerados, BOM |
| `ship/test/cli_test.dart` | fluxo inteiro num projeto falso, como processo: init → add → keygen → prepare → manifest → sign/verify → ci-check → doctor; e que a privada nunca sai no terminal |
| `ship/test/workflow_test.dart` | regras de segurança do workflow reutilizável e do gerado |

Validação manual antes de MINOR/MAJOR: `flutter create` um app de exemplo,
`ship init/add`, `flutter analyze` com cada gerência de estado e o
`build_installer.ps1` gerando o instalador de verdade.

## Onde mexer

| Quero mudar | Arquivo |
|---|---|
| Texto padrão da interface | `packages/desktop_updater_flutter/lib/src/texts.dart` |
| Comportamento de urgência | `packages/desktop_updater/lib/src/urgency_policy.dart` |
| Modelo do instalador / script | `packages/ship/lib/src/templates/windows.dart` |
| Modelo do workflow do projeto | `packages/ship/lib/src/templates/project.dart` |
| Integração por gerência de estado | `packages/ship/lib/src/templates/updater.dart` |
| Validação do `ship.yaml` | `packages/ship/lib/src/config.dart` |
| Pipeline | `.github/workflows/windows-release.yml` (+ `workflow_test.dart`) |

Modelos usam `@@nome@@` (não `{{ }}`, que conflita com o GitHub Actions e com
o Inno Setup). Marcador sem valor é erro: nunca sai arquivo pela metade.
