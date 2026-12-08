# 02. Segurança e precauções

A atualização interna instala programas nas máquinas dos usuários sem
perguntar. Quem conseguir publicar uma "atualização" aceita pelo app controla
essas máquinas. Tudo abaixo existe para que **só você** consiga isso.

## As chaves

| | Chave PÚBLICA | Chave PRIVADA |
|---|---|---|
| Para quê | o app confere a assinatura | o pipeline assina o manifesto |
| Onde fica | `assets/update/public_keys.json` (no git e dentro do app) | secret `UPDATE_SIGNING_KEY` no GitHub + cópia offline sua |
| Pode vazar? | sim, é pública | **não**: quem tem consegue publicar atualização |
| Se perder | gera de novo a partir da privada (`ship public-key`) | os apps instalados não aceitam mais atualização (ver abaixo) |

### Regras

1. **A privada nunca vai para o git**, nem para chat, e-mail, print ou
   issue. O `ship keygen` grava em `chave-assinatura.local.txt`, que o
   `ship add release` coloca no `.gitignore`, e recusa gravar dentro do
   projeto se o git não estiver ignorando o arquivo.
2. **A privada nunca aparece no terminal.** `keygen` copia para a área de
   transferência e limpa depois. `sign` e `public-key` só mostram a pública.
3. **A privada entra só por variável de ambiente** (`UPDATE_SIGNING_KEY`),
   nunca por argumento: argumentos ficam no histórico do shell e em logs.
4. **Guarde a cópia offline** (cofre de senhas, drive pessoal) e **apague o
   `.txt` do computador**. O `ship doctor` avisa enquanto ele existir.
5. **Peça e compartilhe só a pública.** Para conferir se um secret bate com o
   projeto, use `ship public-key` (com a variável definida) ou o `doctor`: nunca
   exiba a privada.

### Conferir se o secret é o par certo

O `ship sign` recusa assinar quando a chave do secret não é par de nenhuma
chave do projeto, e explica o erro ("NÃO é par"). Localmente:

```powershell
$env:UPDATE_SIGNING_KEY = Get-Clipboard   # cole a privada só nesta sessão
dart run ship:ship doctor                 # diz se é par de uma chave do projeto
Remove-Item Env:UPDATE_SIGNING_KEY
```

## Trocar a chave

A pública vai **dentro do app**. Um app só aceita manifestos assinados por
uma das chaves que ele já conhece. Por isso a ordem importa.

### Troca planejada (rotação)

1. `dart run ship:ship keygen --add` → a nova pública entra **ao lado** da
   antiga. Ainda **não** troque o secret.
2. Publique uma versão (assinada com a chave **antiga**, que ainda está no
   secret). Ela leva as duas públicas para dentro dos apps.
3. Espere os apps atualizarem.
4. Troque o secret `UPDATE_SIGNING_KEY` pela privada nova.
5. Remova a pública antiga de `public_keys.json` numa versão seguinte.

### Chave privada vazou

Quem tem a chave pode publicar atualização **enquanto os apps aceitarem
essa chave**. Faça a rotação acima o quanto antes, com urgência `critical` no
passo 2, e remova a antiga assim que possível. Troque também o `DIST_TOKEN`:
sem ele, ninguém publica no seu repositório de distribuição.

### Chave privada perdida (sem cópia)

Não há como assinar para os apps instalados. Gere uma nova com
`ship keygen --replace`, publique, e **reinstale manualmente** o `.exe` novo
em cada máquina. Por isso a cópia offline é obrigatória.

### Primeira chave

`ship keygen` (sem flags) só funciona com a lista vazia. Com chaves já
cadastradas, ele exige `--add` ou `--replace`, para não trocar por engano.

## O que o app confere (qualquer falha = não instala)

1. Assinatura Ed25519 sobre os bytes exatos do `version.json`.
2. `app_id` e canal iguais aos do app.
3. Versão maior que a instalada (sem downgrade).
4. URL do instalador HTTPS e dentro de
   `https://github.com/<dist-repo>/releases/download/`.
5. Tamanho e SHA-256 do instalador no fim do download e de novo logo antes
   de executar.

## O pipeline

Regras travadas por teste (`packages/ship/test/workflow_test.dart`): se
alguém enfraquecer o workflow, o CI do kit falha.

- A chave privada e o token só existem no job `publish`; o `build` (que roda
  código do projeto e dependências) não vê nenhum segredo.
- `sign` é sempre seguido de `verify` com as chaves do projeto.
- Actions de terceiros fixadas por SHA de commit (não por tag, que pode ser
  movida).
- Valores do GitHub entram nos scripts só por variável de ambiente (sem
  `${{ }}` dentro de `run`, que permitiria injeção de comando).
- Permissões mínimas (`contents: read`).
- O build distribuído nunca usa o modo de ensaio local (`UPDATE_REHEARSAL_URL`).
- O workflow gerado passa os secrets um a um (nunca `secrets: inherit`).

## Precauções do dia a dia

- **Tag publica para todo mundo.** O `ship` nunca cria tag; confira
  `ship doctor` e `ship check-notes` antes.
- **Não distribua instalador gerado na sua máquina:** o que vai para os
  usuários é o que o pipeline publica. Um build com `-RehearsalUrl` (ensaio)
  nunca deve sair do seu PC.
- **`DIST_TOKEN` com validade:** anote a data e troque antes de vencer
  ([04-github.md](04-github.md#2-token-dist_token)).
- **Tag protegida** (quando o plano permitir): só quem publica cria `v*`.
- **Quem tem permissão de escrita no repositório de código pode publicar**
  (criando uma tag). Trate essa permissão como permissão de deploy.
