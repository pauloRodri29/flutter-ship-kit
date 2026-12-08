# 07. Aviso em tempo real pelo Firebase (opcional)

Sem o Firebase, o app descobre a versão nova ao abrir, ao voltar da
suspensão, no "Verificar atualização" e a cada 2–4 horas. Com o Firebase
Realtime Database, descobre **em segundos** depois da publicação.

O Firebase é só um **aviso de "vá checar"**: a decisão continua sendo do
manifesto assinado. Mesmo com acesso total ao banco, ninguém consegue fazer o
app instalar algo.

Não usa o SDK do Firebase no app (é streaming REST em Dart puro): nada para
adicionar no `pubspec` nem no Windows.

## 1. Criar o banco

1. [console.firebase.google.com](https://console.firebase.google.com) → projeto
   novo (ou existente). Plano Spark (grátis) basta.
2. **Build → Realtime Database → Create database** (qualquer região).
3. Aba **Rules**, cole e publique:

```json
{
  "rules": {
    ".read": false,
    ".write": false,
    "releases": {
      ".read": true,
      ".write": false
    }
  }
}
```

Leitura pública só em `releases/` (o app lê sem login). Escrita: ninguém pelas
regras; só a conta de serviço do pipeline (que ignora regras).

4. Copie a URL do banco: `https://<projeto>-default-rtdb.firebaseio.com`
   (ou `...firebasedatabase.app` em outras regiões).

## 2. Conta de serviço (para o pipeline escrever)

1. Console do Firebase → ⚙️ **Project settings** → **Service accounts** →
   **Generate new private key** → baixa um JSON.
2. Ou, com menos permissão: Google Cloud Console → IAM → conta de serviço nova
   com o papel **Firebase Realtime Database Admin** → chave JSON.
3. Esse JSON é um segredo: não vai para o git.

## 3. GitHub

No repositório do código (Settings → Secrets and variables → Actions):

| Tipo | Nome | Valor |
|---|---|---|
| Variável | `FIREBASE_RTDB_URL` | a URL do passo 1.4 (sem `/` no fim) |
| Secret | `FIREBASE_SA_KEY` | o conteúdo inteiro do JSON |

## 4. ship.yaml

```yaml
release:
  firebase_rtdb_path: releases/meu_app/stable
```

O caminho precisa começar por `releases/` (as regras só liberam leitura lá).
Use um por app e canal. Rode `dart run ship:ship add release` (não muda
arquivos, mas confere) e faça a próxima release: o caminho e a URL entram no
app pelo build.

## Como funciona

- No `publish`, depois de conferir a release, o pipeline grava
  `{"version": "1.2.0", "published_at": "..."}` em
  `<url>/<firebase_rtdb_path>.json`.
- O app mantém uma conexão de streaming nesse caminho. Mudou para uma versão
  diferente da instalada → checa o manifesto na hora.
- Caiu a conexão / acordou da suspensão → reconecta; se não conseguir, segue
  pela checagem a cada 2–4 h.

## Desligar

Apague a variável `FIREBASE_RTDB_URL` **ou** deixe `firebase_rtdb_path: ''`.
O passo do Firebase é pulado e os apps novos não abrem a conexão.

## Rede corporativa

Libere no firewall: `github.com`, `objects.githubusercontent.com`
(downloads das releases) e, com Firebase, `*.firebaseio.com` /
`*.firebasedatabase.app`.
