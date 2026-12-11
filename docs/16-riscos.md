# 16. Riscos e modelo de ameaças

O [doc 02](02-seguranca.md) diz **como** cuidar das chaves e do pipeline.
Este diz **do que** o kit protege, do que **não** protege, e quais riscos de
operação (não de ataque) você assume ao usar atualização automática. Leia
antes de colocar o primeiro app em produção e sempre que mudar quem tem
acesso aos repositórios.

Como cada verificação funciona está em [15-como-funciona.md](15-como-funciona.md).

## 1. O que precisa ser verdade para o app instalar algo

O app só executa um instalador se **todas** estas condições valem:

1. o `version.json` e o `.sig` vieram de
   `https://github.com/<UPDATE_DIST_REPO>/releases/latest/download/` (HTTPS);
2. a assinatura confere com uma das chaves públicas **embutidas no app**;
3. `app_id` e canal são os do app e a versão é maior que a instalada;
4. o instalador veio de `https://github.com/<UPDATE_DIST_REPO>/releases/download/`;
5. tamanho e SHA-256 batem com o manifesto, no fim do download e de novo
   logo antes de executar.

Portanto, para fazer as máquinas instalarem algo, um atacante precisa de
**duas coisas ao mesmo tempo**: a **chave privada** (para assinar) **e**
permissão de **publicar no repositório de distribuição** (para servir os
arquivos no endereço que o app usa). Na prática, quem controla o
**pipeline** tem as duas.

## 2. Raízes de confiança

Quem controla qualquer item abaixo consegue publicar uma atualização que os
apps aceitam. Trate cada um como acesso de produção.

| Raiz | Por quê | Proteção |
|---|---|---|
| **Chave privada** (`UPDATE_SIGNING_KEY` + cópia offline) | assina o manifesto | só no secret e offline; rotação ([02](02-seguranca.md#trocar-a-chave)) |
| **Escrita no repositório do código** | criar uma tag dispara o pipeline, que assina o que for construído | poucos com escrita; tag protegida; environment com aprovação onde o plano permite ([04](04-github.md)) |
| **Repositório do kit** e a tag em `kit.ref` | o workflow reutilizável e o `ship` do kit rodam no job `publish`, **com a chave privada** | a tag do kit nunca é movida; acesso de escrita restrito; o `release.yml` chama o workflow **preso ao commit** do lock ([15 §2.1](15-como-funciona.md#21-o-que-dispara)): mover a tag não muda o que roda, mas trocar o `kit.ref` e regerar traz o commit novo, então revise o `CHANGELOG.md` do kit antes |
| **Dependências do app** (pacotes do `pubspec.lock`, plugins, ferramentas do build) | rodam no job `build`; um pacote malicioso pode alterar o `.exe`, e o pipeline o assina como legítimo | `pubspec.lock` no git; revise atualizações de dependências; o `build` não vê segredos, mas o que ele produz é assinado |
| **Actions de terceiros** (`checkout`, `flutter-action`, `upload/download-artifact`, `google-github-actions/auth`) | rodam nos jobs | fixadas por SHA de commit, conferido por `workflow_test.dart` |
| **Conta do GitHub** de quem tem acesso | dá acesso a todos os itens acima | autenticação em dois fatores obrigatória |
| **Primeira instalação** | a chave pública chega à máquina dentro do primeiro instalador; se ele foi adulterado, tudo depois é do atacante | distribua o primeiro `.exe` só pelo repositório de distribuição ou por canal interno confiável; confira o SHA-256 (seção 4) |

**A assinatura prova que o arquivo saiu do seu pipeline, não que o código é
seguro.** O que entrou no build (código, dependências) é assinado do mesmo
jeito.

## 3. Cenários de ataque

| Quem / o quê | Consegue | Não consegue |
|---|---|---|
| Alguém na rede (Wi-Fi, proxy, ISP) | bloquear o acesso (o app não atualiza) | trocar manifesto ou instalador (HTTPS + assinatura + SHA-256) |
| Quem tem só o `DIST_TOKEN` | apagar releases (o app para de achar versão nova); marcar uma release antiga como *latest* (os apps ficam onde estão); **republicar um manifesto antigo já assinado** de uma versão maior que a de algumas máquinas | publicar versão nova (não tem a chave); fazer voltar versão (o app recusa downgrade) |
| Quem tem só a chave privada | assinar qualquer manifesto | entregar aos apps sem escrita no repositório de distribuição |
| Quem tem escrita no repositório do código | publicar qualquer versão (cria a tag) | — trate como deploy |
| Quem tem escrita no repositório do kit | alterar o workflow e o `ship` usados por **todos** os projetos na próxima release (com acesso à chave) | — trate como deploy de todos os apps |
| Quem tem acesso total ao Firebase | fazer os apps checarem (só antecipa a consulta ao GitHub) | fazer instalar qualquer coisa |
| Programa malicioso rodando como o usuário | trocar o instalador baixado entre a conferência e a execução; alterar o app instalado (a pasta `%LOCALAPPDATA%\Programs\<App>` é do próprio usuário) | — o kit não defende contra código que já roda na máquina |
| O próprio usuário | adiantar o relógio do Windows para "vencer" o prazo de adiamento da `urgent`; não instalar a `normal` | adiar a `critical` (zero adiamentos); escolher a versão |

### Riscos residuais conhecidos

| Risco | Por quê existe | Como reduzir |
|---|---|---|
| **Manifesto antigo reaproveitado** | o manifesto não expira: um `version.json` assinado continua válido para sempre | apague do repositório de distribuição as releases com problema; para versão perigosa, publique logo uma maior (o app nunca volta) |
| **Congelamento** | quem controla o repositório de distribuição pode servir sempre a mesma versão, e o app não percebe que existe outra | proteja o `DIST_TOKEN` e as contas com acesso ao repositório de distribuição |
| **Instalador sem assinatura Authenticode** | o kit assina o manifesto, não o `.exe` com certificado de código | ver seção 4 |
| **Instalação por usuário** | sem admin, qualquer processo do usuário pode alterar o app instalado | é o preço da atualização sem UAC; para máquinas compartilhadas, controle quem faz login |

## 4. Instalador sem certificado de código (Authenticode)

O kit **não** assina o `.exe` com certificado de código.

| Situação | Efeito |
|---|---|
| Atualização pelo app | **não afeta**: o app baixa por conta própria (sem a marca de "baixado da internet") e confere a assinatura Ed25519 e o SHA-256 |
| Primeira instalação manual (baixada pelo navegador) | o SmartScreen mostra "O Windows protegeu o computador" e "Editor desconhecido": o usuário precisa clicar em "Mais informações" → "Executar assim mesmo" |
| Antivírus | instaladores novos sem assinatura têm mais chance de falso positivo |

Para a primeira instalação:

- entregue o link do repositório de distribuição (ou um canal interno) e
  nunca um `.exe` repassado por e-mail ou chat;
- publique o SHA-256 (o `build_installer.ps1` imprime; também está no
  `version.json`) e, se quiser conferir na máquina:
  `Get-FileHash .\MeuApp-Setup-1.2.0.exe -Algorithm SHA256`.

Assinar com Authenticode exige um certificado comprado e ainda não é suportado
pelo pipeline do kit.

## 5. Riscos de operação

Não são ataques: são formas de o próprio processo dar errado.

### Perder o controle dos apps instalados

| Se você... | Acontece | Volta atrás? |
|---|---|---|
| perder a chave privada sem cópia | nenhuma atualização é aceita | **não**: reinstalar manualmente em cada máquina |
| mudar `app.id`, `release.channel` ou `windows.installer_guid` | os apps instalados ignoram as versões novas, ou o Windows instala um segundo programa | só desfazendo a mudança |
| apagar, renomear ou transferir o repositório de distribuição | o endereço está **compilado** em cada app: eles deixam de achar versões | recriar com o mesmo `dono/nome`; senão reinstalar manualmente |
| publicar um build com outro `public_keys.json` sem a chave atual | essa versão instala, mas depois não aceita mais nenhuma atualização | **não**: reinstalar manualmente |
| deixar o `DIST_TOKEN` vencer | o `publish` falha com 401/403 (nada sai) | sim: token novo ([04](04-github.md#2-token-dist_token)) |

### Versão ruim

- **Não há como voltar versão**: o app recusa versão menor, de propósito.
  Corrija para frente (`1.2.1`) e, se for grave, com `urgent` ou `critical`.
- Apague a release ruim no repositório de distribuição para quem ainda não
  atualizou: o *latest* volta para a anterior.
- **Teste antes da tag.** O pipeline roda `flutter test`, mas não testa o
  app instalado. Para mudança grande, instale o `.exe` gerado localmente
  ([06](06-fazer-release.md#testar-o-instalador-antes-opcional)).
- `min_supported_version` transforma a versão em `critical` para todos
  abaixo dela. Um valor errado força instalação em todas as máquinas.

### Interromper o trabalho do usuário

- **A `critical` instala sozinha** depois de 60 s, quando nada bloqueia. Sem
  critérios de aceite registrados, "nada bloqueia" quer dizer **a qualquer
  momento**, inclusive no meio de um trabalho. Registre em `criteria.dart`
  tudo que não pode ser interrompido ([12](12-criterios-de-aceite.md)).
- O inverso também é risco: um critério que **sempre** recusa (erro, bug,
  `timeout` curto) impede a atualização para sempre, inclusive a `critical`.
  Teste os critérios.
- Ao instalar, o app tem **10 s** para as etapas `beforeExit` (fechar banco,
  salvar). O instalador espera **30 s** o app fechar e depois o Windows
  fecha à força o que sobrou. Escrita em andamento nesse momento pode se
  perder.
- Sem o mutex no `main.cpp` (ou com nome diferente do `setup.iss`), o
  instalador não percebe o app aberto. O `ship doctor` confere.

### Edição num arquivo gerado

O `ship add release` e o `ship add updater` **substituem** os arquivos
gerados, mesmo editados ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).
Uma mudança feita à mão no `setup.iss` ou no `app_update.dart` some no
próximo `add`, e o build seguinte sai sem ela. O `doctor` avisa antes, o
`add` avisa depois, e o `git diff` mostra o que mudou: revise antes do
commit. O que é do projeto fica nos arquivos seus, que o ship não toca:
textos, aparelho e armazenamento no `settings.dart`; extras do instalador no
`setup.extra.iss` ([08](08-referencia-arquivos.md#como-o-ship-trata-o-que-gera)).

O `setup.extra.iss` entra no instalador como se fosse parte do `setup.iss`:
uma linha errada ali pode trocar o `AppId` (o Windows passa a tratar como
outro programa), cancelar a atualização silenciosa (diretiva `AppMutex`) ou
apagar dados do usuário. O modelo lista o que não pode; revise esse arquivo
no code review como revisaria o `setup.iss`.

### Dados

- O kit **não migra dados** entre versões: isso é do seu app.
- O instalador apaga `{app}\data` e sobrescreve a pasta do programa.
  **Nunca guarde dados do usuário na pasta de instalação**
  (`%LOCALAPPDATA%\Programs\<App>`). Use `%APPDATA%` ou
  `%LOCALAPPDATA%\<sua pasta>`.
- A desinstalação também não apaga os dados do app nem a pasta do kit.

### O que fica público

- O repositório de distribuição é **público**: qualquer pessoa baixa o seu
  instalador e lê o `version.json` (versões, datas, notas, avisos).
- O app Flutter compilado não esconde texto: **nunca coloque segredos no
  app** (chaves de API com poder de escrita, senhas). Isso vale com ou sem o
  kit, mas o repositório público torna o binário acessível a todos.
- As notas de versão são públicas: não cite clientes, falhas de segurança
  ainda abertas ou detalhes internos.
- Com Firebase, o caminho `releases/...` é de leitura pública (só a versão e
  a data).

### Rede e plataforma

- Dependência do GitHub: fora do ar, os apps não atualizam (e voltam a
  tentar na próxima checagem).
- **Rede que exige proxy:** o app não usa o proxy do Windows e não consegue
  checar ([15](15-como-funciona.md#8-rede-e-privacidade)).
- Só Windows, x64 (ARM por emulação), instalação por usuário.

## 6. Riscos na máquina de quem publica

- **Área de transferência do Windows:** o `ship keygen` copia a privada e
  limpa depois que você cola. Mas o **histórico da área de transferência**
  (Win+V) e a **sincronização entre dispositivos** guardam uma cópia que a
  limpeza não apaga. Antes do `keygen`, desligue em Configurações → Sistema
  → Área de transferência, ou use `--no-clipboard` e copie do arquivo de
  backup.
- O `chave-assinatura.local.txt` contém a privada. Guarde offline e apague
  (o `doctor` avisa enquanto existir).
- `$env:UPDATE_SIGNING_KEY` numa sessão do PowerShell fica só naquela
  sessão. Remova com `Remove-Item Env:UPDATE_SIGNING_KEY` e nunca grave em
  variável de ambiente permanente.
- O ensaio local exige assinar na máquina: use uma chave **de teste**,
  guardada fora do projeto, e assine com `ship sign --key-file <arquivo>`
  (sem pôr a privada em variável nem na área de transferência). Nunca use
  `--key-file` com a chave de produção
  ([15](15-como-funciona.md#10-ensaio-local--rehearsalurl)).

## 7. Checklist antes de produção

- [ ] Autenticação em dois fatores em todas as contas com acesso aos três
      repositórios e ao Firebase.
- [ ] Escrita no repositório do código só para quem pode publicar.
- [ ] Tag `v*` protegida e environment `release` com aprovação, onde o
      plano permitir ([04](04-github.md)).
- [ ] `DIST_TOKEN` fine-grained, só o repositório de distribuição,
      *Contents: Read and write*, data de vencimento anotada.
- [ ] Chave privada em cópia offline; `.txt` apagado; histórico da área de
      transferência desligado no `keygen`.
- [ ] `kit.ref` numa **tag** do kit, nunca em branch.
- [ ] Critérios de aceite para todo trabalho que não pode ser interrompido.
- [ ] Nenhum dado do usuário na pasta de instalação; nenhum segredo no app.
- [ ] Primeiro instalador entregue por canal confiável, com o SHA-256.
- [ ] Firewall liberando os destinos da [seção 8 do doc 15](15-como-funciona.md#8-rede-e-privacidade).
- [ ] `dart run ship:ship doctor` sem erro.
