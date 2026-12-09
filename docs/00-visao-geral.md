# 00. Visão geral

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
│ release-notes/X.Y.Z.json  notas de cada versão                      │
│ assets/update/public_keys.json  chave(s) PÚBLICA(s)                 │
│ lib/app_update/          integração (gerada pelo ship) + aparência  │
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
- atualização de quem instalou antes de existir a chave (precisa reinstalar
  uma vez).
