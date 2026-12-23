# 04. Configuração do GitHub (uma vez por projeto)

Faça na ordem. Leva uns 15 minutos. Os nomes entre `crases` precisam ser
exatamente esses.

## Visão do que vai existir

| Onde | O quê | Tipo |
|---|---|---|
| Repositório do **kit** (`flutter-ship-kit`) | código do kit e workflow reutilizável | **público** (o workflow de outro repositório só pode ser chamado se for público, ou do mesmo dono com acesso liberado) |
| Repositório do **código** do app | seu projeto, com `release.yml` gerado | privado ou público |
| Repositório de **distribuição** (ex.: `meu-app-dist`) | só releases: `.exe`, `version.json`, `.sig` | **público** |

## 1. Repositório de distribuição

1. GitHub → **New repository**.
2. Nome: ex. `meu-app-dist`. Visibilidade: **Public**.
3. Marque **Add a README file**. Sem nenhum commit, o `gh release create`
   falha ("Repository is empty").
4. Não coloque código aqui. Ele só recebe releases do pipeline.

## 2. Token `DIST_TOKEN`

O pipeline usa este token para criar a release no repositório de distribuição.

1. Foto do perfil → **Settings** → **Developer settings** →
   **Personal access tokens** → **Fine-grained tokens** → **Generate new token**.
2. **Expiration:** até 1 ano. **Anote a data**: quando vence, o `publish`
   falha com 401/403.
3. **Repository access:** *Only select repositories* → só o repositório de
   distribuição.
4. **Permissions** → *Repository permissions* → **Contents: Read and write**.
   (Se a lista não aparecer, confira se escolheu o repositório no passo 3.)
5. Gere e copie (aparece uma vez só).

## 3. Variáveis e secrets no repositório do código

Repositório do código → **Settings** → **Secrets and variables** → **Actions**.

> **Variável ≠ secret.** `UPDATE_DIST_REPO` é **variável** (aba *Variables*).
> Criada como secret, o pipeline recebe vazio e falha com
> `dist-repo inválido: ''`.

**Aba Variables → New repository variable:**

| Nome | Valor |
|---|---|
| `UPDATE_DIST_REPO` | `DONO/meu-app-dist` |
| `FIREBASE_RTDB_URL` | só se usar o Firebase ([07-firebase.md](07-firebase.md)) |

**Aba Secrets → New repository secret:**

| Nome | Valor |
|---|---|
| `DIST_TOKEN` | o token do passo 2 |
| `UPDATE_SIGNING_KEY` | a chave privada: o `ship keygen` copia para a área de transferência e espera você colar aqui |
| `FIREBASE_SA_KEY` | só se usar o Firebase |

Com `android.enabled` no `ship.yaml`: os secrets `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` e a
variável `ANDROID_CERT_SHA256` ([18-android.md §3.5](18-android.md#35-github)).

## 4. Permissões do Actions

Repositório do código → **Settings** → **Actions** → **General**:

- **Actions permissions:** permitir actions (ao menos "Allow ... actions and
  reusable workflows" do seu usuário e de terceiros verificados, ou "Allow all").
- Se o **kit** estiver na mesma conta e for **privado**: no repositório do kit,
  Settings → Actions → General → **Access** → "Accessible from repositories
  owned by the user". O mais simples é deixar o kit público (ele não tem
  nenhum segredo).

## 5. Environment (aprovação manual)

O job `publish` usa o environment `release`.

| Plano / visibilidade do código | O que dá para fazer |
|---|---|
| Repositório **público** (qualquer plano) | Settings → Environments → `release` → *Required reviewers* (você aprova cada publicação) e *Deployment tags* `v*` |
| **Privado** no plano **Free** | Environment sem regras de proteção. O `publish` roda sem aprovação: a proteção é "só quem tem escrita cria tag". Deixe os secrets no **repositório** (passo 3) |
| Privado em Pro/Team/Enterprise | Como o público. Secrets podem ir para o environment |

Com os secrets no environment (em vez do repositório), só o job aprovado os vê.

## 6. Proteção de tags (quando o plano permitir)

Settings → **Rules** → **Rulesets** → New tag ruleset → alvo `v*` → restringir
criação e exclusão a você.

## 7. Conferir

- Faça push do projeto (com `.github/workflows/release.yml`) na branch padrão.
- Aba **Actions** deve listar o workflow **Release** (ainda sem execuções).
- Rode `dart run ship:ship doctor` localmente.

Primeira release: [06-fazer-release.md](06-fazer-release.md).

## Custos

- Repositórios públicos: Actions grátis.
- Privado no Free: 2.000 min/mês. Cada release gasta ~30–40 min (build
  Windows conta em dobro na cota).
- Releases e downloads do repositório de distribuição: sem custo.
