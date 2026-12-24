# 06. Fazer uma release

## Resumo

```powershell
dart run ship:ship prepare 1.2.0          # versão no pubspec + notas
# escreva release-notes/1.2.0.json
dart run ship:ship check-notes 1.2.0
dart run ship:ship doctor
git add -A; git commit -m "release 1.2.0"; git push
git tag v1.2.0; git push origin v1.2.0    # dispara o pipeline
```

A tag é o botão de publicar. O `ship` nunca a cria por você.

## Passo a passo

### 1. Preparar

```powershell
dart run ship:ship prepare 1.2.0
```

- `pubspec.yaml`: `version: 1.2.0+N`, com `N` = build atual + 1 (ou `--build N`).
  O build precisa sempre subir: é por ele que o app compara versões iguais.
- Cria `release-notes/1.2.0.json` a partir do `_modelo.json` (se já existir,
  não mexe).
- Já preenche `platforms` com as plataformas habilitadas (`["windows"]` ou
  `["windows", "android"]`); ver [Plataformas](#plataformas-windows-e-android).
- Recusa versão menor que a atual.

### 2. Escrever as notas

```json
{
  "urgency": "normal",
  "platforms": ["windows"],
  "auto_open": false,
  "min_supported_version": null,
  "notes": [
    "Novo relatório de produção por turno",
    "Corrigido o tempo da tarefa que zerava ao pausar"
  ],
  "warnings": []
}
```

Conferir: `dart run ship:ship check-notes 1.2.0` (mostra também para onde a
versão sai: "sai para: windows").

### 3. Enviar e publicar

```powershell
git add -A
git commit -m "release 1.2.0"
git push                        # a tag precisa apontar para um commit da branch padrão
git tag v1.2.0
git push origin v1.2.0
```

### 4. Acompanhar

GitHub → **Actions** → execução "Release". Uns 15–25 minutos.

| Job | Onde | Faz |
|---|---|---|
| `build` | Windows | `ship ci-check` (tag = pubspec, commit na branch padrão, `UPDATE_DIST_REPO`, chaves, notas) → testes → build → instalador → manifesto |
| `publish` | Linux | `ship sign` (recusa chave que não é par) → `ship verify` → release no repositório de distribuição → baixa de volta e compara → Firebase (opcional) |

Se falhar: [09-problemas.md](09-problemas.md).

### 5. Conferir

- No repositório de distribuição, a release `v1.2.0` com 3 arquivos:
  `<App>-Setup-1.2.0.exe`, `version.json`, `version.json.sig`.
- Num computador com a versão anterior: abra o app (ou "Verificar
  atualização") → atualiza → reabre com "Novidades da versão 1.2.0".

## Urgência

| | `normal` | `urgent` | `critical` |
|---|---|---|---|
| Download | ao clicar; espera Wi-Fi se a rede for limitada | sozinho, em segundo plano | sozinho, em segundo plano |
| Modal | só o botão pulsando no rodapé; com `auto_open: true`, abre sozinho (fora de trabalho registrado) | abre quando terminar de baixar | abre quando terminar de baixar |
| "Lembrar mais tarde" | livre (volta em 4 h) | até 2 vezes em 30 min (volta em 10 min) | não existe |
| Instala sozinho | não | não | sim, contagem de 60 s quando nada bloqueia |
| Trabalho novo | liberado | liberado | `blocksNewWork = true` |
| Bateria mínima (se o app informar) | 30% ou carregando | 30% ou carregando | 15% ou carregando |

**Sempre**, em qualquer urgência: nada instala com bloqueio registrado
(sincronização pendente, trabalho rodando). O app espera e mostra o motivo.

Quem pulou versões recebe a maior urgência entre a nova e as puladas (ver
[Histórico de versões](#histórico-de-versões)).

`min_supported_version: "1.1.0"`: quem estiver abaixo de 1.1.0 trata esta
versão como `critical`. Use só quando versões antigas **não podem** continuar
funcionando (ex.: o servidor mudou).

| Situação | Sugestão |
|---|---|
| Correção ou melhoria pequena | `normal`, `auto_open: false` |
| Novidade que vale divulgar | `normal`, `auto_open: true` |
| Erro frequente, dado errado | `urgent` |
| Perda de dados, segurança, app parando o trabalho | `critical` |

## Plataformas (Windows e Android)

O `prepare` sempre cria as notas com `platforms` preenchido com as
plataformas habilitadas no projeto: `["windows"]` ou, com o Android ligado
([18](18-android.md)), `["windows", "android"]`. Assim você vê para onde a
versão sai; o `check-notes` também mostra ("sai para: …").

Com as duas, cada tag sai para as duas, com a mesma versão e as mesmas
notas. Para uma versão só de uma delas (raro), apague a outra da lista: ela
não recebe esta versão e continua com a anterior. Sem o campo (notas
antigas ou feitas à mão), a versão sai para todas.

Se a lista deixa de fora uma plataforma habilitada, o `check-notes` e o
`ci-check` avisam (sem recusar): "esta versão não sai para android". O caso
comum é preparar a versão antes de ligar o Android: as notas ficaram com
`["windows"]`; acrescente `"android"` antes da tag.
Detalhes: [18 §4.1](18-android.md#41-versão-só-para-uma-plataforma).

## Avisos (`warnings`)

```json
"warnings": [
  { "level": "info", "text": "O relatório antigo continua disponível até março" },
  { "level": "action_required", "text": "Depois de atualizar, refaça o login" },
  { "level": "check", "text": "Confirme que não há pedido sendo impresso" }
]
```

`check` exige marcar "Estou ciente" antes de instalar. Vale só para a
versão nova: o `check` de uma versão pulada aparece no histórico, só para
leitura (ver abaixo).

## Histórico de versões

Quem pula versões (ficou de férias, não abriu o app) vê no modal as notas
das versões que perdeu, além das da nova. O que se baixa e instala é
**sempre a última versão**: o histórico é só para ler.

Exemplo: o usuário está na 1.0.0 e a release é a 1.2.0. O modal mostra as
notas da 1.2.0 e, num bloco "Versões anteriores (1)" que abre ao clicar, as
da 1.1.0. Depois de instalar, o "Novidades" mostra o mesmo.

| Regra | Como funciona |
|---|---|
| De onde vem | `ship manifest` lê os `release-notes/X.Y.Z.json` anteriores à versão nova e põe no campo `history` do `version.json` |
| Quais versões | só as da plataforma do manifesto (`platforms` das notas; sem o campo, todas) e que têm tag `vX.Y.Z` no git (as lançadas); uma nota preparada e nunca lançada fica de fora. Sem nenhuma tag (ex.: rodando local num clone raso), usa todas as notas anteriores e avisa |
| Quantas | as 10 mais novas; troque em `release.notes_history` no [ship.yaml](03-ship-yaml.md) (`0` desliga) |
| Urgência | vale a **maior** entre a nova e as puladas. Na 1.0.0, com uma 1.1.0 `critical` pulada, a 1.2.0 `normal` chega como `critical`, e o modal explica: "Inclui uma correção crítica da versão 1.1.0". Quem já está na 1.1.0 recebe a 1.2.0 como `normal` |
| Avisos | os das versões puladas aparecem só para ler; "Estou ciente" é só para o `check` da versão nova |
| Nota antiga inválida | fica fora do histórico com um AVISO no `ship manifest` e no `ci-check`; nunca recusa a release (só a nota da versão nova é obrigatória e validada) |
| Nota apagada | simplesmente não aparece |
| Tamanho | se o `version.json` passar de 192 KB, as versões mais antigas são cortadas (com aviso) |

No modo `custom` a interface recebe tudo pronto em `releaseNotes.versions` e
`WhatsNewView.versions` para mostrar como quiser (lista, card expansível,
outro modal). Ver
[13](13-interface-personalizada.md#notas-e-histórico-de-versões).

## Boas notas

Aparecem duas vezes: no modal antes e em "Novidades" depois.

- Uma linha por mudança, do ponto de vista de quem usa ("Corrigido o total
  que dobrava ao reabrir", não "fix TotalStore").
- Até 5 itens; agrupe o resto em "Correções e melhorias de estabilidade".
- Comece pelo que muda na rotina.
- Não são traduzidas: escreva no idioma dos usuários.
- O `release-notes/` é o seu changelog: mantenha todos no git. As notas
  antigas também alimentam o [histórico](#histórico-de-versões).

## Checklist antes da tag

- [ ] `flutter test` passa localmente
- [ ] `dart run ship:ship doctor` sem erro
- [ ] `check-notes` OK; urgência certa; notas para o usuário final
- [ ] commit na branch padrão e push feito **antes** da tag
- [ ] para mudança grande: instalador testado localmente (abaixo)

## Testar o instalador antes (opcional)

```powershell
powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1
```

Sai em `dist\<App>-Setup-<versão>.exe`. **Não se atualiza** (sem `-DistRepo`)
e **não deve ser distribuído**: serve para testar telas e o próprio
instalador. Requer Inno Setup 6.

## Refazer uma tag (build falhou antes do publish)

Nada foi publicado. Corrija, e refaça a tag no commit novo:

```powershell
git tag -d v1.2.0
git push origin :refs/tags/v1.2.0
# corrija, commit, push
git tag v1.2.0
git push origin v1.2.0
```

"Re-run jobs" no GitHub roda o **mesmo commit**: só serve para falhas
passageiras (rede, antivírus), não quando a correção é no código.

Se o `publish` falhou **depois** de criar a release: apague a release e a tag
`v1.2.0` **no repositório de distribuição** antes de refazer.

## Saiu uma versão com problema

- **Não existe voltar versão:** o app recusa versão menor (segurança).
- **Corrija para frente:** publique `1.2.1` (com `urgent`/`critical` se for
  grave).
- **Para segurar quem ainda não atualizou:** apague a release ruim no
  repositório de distribuição; o "latest" volta a ser a anterior.

## Outras plataformas

O pipeline do kit é só Windows. Para as demais, gere a build e distribua pelo
canal da plataforma:

| Plataforma | Comando | Observação |
|---|---|---|
| Android, iOS | `ship build` ([17](17-build-mobile.md)) | sobe a versão, registra no histórico e guarda o arquivo em `release-project/`; recusa a chave de debug numa entrega |
| macOS | `flutter build macos --release` | precisa assinar e notarizar para abrir sem aviso |
| Linux | `flutter build linux --release` | empacote (AppImage, deb, snap) |
