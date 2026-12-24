[← Índice](README.md)

# 17. Pendências do kit (`flutter-ship-kit`)

> Melhorias que o kit precisa, encontradas ao usar o kit no AmorimPCP. Levantamento de 2026-12-10, com o kit na **v0.4.0**. Cada item diz o problema, onde ele está no kit, o efeito no AmorimPCP e uma proposta. Ao resolver um item no kit, marque aqui com a versão que trouxe a correção.

## Resumo por prioridade

| # | Pendência | Prioridade | Por quê | Situação |
|---|---|---|---|---|
| 1 | [Nomes gerados em português × projeto em inglês](#1-nomes-gerados-em-português--projeto-em-inglês) | **Alta** | O próximo `ship add updater` quebra a compilação do AmorimPCP | ✅ 0.5.0 (código em inglês, comentários em pt-BR; CLI segue em pt-BR) |
| 2 | [Arquivos gerados apontam para docs que não estão no projeto](#2-arquivos-gerados-apontam-para-docs-que-não-estão-no-projeto) | Média | Quem abre o projeto não encontra o guia citado | ✅ 0.5.0 |
| 3 | [Versão com build no rodapé](#3-versão-com-build-no-rodapé) | Média | Rodapé e modal mostram a versão em formatos diferentes | ✅ 0.5.0 |
| 4 | [Histórico de notas quando o usuário pula versões](#4-histórico-de-notas-quando-o-usuário-pula-versões) | Média | Quem pula versões só vê as notas da última | ✅ 0.5.0 (propostas 1, 2 e 3; a 4 fica aberta) |
| 5 | [Pré-visualização da interface](#5-pré-visualização-da-interface) | Média | Não dá para ver o modal com hot reload sem um ensaio inteiro | ✅ 0.7.0 (`appUpdatePreview()`, validado no app de teste) |
| 6 | [Ensaio local trabalhoso](#6-ensaio-local-trabalhoso) | Média | São 7 passos manuais, com um ajuste à mão no manifesto | 🟡 0.5.0 em parte (`--base-url`, `--key-file`, `UPDATE_REHEARSAL_VERSION`); `ship rehearsal` aberto |
| 7 | [Modos de interface: o que falta](#7-modos-de-interface-o-que-falta) | Baixa | Pontos de melhoria nos três modos | 🟡 0.5.0 em parte (ver o item) |
| 8 | [Outros pontos conhecidos](#8-outros-pontos-conhecidos) | Baixa | Rede limitada, Android, teste instável | 🟡 teste instável (0.4.0) e Android (0.6.0) resolvidos; o resto aberto |
| 9 | [Modo `custom`: o que é do kit e o que deveria ser do projeto](#9-modo-custom-o-que-é-do-kit-e-o-que-deveria-ser-do-projeto) | Média | Ícones, tons e pulsar ainda vêm do kit no `custom` e podem mudar ao atualizar o kit | ✅ 0.5.0 (validado; ver respostas no item) |
| 10 | [Atualização interna no Android (APK)](18-atualizacao-android.md) | Média | O app Android só recebe versão nova por `.apk` manual | ✅ 0.6.0 (validado no app de teste) |

> **0.7.0 lançada em 2026-12-24** (tag `v0.7.0`): pré-visualização da
> interface (item 5) e `platforms` sempre preenchido pelo `prepare`. Antes:
> 0.6.0 em 2026-12-23 (releases 0.0.10 a 0.0.19, Windows e Android) e 0.5.0
> em 2026-12-11 (releases 0.0.7 a 0.0.9). Para atualizar um projeto:
> `kit.ref: v0.7.0` no `ship.yaml`, depois `ship add release` e
> `ship add updater` (doc 10).

## 1. Nomes gerados em português × projeto em inglês

**Problema.** O kit gera nomes de arquivo, nomes no código, marcadores e comentários em português. O AmorimPCP passou para inglês, renomeando os arquivos e editando à mão o `app_update.dart`, que é **gerado**:

| No kit (gera) | No AmorimPCP (hoje) |
|---|---|
| `criterios.dart` | `criteria.dart` |
| `ajustes.dart` | `settings.dart` |
| `criteriosDeAceite` | `acceptanceCriteria` |
| `etapas` | `stages` |
| `update_ui_<modo>_exemplo.dart` | — |
| `// ship:novos-criterios` (marcador do `add criterion`) | **não existe mais** no `criteria.dart` |

**Efeito hoje no AmorimPCP:**
- **`ship add updater` quebra a compilação:** ele regrava o `app_update.dart` importando `ajustes.dart` e `criterios.dart` e usando `criteriosDeAceite` e `etapas`, que não existem mais.
- **`ship add criterion` não funciona:** ele procura o arquivo `criterios.dart` e, dentro dele, o marcador `// ship:novos-criterios`. Os dois sumiram no AmorimPCP.
- **`ship doctor` aponta o `app_update.dart` como editado à mão:** o hash não bate com o `.ship/generated.json`.
- **Comentários gerados citam os nomes antigos:** por exemplo, "fica em ajustes.dart, criterios.dart e update_ui.dart" no `app_update.dart`.

**Enquanto o kit não muda:** não rode `ship add updater` nem `ship add criterion` no AmorimPCP. Se precisar rodar, refaça depois a edição dos nomes no `app_update.dart` e confira com `flutter analyze`.

**✅ Resolvido na 0.5.0.** Decisão: **código em inglês, comentários em pt-BR** (mensagens da CLI continuam em pt-BR). O que mudou:
- Gera `settings.dart`, `criteria.dart`, `acceptanceCriteria`, `stages`, `// ship:new-criteria`, `update_ui_<mode>_example.dart`. Os nomes no código dos exemplos e do modelo `custom` também passaram para o inglês.
- **Sem migração obrigatória:** o `ship add updater` lê os nomes que o projeto tem, ou seja, o arquivo (inglês ou o antigo) e os símbolos declarados no arquivo de critérios (`final X = <UpdateCriterion>[`, `final Y = UpdateSteps(`), e gera o `app_update.dart` com eles. No AmorimPCP isso inclui `stages`. Projetos em português (ex.: o app de teste) continuam funcionando.
- `ship add criterion`: aceita as duas marcas; sem marca, insere antes do `];` da lista de critérios.
- `doctor`: avisa se o `app_update.dart` não usa os nomes do projeto (caso do AmorimPCP hoje, editado à mão) e informa quando há nomes antigos.
- **No AmorimPCP, depois da tag:** `ship add updater` regera o `app_update.dart` com `settings.dart`, `criteria.dart`, `acceptanceCriteria` e `stages`, sem quebrar. O `doctor` deixa de apontar edição à mão.
- Fora desta versão: `--lang` para a CLI e a migração automática (`ship migrate`). Com a detecção, nenhuma das duas é necessária.

**O que está em português no kit (levantamento):**
- **Nomes de arquivo gerados:** `criterios.dart`, `ajustes.dart`, `update_ui_<modo>_exemplo.dart` (`packages/ship/lib/src/templates/updater.dart`).
- **Nomes no código gerado:** `criteriosDeAceite`, `etapas`, e nos exemplos `regraSincronizacao` e afins.
- **Marcadores:** `// ship:novos-criterios`.
- **Comentários dos arquivos gerados:** `app_update.dart`, `release.yml`, `setup.iss`, `build_installer.ps1`, `ship.yaml`, `release-notes/README.md`.
- **Mensagens da CLI e erros:** "url precisa ser https", "o build precisa ser maior que o atual"...
- **Documentação dos pacotes** (`///`) e a pasta `docs/` do kit.
- **Textos da interface:** já são traduzíveis (`UpdateTexts`). Confirmar que existe padrão em inglês além do `UpdateTexts.pt`.

**Proposta:**
1. **Código em inglês:** nomes de arquivo, nomes no código, marcadores e comentários dos arquivos gerados. Ex.: `criteria.dart`, `settings.dart`, `acceptanceCriteria`, `stages`, `// ship:new-criteria`, `update_ui_<mode>_example.dart`.
2. **Ou nomes configuráveis** no `ship.yaml`, se for preciso manter projetos antigos em português:
   ```yaml
   updater:
     files: { criteria: criteria.dart, settings: settings.dart }
     names: { criteria: acceptanceCriteria, steps: stages }
   ```
3. **Migração sem quebrar:** o `ship add updater` detecta os nomes antigos e oferece renomear (ou um `ship migrate`). O `doctor` avisa da diferença.
4. **Textos para o usuário final continuam traduzíveis:** `UpdateTexts.pt`, `UpdateTexts.en` e textos do app.
5. **Mensagens da CLI:** escolher um idioma só, ou `--lang pt|en`. Hoje elas misturam o idioma do kit com o do projeto.

## 2. Arquivos gerados apontam para docs que não estão no projeto

**Problema.** Os comentários dos arquivos gerados citam caminhos relativos da documentação do kit, que não existem no projeto:

| Arquivo no AmorimPCP | Cita |
|---|---|
| `app_update.dart` | `docs/05-integrar-no-app.md do kit` |
| `criteria.dart` | `docs/12-criterios-de-aceite.md do flutter-ship-kit` |
| `settings.dart` | `docs/05-integrar-no-app.md do flutter-ship-kit` |
| `update_ui.dart` | `docs/13-interface-personalizada.md do flutter-ship-kit` |
| `.github/workflows/release.yml` | `docs/06-fazer-release.md do kit`, `docs/04-github.md do kit` |
| `installer/setup.extra.iss` | `docs/08-referencia-arquivos.md do kit` |
| `ship.yaml` | `docs/03-ship-yaml.md do kit`, `docs/07-firebase.md`, `docs/13-interface-personalizada.md do kit` |
| `release-notes/README.md` (gerado) | `docs/06-fazer-release.md do kit` (já trocado à mão no AmorimPCP para `docs/docs-release`) |

**Proposta:**
- Usar o **link completo do repositório do kit, na tag usada**. Ex.: `https://github.com/pauloRodri29/flutter-ship-kit/blob/v0.4.0/docs/06-fazer-release.md`. Assim o link abre a doc da versão certa.
- Ou uma opção no `ship.yaml` (`docs.release: docs/docs-release/README.md`) para os arquivos gerados apontarem para a doc do próprio projeto.
- ~~O `release-notes/README.md` não deveria ser regravado se o projeto o editou.~~ **Já era assim:** ele é criado uma vez (`createOnly`) e o ship nunca mais o toca. A edição do AmorimPCP está segura.

**✅ Resolvido na 0.5.0.** Os arquivos gerados e os modelos usam o link completo na tag do `kit.ref` (ex.: `https://github.com/pauloRodri29/flutter-ship-kit/blob/v0.5.0/docs/06-fazer-release.md`). As mensagens de "próximos passos" da CLI também. Os gerados acompanham a tag a cada `add`; os arquivos do projeto ficam com a tag de quando foram criados. A opção `docs.release` no `ship.yaml` não foi feita: o link na tag já resolve.

## 3. Versão com build no rodapé

**Problema.** O modal mostra `1.0.0+8` (`UpdateModalView.from` monta `versão+build`), mas o rodapé recebe só `1.0.0`: `versionLabel(c.installedVersion)` não recebe o build.

**No AmorimPCP:** contornado no `settings.dart` com `versionLabel: (_) => AppTranslations.version(version: AppVersion.full)`. O app lê o build por conta própria, e o parâmetro do kit fica sem uso.

**Proposta:** `versionLabel(String version, int build)`, ou uma propriedade `installedVersionFull` no controlador. Mais uma opção de formato (`showBuild: true|false`) que valha **igual** para modal e rodapé.

**✅ Resolvido na 0.5.0**, sem mudar a assinatura do `versionLabel`:
- `UpdateTexts.versionFormat(version, build)` é opcional e, por padrão, devolve `versão+build`. Vale para o modal e o rodapé.
- O `versionLabel` recebe a versão já formatada. O rodapé padrão passa a mostrar `Versão 1.0.0+8`.
- `UpdateFooterView` ganha `version` e `build`. O `copyWith` aceita `versionLabel` e `versionFormat`.
- **No AmorimPCP:** o contorno `versionLabel: (_) => AppTranslations.version(version: AppVersion.full)` continua funcionando. Dá para trocar por `versionLabel: (v) => AppTranslations.version(version: v)`, sem ler o build por conta própria.

## 4. Histórico de notas quando o usuário pula versões

**Problema.** O app sempre baixa a última versão. Quem está na `1.0.0` quando sai a `1.0.3` vê só as notas da `1.0.3`, no modal e no "Novidades". As mudanças da `1.0.1` e `1.0.2` não aparecem, e a urgência considerada é só a da `1.0.3`.

**Onde está no kit:**

| Etapa | Onde | Hoje |
|---|---|---|
| Manifesto | `buildManifest` e `ship manifest` (`packages/ship/lib/src/release.dart`) | Lê só `release-notes/<versão>.json` |
| Leitura no app | `UpdateManifest.parse` (`desktop_updater`) | Ignora campos desconhecidos (bom: dá para acrescentar sem quebrar apps antigos) |
| Modal | `UpdateReleaseNotesView` | Uma lista de notas, sem versão |
| "Novidades" | `_saveWhatsNew` e `WhatsNewView` | Guarda e mostra só `{version, build, notes}` da instalada. Não sabe a versão anterior |
| Página da release no GitHub | `gh release create --notes-file` no `windows-release.yml` | Só as notas da versão |

**Proposta:**
1. O `ship manifest` inclui um campo `history` com as notas das últimas N versões (ex.: 10), lidas de `release-notes/`, dentro do manifesto **assinado**.
2. O `desktop_updater` lê `history`. O modal e o "Novidades" recebem as notas agrupadas por versão, **só das versões maiores que a instalada**.
3. O `WhatsNewView` ganha a versão anterior, para títulos como "Mudanças desde a 1.0.0".
4. A página da release no GitHub também pode listar o histórico.

**Limite:** só aparece em terminais que já tenham um app com o kit novo. Os de hoje ignoram o campo, sem erro.

**Enquanto isso, no app:** uma frase no `update_ui.dart` ("Esta versão inclui todas as mudanças desde a X"), usando `v.current` e `v.next` do modal.

**✅ Resolvido na 0.5.0** (propostas 1, 2 e 3), com as decisões:
- **Instala sempre a última versão.** O histórico é só para ler.
- **Urgência:** vale a maior entre a nova e as puladas (`UpdateCandidate.urgency`). O modal explica com `urgencyNotice` ("Inclui uma correção crítica da versão 1.1.0").
- **`check` não acumula:** só o da versão nova pede "Estou ciente". O das puladas aparece só para leitura.
- **Quais versões:** só as que têm tag `vX.Y.Z` no git (sem tags, todas as notas anteriores, com aviso). Até 10, configurável em `release.notes_history` (`0` desliga).
- **Nota antiga inválida:** fica de fora com aviso no `ship manifest` e no `ci-check`, sem recusar a release. Nota apagada não aparece. Acima de 192 KB, as mais antigas são cortadas.
- **Interface:** `UpdateReleaseNotesView` e `WhatsNewView` ganham `versions`, `previous`, `previousTitle` e `changesSince` (e o modal, `urgencyNotice`). O padrão mostra as puladas num bloco recolhido "Versões anteriores (N)". O modelo `custom` traz `_previousVersions(...)` (um `ExpansionTile`) para trocar à vontade.
- **Aberta:** a proposta 4 (listar o histórico na página da release no GitHub).
- **No AmorimPCP, depois da tag:** o `update_ui.dart` atual continua funcionando, sem histórico. Para mostrar, use `notes.previous` / `v.previous` (ver doc 13, "Notas e histórico de versões"). Só aparece em terminais que já tenham um app com o kit 0.5.0.

## 5. Pré-visualização da interface

**Problema.** No modo `custom`, o desenho fica no `update_ui.dart`, mas o modal só aparece com uma versão nova de verdade. Para ver o resultado, hoje é preciso o ensaio com servidor local e chave descartável. A doc do kit mostra como montar as visões à mão, mas só em teste de widget (`testWidgets`).

**Proposta:** uma tela de pré-visualização no kit (ex.: `UpdatePreviewPage`), só para debug. Ela chamaria os builders do projeto com visões montadas à mão, um estado por aba:
- disponível (`normal`);
- obrigatória (`critical`, com contagem);
- bloqueada (critério recusado com botão de correção, "Estou ciente");
- baixando;
- pronta;
- instalando;
- erro;
- "Novidades";
- rodapé em cada estado.

Funcionaria com hot reload e nos três modos (`default`, `components`, `custom`). O `ship add updater` poderia gerar a rota só em `kDebugMode`.

## 6. Ensaio local trabalhoso

**Problema.** O ensaio da [docs-release/02-testar-antes.md](docs-release/02-testar-antes.md#ensaio-completo-atualização-de-verdade-sem-github) tem 7 passos manuais:
- **URL só `https`:** o `ship manifest` sempre monta a URL `https://github.com/<dist>/releases/download/...` e o `buildManifest` só aceita `https`. Para o servidor local, é preciso **editar o JSON à mão** antes de assinar.
- **Chave privada à mão:** o `ship sign` só lê `UPDATE_SIGNING_KEY` da variável de ambiente. Com a chave do ensaio, é preciso copiar a privada do `.txt` para a área de transferência.
- **Versão fixa no F5:** o `flutter run` não aceita `--build-name`, então o app de debug sempre usa a versão do `pubspec`. O ensaio pelo F5 precisa de uma versão falsa maior que ela.
- **Arquivos temporários no repositório:** o ensaio precisa deles dentro do projeto (`release-notes/0.9.1.json` e a chave em `public_keys.json`) e de limpeza manual.

**Proposta:**
- **`ship manifest --base-url http://127.0.0.1:8787`,** aceito só para endereço local, como o `UPDATE_REHEARSAL_URL` do app.
- **`ship sign --key-file <arquivo>`** para chaves de ensaio.
- **Um comando `ship rehearsal`** que faça tudo fora do repositório: chave descartável, os dois builds, notas, manifesto, assinatura e servidor. No fim, devolve o `public_keys.json` e apaga tudo.
- **Um `--dart-define` só de ensaio** que finja a versão instalada (ex.: `UPDATE_REHEARSAL_VERSION=0.9.0+1`), para o ensaio pelo F5 usar as mesmas versões do ensaio completo.

**🟡 Em parte na 0.5.0:**
- ✅ `ship manifest --base-url http://127.0.0.1:<porta>`: só aceita endereço local, dispensa o `--dist-repo` e avisa que é manifesto de ensaio.
- ✅ `ship sign --key-file <arquivo>`: lê a privada do `.txt` do `keygen`, ou de um arquivo só com a chave.
- ✅ `--dart-define=UPDATE_REHEARSAL_VERSION=X.Y.Z+N`: só vale junto com um `UPDATE_REHEARSAL_URL` local.
- Aberto (0.6.0): `ship rehearsal`, que faria tudo fora do repositório (chave descartável, builds, servidor e limpeza).
- Atualizar a [docs-release/02-testar-antes.md](docs-release/02-testar-antes.md) do AmorimPCP com os comandos novos depois da tag. A doc 15 §10 do kit já está atualizada.

## 7. Modos de interface: o que falta

**Como está hoje** (`updater.ui` no `ship.yaml`):

| Modo | O projeto controla | O kit controla | Situação |
|---|---|---|---|
| `default` | Tokens (`UpdateStyle`: cores, medidas, ícones) e textos | Todo o desenho | Mais simples; visual genérico |
| `components` | Peças pontuais (`UpdateComponents`: botão, linha, moldura, rodapé...) | O resto do desenho | Meio-termo |
| `custom` | Modal, "Novidades" e rodapé inteiros (`update_ui.dart`) | O que mostrar e quando (visões), barreira, pulsar, ícones | **Usado pelo AmorimPCP**, com os componentes do app |

**Pendências:**
- ~~**Pré-visualização**~~ ✅ **Resolvido na 0.7.0** ([item 5](#5-pré-visualização-da-interface)): o `appUpdatePreview()` vale para os três modos.
- **Barreira escura fixa:** a barreira atrás do modal é sempre do kit, sem opção de desfoque no modo `custom`. Ícones, tons e pulsar: ver [item 9](#9-modo-custom-o-que-é-do-kit-e-o-que-deveria-ser-do-projeto).
- **Ícones:** vêm do `UpdateStyle.icons`. No `custom`, um ícone próprio exige trocar o `Icon(s.icons...)` no desenho. Um token de ícone por estado ajudaria.
- **Formato da versão** ([item 3](#3-versão-com-build-no-rodapé)): decidido pelo kit no modal e pelo projeto no rodapé.
- **Visões seladas:** quando o kit cria um estado novo, o `switch` do `update_ui.dart` para de compilar. É o esperado, mas o `CHANGELOG.md` precisa sempre dizer o que tratar, e o `doctor` poderia avisar antes.
- **Trocar de modo:** o `update_ui_<modo>_exemplo.dart` fica ao lado até ser apagado à mão. Um `ship add updater --ui <modo> --apply` com diff ajudaria.

**🟡 Na 0.5.0:**
- Barreira, ícones, tons e pulsar no `custom`: resolvidos pelo item 9. A barreira continua do kit, com a cor escrita no `update_ui.dart`. Desfoque da barreira: aberto.
- Formato da versão: resolvido pelo item 3.
- Exemplo renomeado para `update_ui_<mode>_example.dart`. O `doctor` reconhece os dois nomes.
- Abertos: pré-visualização (item 5), aviso antecipado do `doctor` sobre visões novas e `--apply` com diff.

## 8. Outros pontos conhecidos

| Ponto | Situação | Proposta |
|---|---|---|
| Rede limitada (4G) no Windows | Não é detectada: `metered` fica desconhecido e não bloqueia. Uma versão `normal` não espera o Wi-Fi | Detectar pela API do Windows (`NetworkCostType`) ou deixar o projeto informar pelo `UpdateDeviceInfo` |
| ~~Android: `ship build` com a chave de debug~~ | ✅ **Resolvido na 0.6.0:** com o `android/key.properties` (o `ship android-keygen` grava) e o Gradle com volta para debug, o `ship build` assina com a chave de release. O `--allow-debug-signing` fica só para quem ainda não tem chave ([18-android.md](../docs/18-android.md)) | — |
| ~~Teste instável no `desktop_updater`~~ | ✅ **Resolvido na 0.4.0** (commit `e878fb0`): era a "reavaliação lenta não desfaz o download que terminou no meio" (o download chegava antes da reavaliação sob carga); no `ship`, o `update_ui_compile_test` agora repete quando outro `flutter` segura o cache | — |
| Release pela metade no `amorimpcp-dist` | Se a publicação falha no meio, sobra uma release sem os 3 arquivos, e a limpeza é manual | O pipeline conferir antes e apagar a release incompleta, ou o `ship` ter um comando de limpeza |
| Restaurar o backup do Hive | O backup é do projeto, não do kit: o AmorimPCP o faz numa etapa `beforeInstall` (`hive_backup.dart`), e o kit só roda as etapas. Restaurar é manual | No AmorimPCP: uma tela ou instrução de restauração. No kit, só se virar uma etapa genérica de backup e restauração |
| `validateNotes` recusa campo desconhecido | Bom para pegar erro de digitação, mas exige versão nova do kit para cada campo novo das notas | Manter. Avisar no `CHANGELOG.md` quando surgir campo novo |

## 9. Modo `custom`: o que é do kit e o que deveria ser do projeto

> **Para validar.** Decisão proposta pelo dono do projeto em 2026-12-10. Antes de mudar o kit, confirme com uma revisão independente (outro agente ou pessoa), usando as perguntas do fim desta seção.

**Princípio proposto.** No modo `custom`, o kit decide **o que** mostrar e **quando**. A **aparência** é toda do projeto. Hoje parte da aparência ainda vem do kit, mesmo no `custom`. Ao atualizar o kit, ela pode mudar sem nenhuma linha alterada no projeto.

**Divisão proposta:**

| O quê | Fica com | Por quê |
|---|---|---|
| Fundo escuro atrás do modal (barreira que não fecha com clique) | **Kit** | Garante que o modal obrigatório não seja contornado. É comportamento, não só aparência. A cor pode continuar como token |
| Conteúdo das visões (formato da versão, linhas do checklist, textos de status, botões habilitados) | **Kit** | É a regra da atualização. O projeto só desenha |
| Quando cada coisa aparece (abrir, adiar, contagem, bloqueios) | **Kit** | É o motivo de existir o kit |
| **Ícones** | **Projeto** | Fazem parte da identidade visual do app |
| **Cores de tom** (sucesso, aviso, erro, neutro e as demais) | **Projeto** | Idem |
| **Animação de pulsar** do botão do rodapé | **Projeto** | Idem: duração, escala e brilho são decisão de UI/UX |

**Como está hoje no AmorimPCP (kit v0.4.0)** — o que o `update_ui.dart` (modo `custom`) ainda pega do kit:

| Onde no `update_ui.dart` | Usa do kit | Efeito se o kit mudar o padrão |
|---|---|---|
| `_Line`: `Icon(s.icons.of(line.icon), color: s.tone(line.tone))` | Ícones por tipo (`UpdateIcons`) e cor por tom | Ícone e cor de cada linha do checklist e dos avisos mudam |
| `buildWhatsNew`: `Icon(s.icons.whatsNew, ...)` | Ícone do topo do "Novidades" | Ícone muda |
| `buildUpdateFooter`: `s.icons.footerUpdate`, `s.icons.refresh`, `s.tone(tone)` | Ícones e cor do rodapé | Ícone e cor do botão e do link mudam |
| `buildUpdateFooter`: `UpdatePulse(active: pulsing, ...)` | Widget de animação do kit (`components.dart`) | Ritmo e forma do pulsar mudam |
| `appUpdateStyle`: define `accent`, `success`, `warning`, `danger`, `radius` | Os outros tokens (ex.: tom neutro, `barrier`) usam o padrão do kit | Cores não definidas mudam |

**Proposta para o kit:**
1. **Ícones e tons sem padrão no `custom`.** O `ship add updater --ui custom` gera um `appUpdateStyle` com **todos** os ícones e tons preenchidos no `update_ui.dart`, com os valores atuais e comentados. Assim o padrão do kit deixa de valer para o projeto, e mudar o padrão em versões novas não afeta quem já gerou.
2. **Ou ícones e tons no projeto:** em vez de `s.icons` e `s.tone`, o modelo `custom` gera funções do próprio projeto (ex.: `_iconOf(UpdateIconKind)` e `_colorOf(UpdateTone)`) dentro do `update_ui.dart`. O kit continua entregando só o **tipo** (`UpdateIconKind`, `UpdateTone`), que é conteúdo da visão.
3. **Pulsar no projeto:** o modelo `custom` gera a animação no `update_ui.dart` (um `AnimationController` simples), e o kit entrega só `pulsing: true/false` na visão. O `UpdatePulse` continua disponível para os modos `default` e `components`.
4. **Barreira:** continua do kit. O modelo `custom` passa a definir `barrier:` explicitamente no `appUpdateStyle`, para a cor também não mudar sozinha.
5. **`doctor`:** no modo `custom`, avisar quando o `update_ui.dart` usa `s.icons`, `s.tone` ou `UpdatePulse` ("parte da aparência ainda vem do kit").
6. **Documentar a regra** na doc de interface do kit, com a tabela "fica com o kit × fica com o projeto".

**Enquanto o kit não muda, no AmorimPCP:** para travar a aparência, defina no `appUpdateStyle` os tokens que faltam (`barrier`, os demais tons e `icons:` completo), ou troque `s.icons` e `s.tone` por ícones e cores fixos do app no `update_ui.dart`.

**Perguntas para a validação:**
1. Faz sentido a barreira continuar do kit no `custom`? O risco seria um projeto conseguir fechar um modal obrigatório (`critical`) clicando fora.
2. Tirar ícones, tons e pulsar do kit no `custom` quebra algum projeto que já usa o `custom`? A migração (gerar os valores atuais no `update_ui.dart`) basta?
3. As opções 1 e 2 se excluem? Qual é melhor: manter o `UpdateStyle` preenchido pelo gerador (1) ou funções do projeto (2)?
4. O `UpdateTone` e o `UpdateIconKind` devem continuar na visão? São "o que mostrar" (kit) e não "como mostrar" (projeto)?
5. Existe outro ponto de aparência que o `custom` ainda herda do kit e não está nesta lista? Ex.: tipografia nos `Default*` usados como `fallback`, tempos de transição, `maxWidth` e `maxHeight` do `UpdateStyle`.
6. Os modos `default` e `components` devem continuar herdando tudo do kit? É esse o propósito deles.

**Respostas da validação (revisão independente, 2026-12-10):**
1. **Sim, a barreira fica com o kit.** É ela que impede fechar o `critical` com um clique fora: é comportamento. A cor continua token, mas o modelo `custom` a escreve explicitamente (`UpdateStyle(barrier: ...)`).
2. **Não quebra ninguém.** O `update_ui.dart` é do projeto (criado uma vez), então mudar o modelo só afeta projetos novos. `UpdateStyle`, `s.icons`, `s.tone` e `UpdatePulse` continuam existindo. A migração é opcional; o `doctor` avisa.
3. **A opção 2 (funções do projeto) é a melhor.** Com a 1, o kit ainda interpreta os valores. As duas não se excluem, mas a 2 sozinha resolve: o `appUpdateStyle` do `custom` fica só com a barreira.
4. **Sim.** `UpdateTone` e `UpdateIconKind` dizem *o que* a linha é (conteúdo); o projeto decide *como* aparece.
5. **Sim, havia mais.** O modelo `custom` usava `style.resolve(context)` para **tudo**: estilos de texto, `gap`, `padding`, `radius`, `maxWidth`, `maxHeight`, `buttonHeight`, `surface`, `border` e `panel` vinham do padrão do kit. Os `Default*` não são usados no modelo `custom`. Os tempos de transição do overlay continuam do kit (comportamento de exibição).
6. **Sim.** É o propósito deles.

**✅ Resolvido na 0.5.0** (propostas 2, 3, 4, 5 e 6):
- O modelo `custom` novo lê cores e textos do `Theme` do app (classe `_Look`) e traz `_iconOf(UpdateIconKind)`, `toneColor(UpdateTone)`, as medidas como constantes e um `_Pulse` próprio.
- O `appUpdateStyle` do `custom` só define a `barrier`. Os valores reproduzem o visual padrão (`TROQUE:`).
- O `doctor`, no `custom`, avisa quando há `s.icons`, `.tone(`, `UpdatePulse` ou `.resolve(context)` fora de comentários.
- A doc 13 ganhou a seção "O que é do kit e o que é do projeto no `custom`".
- **No AmorimPCP, depois da tag:** o `doctor` vai avisar (o `update_ui.dart` atual usa `s.icons`, `s.tone` e `UpdatePulse`). Para travar a aparência, troque esses usos por ícones, cores e um pulsar do app, como no modelo novo.

## Histórico

| Data | O que mudou |
|---|---|
| 2026-12-10 | Levantamento inicial, kit v0.4.0 |
| 2026-12-10 | Item 9: divisão kit × projeto no modo `custom`, para validar |
| 2026-12-10 | Validação no código do kit e correções da 0.5.0 (não lançada): itens 1, 2, 3 e 9 resolvidos; 6, 7 e 8 em parte; respostas da validação do item 9 |
| 2026-12-10 | Item 4 resolvido na 0.5.0 (não lançada): histórico de versões no manifesto, no modal e no "Novidades" |
| 2026-12-11 | 0.5.0 lançada (tag `v0.5.0`) depois da validação no app de teste |
| 2026-12-23 | 0.6.0 lançada (tag `v0.6.0`): item 10 (Android) resolvido, validado no app de teste |
| 2026-12-24 | Status revistos depois da 0.6.0: item 5 segue aberto; no 8, o Android com a chave de debug está resolvido e o backup do Hive é do projeto |
| 2026-12-24 | Item 5 validado no app de teste (branch `release/0.7.0`), falta lançar a 0.7.0 |
| 2026-12-24 | 0.7.0 lançada (tag `v0.7.0`): item 5 resolvido |
| 2026-12-24 | Item 7: pré-visualização marcada como resolvida na 0.7.0 |
