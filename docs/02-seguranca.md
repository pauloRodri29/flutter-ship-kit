# 02. Segurança e precauções

A atualização interna instala programas nas máquinas dos usuários sem
perguntar. Quem conseguir publicar uma "atualização" aceita pelo app controla
essas máquinas. Tudo abaixo existe para que **só você** consiga isso.

Este documento é o **como fazer**. O que o kit protege e o que não protege,
quem pode atacar e os riscos de operação estão em
[16-riscos.md](16-riscos.md).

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
   **Atenção:** o histórico da área de transferência do Windows (Win+V) e a
   sincronização entre dispositivos guardam uma cópia que a limpeza não
   apaga. Desligue os dois antes do `keygen` (Configurações → Sistema → Área
   de transferência) ou use `--no-clipboard` e copie do arquivo de backup.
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
3. Espere os apps atualizarem. Uma máquina que ficar desligada e só voltar
   depois do passo 4 não conhece a chave nova e precisa ser **reinstalada
   manualmente**. Por isso, espere o bastante para as máquinas que abrem
   raramente.
4. Troque o secret `UPDATE_SIGNING_KEY` pela privada nova.
5. Remova a pública antiga de `public_keys.json` numa versão seguinte.

### Chave privada vazou

Quem tem a chave pode assinar atualizações que os apps aceitam **enquanto
eles aceitarem essa chave**. Para entregá-las, ainda precisa publicar no seu
repositório de distribuição (ver [16](16-riscos.md#1-o-que-precisa-ser-verdade-para-o-app-instalar-algo)),
mas trate como vazamento completo. Faça a rotação acima o quanto antes, com urgência `critical` no
passo 2, e remova a antiga assim que possível. Troque também o `DIST_TOKEN`:
sem ele, ninguém publica no seu repositório de distribuição.

### Chave privada perdida (sem cópia)

Não há como assinar para os apps instalados. Gere uma nova com
`ship keygen --replace`, publique, e **reinstale manualmente** o `.exe` novo
em cada máquina. Por isso a cópia offline é obrigatória.

### Chave do Android (`.jks`)

É outra chave: assina o `.apk`, não o manifesto. Perdida, com a senha
esquecida ou vazada: [18 §10](18-android.md#10-chave-perdida-ou-vazada).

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
  código do projeto e dependências) não vê nenhum segredo. Mas o que o
  `build` produz é assinado: uma dependência maliciosa vira uma atualização
  assinada. Revise as dependências.
- O workflow e o `ship` que rodam no `publish` vêm do **repositório do
  kit**, no commit do `ship` gravado no `pubspec.lock` (o `release.yml`
  chama o workflow por esse commit, não pela tag). Quem pode alterar o kit tem acesso à chave na
  próxima release: use sempre uma tag (nunca branch) e restrinja a escrita no
  kit.
- `sign` é sempre seguido de `verify` com as chaves do projeto.
- Actions de terceiros fixadas por SHA de commit (não por tag, que pode ser
  movida).
- Valores do GitHub entram nos scripts só por variável de ambiente (sem
  `${{ }}` dentro de `run`, que permitiria injeção de comando).
- Permissões mínimas (`contents: read`).
- O build distribuído nunca usa o modo de ensaio local (`UPDATE_REHEARSAL_URL`).
  O `ship manifest --base-url` e o `UPDATE_REHEARSAL_VERSION` só aceitam
  endereço local (`127.0.0.1`/`localhost`), e o `ship sign --key-file` é só
  para a chave de teste do ensaio: no pipeline a chave entra apenas pelo
  secret `UPDATE_SIGNING_KEY`.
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
