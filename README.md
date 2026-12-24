# flutter-ship-kit

Kit para publicar apps **Flutter Windows** com **atualização interna**: o app
descobre a versão nova, baixa, confere a assinatura e se reinstala sozinho,
sem loja e sem o usuário baixar nada.

Para levar a outro projeto: cinco comandos e a configuração do GitHub (uma
vez). Depois disso, cada versão nova é `prepare` → commit → tag.

```
flutter create / projeto existente
        │
        ▼
ship init ──► ship add release ──► ship add updater ──► ship keygen ──► ship doctor
 (ship.yaml)   (instalador,          (modal, rodapé,     (par de chaves)   (confere tudo)
               pipeline, notas)      novidades)
        │
        ▼
a cada versão:  ship prepare 1.2.0 ─► commit/push ─► git tag v1.2.0 ─► GitHub Actions publica
```

## O que vem no kit

| Parte | O que é | Onde |
|---|---|---|
| `desktop_updater` | Motor em Dart puro: manifesto assinado (Ed25519), download retomável, urgência, pré-condições | [packages/desktop_updater](packages/desktop_updater) |
| `desktop_updater_flutter` | Interface pronta **ou a sua**: modal, botão "Atualização disponível" pulsando, "Verificar atualização", tela "Novidades". Visual do kit, ajustado por tokens, com peças suas ou desenhado do zero, com as regras sempre no kit | [packages/desktop_updater_flutter](packages/desktop_updater_flutter) |
| `ship` | CLI: gera os arquivos no projeto, gera chaves, prepara a release e roda os passos do pipeline | [packages/ship](packages/ship) |
| Workflow reutilizável | Build Windows, instalador Inno Setup, assinatura e publicação no GitHub Releases | [.github/workflows/windows-release.yml](.github/workflows/windows-release.yml) |

Funciona com **MobX, GetX, Bloc e Provider** (ou nenhum): o controlador é um
`ChangeNotifier` e o `ship` gera a integração da gerência escolhida.

## Começo rápido

Pré-requisitos e detalhes: [docs/01-instalacao.md](docs/01-instalacao.md).

```powershell
# 1. Instalar o CLI (uma vez por máquina)
dart pub global activate --source git https://github.com/pauloRodri29/flutter-ship-kit.git --git-path packages/ship --git-ref v0.6.0

# 2. Na raiz do projeto Flutter (com a pasta windows/)
ship init                 # cria o ship.yaml (pergunta o que não detectar)
ship add release          # kit no pubspec (git, tag do kit.ref), instalador (+ installer/setup.extra.iss, seus extras),
                          # script de build, notas, chaves (o workflow sai no 2º add release)
ship add updater          # integração no app (gerência de estado do ship.yaml)
                          # + lib/app_update/criteria.dart (seus critérios de aceite)
                          # + lib/app_update/update_ui.dart (sua aparência)
                          # + lib/app_update/settings.dart (seus textos, aparelho, armazenamento)
flutter pub get
dart run ship:ship add release  # de novo: workflow preso ao commit do kit no pubspec.lock
dart run ship:ship keygen # par de chaves: pública no projeto, privada no secret
dart run ship:ship doctor # confere tudo

# 3. Configurar o GitHub (uma vez): docs/04-github.md
# 4. Primeira release: docs/06-fazer-release.md
```

> O `ship` nunca cria repositório, secret, tag ou commit por você, e nunca
> mostra a chave privada na tela. Ver [docs/02-seguranca.md](docs/02-seguranca.md).

## Documentação

Nunca usou o kit? Comece pela [visão geral](docs/00-visao-geral.md): ela diz
o que ler em cada situação e traz o glossário.

| # | Documento | Para quê |
|---|---|---|
| 00 | [Visão geral](docs/00-visao-geral.md) | Como as peças se encaixam, o caminho de uma release até o app |
| 01 | [Instalação](docs/01-instalacao.md) | Requisitos, instalar o CLI, configurar um projeto novo ou existente |
| 02 | [Segurança e precauções](docs/02-seguranca.md) | Chaves, o que nunca fazer, trocar chave, chave vazada ou perdida |
| 03 | [ship.yaml](docs/03-ship-yaml.md) | Cada campo: valores, padrão, validação, se pode mudar depois |
| 04 | [GitHub](docs/04-github.md) | Repositório de distribuição, token, variáveis e secrets, plano Free |
| 05 | [Integrar no app](docs/05-integrar-no-app.md) | main.dart, rodapé, textos/tradução, aparência, cada gerência de estado |
| 06 | [Fazer uma release](docs/06-fazer-release.md) | Passo a passo, urgência, notas, o que o pipeline faz, corrigir versão ruim |
| 07 | [Firebase (opcional)](docs/07-firebase.md) | Aviso em tempo real pelo Realtime Database |
| 08 | [Arquivos gerados](docs/08-referencia-arquivos.md) | Cada arquivo criado ou alterado, de que tipo é (gerado, seu, alterado) e onde vai cada personalização |
| 09 | [Problemas e soluções](docs/09-problemas.md) | Erros conhecidos: sintoma → causa → solução |
| 10 | [Manter o kit](docs/10-manter-o-kit.md) | Versões do kit, atualizar projetos, publicar o kit, testes |
| 11 | [Referência do CLI](docs/11-referencia-cli.md) | Cada comando: entradas, saídas, arquivos, códigos de saída |
| 12 | [Critérios de aceite](docs/12-criterios-de-aceite.md) | O que precisa estar certo para instalar (fila vazia, nada rodando...) e as etapas antes de instalar/fechar, por projeto |
| 13 | [Interface personalizada](docs/13-interface-personalizada.md) | O visual do kit ou o do seu sistema de design: tokens, peças trocáveis ou modal/rodapé/"Novidades" do zero |
| 14 | [Biblioteca e geração](docs/14-biblioteca-e-geracao.md) | Como o kit chega ao projeto: dependência presa a uma tag, workflow preso ao commit, arquivos gerados (substituídos), seus (nunca tocados) e alterados |
| 15 | [Como funciona por dentro](docs/15-como-funciona.md) | Cada etapa da tag ao app reaberto: pipeline, manifesto, validação, estados, download, instalador, arquivos na máquina, rede, tempos e limites |
| 16 | [Riscos e modelo de ameaças](docs/16-riscos.md) | O que o kit protege e o que não protege, raízes de confiança, riscos de operação e checklist antes de produção |
| 17 | [Build mobile](docs/17-build-mobile.md) | `ship build`: APK/AAB/IPA local com versão, histórico e arquivo versionado em `release-project/`, sem publicar |
| 18 | [Atualização no Android](docs/18-android.md) | O `.apk` na mesma release do Windows e a atualização pelo app (o usuário confirma): chave de release (`ship android-keygen`), Gradle, secrets, pipeline, ensaio |

## Limites atuais

- **Windows** (x64; ARM por emulação) e **Android** (`.apk`, desde a 0.6.0;
  a instalação pede a confirmação do usuário: [docs/18](docs/18-android.md)).
  iOS, macOS e Linux: release manual
  (ver [docs/06](docs/06-fazer-release.md#outras-plataformas)).
- **GitHub** para código, pipeline e distribuição.
- Instalação **por usuário** (sem admin), em `%LOCALAPPDATA%\Programs\<App>`.
- O instalador não tem certificado de código (Authenticode): a primeira
  instalação manual mostra o aviso do SmartScreen.
- O app não usa o proxy do Windows: em rede que exige proxy, não atualiza.
- Detalhes e outros riscos: [docs/16](docs/16-riscos.md).
