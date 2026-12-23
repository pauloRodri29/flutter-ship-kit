# 00. Visão geral

## Por onde começar

| Você quer | Leia, nesta ordem |
|---|---|
| Entender o que é o kit | este documento → [15. Como funciona](15-como-funciona.md) |
| Colocar num projeto | [01](01-instalacao.md) → [04](04-github.md) → [05](05-integrar-no-app.md) → [12](12-criterios-de-aceite.md) → [06](06-fazer-release.md) |
| Avaliar a segurança | [02](02-seguranca.md) → [16. Riscos](16-riscos.md) → [15 §5](15-como-funciona.md#5-uma-checagem-do-começo-ao-fim) |
| Mudar a aparência | [13](13-interface-personalizada.md) |
| Resolver um erro | [09](09-problemas.md) |
| Consultar um campo, arquivo ou comando | [03](03-ship-yaml.md), [08](08-referencia-arquivos.md), [11](11-referencia-cli.md) |
| Gerar APK/IPA sem publicar (celular) | [17. Build mobile](17-build-mobile.md) |
| Atualizar o app Android pelo app | [18. Android](18-android.md) |
| Manter ou publicar o kit | [10](10-manter-o-kit.md) e [14. Biblioteca e geração](14-biblioteca-e-geracao.md) |

## O problema

Um app Flutter Windows distribuído por `.zip` ou `.exe` não se atualiza
sozinho. Cada versão nova exige alguém instalando máquina por máquina, e as
máquinas ficam em versões diferentes.

## A solução em uma frase

O pipeline publica o instalador e um **manifesto assinado** (`version.json`)
num repositório público de releases. O app lê o manifesto, confere a
assinatura com a chave pública embutida, baixa o instalador, confere o hash e
o executa em modo silencioso. O instalador fecha o app, atualiza e o reabre.

## As peças

```
┌──────────────── seu repositório (privado ou público) ───────────────┐
│ ship.yaml                configuração única                         │
│ .github/workflows/release.yml  ──chama──►  kit: windows-release.yml │
│ installer/setup.iss, build_installer.ps1   (gerados pelo ship)      │
│ installer/setup.extra.iss  extras do instalador (seu)               │
│ release-notes/X.Y.Z.json  notas de cada versão                      │
│ assets/update/public_keys.json  chave(s) PÚBLICA(s)                 │
│ lib/app_update/   app_update.dart (gerado) + ajustes, critérios e   │
│                   aparência (seus)                                  │
└─────────────────────────────────────────────────────────────────────┘
        │ tag vX.Y.Z
        ▼
┌──────────────── GitHub Actions (workflow do kit) ───────────────────┐
│ build (Windows, sem segredos)                                       │
│   ship ci-check → flutter test → flutter build windows → Inno Setup │
│   → ship manifest (version.json sem assinatura)                     │
│ publish (Linux, com segredos)                                       │
│   ship sign (UPDATE_SIGNING_KEY) → ship verify → gh release create  │
│   → confere o que foi publicado → (opcional) avisa o Firebase RTDB  │
└─────────────────────────────────────────────────────────────────────┘
        │
        ▼
┌──────────── repositório de distribuição (PÚBLICO, só releases) ─────┐
│ releases/latest:  App-Setup-X.Y.Z.exe, version.json, version.json.sig│
└─────────────────────────────────────────────────────────────────────┘
        │  (o app checa ao abrir, ao voltar da suspensão, a cada 2–4 h,
        │   no "Verificar atualização" e, com Firebase, em segundos)
        ▼
┌──────────────── app instalado ──────────────────────────────────────┐
│ desktop_updater: assinatura → app_id/canal → versão maior → URL     │
│   permitida → bloqueios → download retomável → SHA-256 → instalador │
│ desktop_updater_flutter: rodapé pulsando, modal, "Novidades"        │
│   (visual do kit ou o seu: tokens, peças ou do zero; doc 13)        │
└─────────────────────────────────────────────────────────────────────┘
```

## Como o kit chega ao projeto

- **Biblioteca:** `desktop_updater_flutter` (e o motor `desktop_updater`) e
  o `ship` entram no `pubspec.yaml` por git, presos a uma **tag** do kit
  (`kit.ref`, ex.: `v0.3.0`). O projeto não copia nem edita esse código.
- **Workflow:** o `release.yml` do projeto chama o workflow do kit preso ao
  **commit** dessa tag, lido do `pubspec.lock` (com a tag num comentário).
- **Gerador:** o `ship` escreve três tipos de arquivo. Os **gerados**
  (`release.yml`, `setup.iss`, `app_update.dart`...) são substituídos a
  cada `add`; os **seus** (`ship.yaml`, `settings.dart`, `criteria.dart`,
  `update_ui.dart`, `setup.extra.iss`...) são criados uma vez e nunca mais
  tocados; os **alterados** (`pubspec.yaml`, `main.cpp`...) recebem só
  mudanças pontuais. Tudo o que é do projeto fica nos seus
  ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).
  Nos arquivos gerados no projeto, o código sai em inglês e os comentários
  em português, com links para esta doc na tag do `kit.ref`.

Atualizar o kit é trocar a tag e regenerar
([10](10-manter-o-kit.md#atualizar-um-projeto)).

## Por que dois repositórios no GitHub

- O **código** pode continuar privado.
- Os apps precisam baixar sem login: as releases ficam num repositório
  **público só de distribuição**, sem código. O endereço
  `releases/latest/download/version.json` não tem limite de requisições (ao
  contrário da API do GitHub).

## O que o app faz sozinho e o que você decide

| Decide você (por versão, em `release-notes/X.Y.Z.json`) | O app faz sozinho |
|---|---|
| Urgência: `normal`, `urgent`, `critical` | Checar em momentos seguros, baixar, conferir assinatura e hash |
| Abrir o modal sozinho (`auto_open`) | Esperar o que bloqueia (sincronização, tarefa rodando, bateria) |
| Versão mínima aceita | Mostrar "Novidades" depois de atualizar |
| Avisos que exigem "Estou ciente" | Guardar "Lembrar mais tarde" entre aberturas |

Comportamento de cada urgência: [06-fazer-release.md](06-fazer-release.md#urgência).

## O que o kit garante (e o que não garante)

**Garante:**
- só instala o que foi assinado com a sua chave privada;
- nunca volta versão (downgrade);
- não instala no meio de um trabalho registrado como bloqueio;
- o pipeline recusa a release se tag, pubspec, notas ou chaves não batem.

**Não garante:**
- migração dos seus dados entre versões (é do seu app);
- que a versão nova funcione: teste antes da tag;
- que o código assinado seja seguro: a assinatura prova que saiu do seu
  pipeline, com as dependências que você usou;
- atualização de quem instalou antes de existir a chave (precisa reinstalar
  uma vez);
- atualização em rede que exige proxy, nem instalador com certificado de
  código (Authenticode).

Todos os riscos, de ataque e de operação: [16-riscos.md](16-riscos.md).

## Glossário

| Termo | O que é |
|---|---|
| **kit** | este repositório: os três pacotes, o workflow reutilizável e a documentação |
| **ship** | o CLI do kit. Gera arquivos no projeto e roda os passos da release |
| **`ship.yaml`** | a configuração única do projeto ([03](03-ship-yaml.md)) |
| **manifesto** | o `version.json` publicado (no Android, o `version-android.json`): versão, urgência, notas e o instalador com tamanho e SHA-256 ([15 §2.4](15-como-funciona.md#24-o-manifesto-versionjson-schema-1)) |
| **assinatura** | o `version.json.sig`: Ed25519 sobre os bytes do manifesto, feita com a chave privada |
| **chave pública / privada** | o par Ed25519. A pública vai dentro do app; a privada fica só no secret `UPDATE_SIGNING_KEY` e na sua cópia offline ([02](02-seguranca.md)) |
| **repositório de distribuição** | repositório público do GitHub só com releases (`.exe`, manifesto, assinatura). O app baixa de lá |
| **urgência** | `normal`, `urgent` ou `critical`: quanto o app insiste ([06](06-fazer-release.md#urgência)) |
| **bloqueio** | motivo para não baixar ou não instalar agora (bateria, rede limitada, critério recusado) |
| **critério de aceite** | condição do seu projeto para poder instalar, como "fila de sincronização vazia" ([12](12-criterios-de-aceite.md)) |
| **etapa** | ação do seu projeto antes de instalar (backup) ou antes de fechar (fechar o banco) |
| **"Novidades"** | o modal com as notas, mostrado na primeira abertura depois de atualizar |
| **ensaio** | build local que se atualiza a partir de `127.0.0.1`, para testar o fluxo; o `ship manifest --base-url` e o `ship sign --key-file` montam e assinam o manifesto do ensaio ([15 §10](15-como-funciona.md#10-ensaio-local--rehearsalurl)) |
| **arquivo gerado / seu / alterado** | como o `ship` trata cada arquivo que escreve ([08](08-referencia-arquivos.md)) |
