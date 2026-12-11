# 12. Critérios de aceite

O kit cuida do que é igual em todo app: checar a versão, baixar, conferir a
assinatura, mostrar o modal e o rodapé, forçar a atualização crítica, mostrar
as "Novidades". **O que precisa estar certo para instalar é de cada projeto.**
Um app precisa da fila do Hive vazia, outro precisa que nada esteja
imprimindo, outro não precisa de nada. Isso entra como **critérios de aceite**.

| Peça | Pergunta que responde | Exemplo |
|---|---|---|
| Critério (`UpdateCriterion`) | "Pode instalar agora?" | box `fila` vazia, nenhuma tarefa rodando |
| Etapa (`UpdateStep`) | "O que fazer antes de instalar / de fechar?" | backup do banco, `Hive.close()` |
| Dados do aparelho (`UpdateDeviceInfo`) | "Bateria, rede, disco?" | notebook na bateria, 4G |

## 1. Onde fica

`lib/app_update/criteria.dart` (pasta de `updater.dir` no `ship.yaml`):

- o `ship add updater` cria uma vez, com exemplos comentados;
- **é seu**: o ship nunca sobrescreve;
- o `ship add criterion <id>` só acrescenta um esqueleto acima da linha
  `// ship:new-criteria`; sem a linha, antes do `];` que fecha a lista.

Projetos criados até a 0.4.0 têm `criterios.dart`, `criteriosDeAceite`,
`etapas` e a marca `// ship:novos-criterios`: continuam funcionando (o
`app_update.dart` é gerado com os nomes que o projeto tem; ver
[05](05-integrar-no-app.md)).

O `app_update.dart` gerado já liga tudo:

```dart
final appUpdate = UpdateController(
  criteria: acceptanceCriteria,
  steps: stages,
  device: appUpdateDevice,         // settings.dart (seção 5)
  storage: appUpdateStorage(),     // settings.dart
);
```

Projeto sem critérios: deixe a lista vazia. Tudo funciona igual, só não há
nada a conferir.

## 2. Um critério

```dart
UpdateCriterion(
  id: 'fila_vazia',                         // único; minúsculas, números e _
  label: 'Dados enviados ao servidor',      // aparece no modal
  check: () async {                         // devolve o resultado
    final n = Hive.box('fila').length;
    return n == 0 ? Criterion.pass() : Criterion.fail('$n aguardando envio');
  },
  fix: CriterionAction('Sincronizar agora', fila.enviar, auto: true),  // opcional
  timeout: const Duration(seconds: 5),      // opcional (padrão 5 s)
),
```

### Os três resultados

| Resultado | No modal | Instala? |
|---|---|---|
| `Criterion.pass()` | ✓ verde, só o `label` | sim |
| `Criterion.fail('motivo')` | ✗ vermelho, "label: motivo" e o botão do `fix` | **não**, enquanto não passar |
| `Criterion.acknowledge('aviso')` | ! amarelo, "label: aviso" e a caixa "Estou ciente" | sim, depois do "Estou ciente" |

Use `acknowledge` para o que **sobrevive** à atualização mas o usuário deve
saber (ex.: "3 rascunhos continuam guardados").

### Seguro por padrão

| Aconteceu no `check` | Vira |
|---|---|
| lançou exceção | `fail('não foi possível verificar')` (e vai para o log) |
| passou do `timeout` | `fail('não respondeu a tempo')` |
| dois critérios com o mesmo `id` | `ArgumentError` ao criar o controlador |

Ou seja: na dúvida, **não instala**. Trate no `check` o que não deve travar.

### Ação de correção (`fix`)

- Aparece como botão no item recusado; enquanto roda, mostra "Executando..."
  e o critério é reavaliado no fim.
- `auto: true`: o kit também tenta sozinho, no máximo a cada 2 minutos,
  enquanto o critério estiver recusado (bom para "sincronizar").
- Erro na ação vai para o log; o critério continua recusado.
- Pelo código: `appUpdate.runFix('fila_vazia')`.

## 3. Quando os critérios são avaliados

Todos juntos (em paralelo), só quando **há versão nova**:

1. ao achar a versão nova e ao terminar o download;
2. ao abrir o modal e a cada 10 s com ele aberto;
3. depois de uma ação de correção;
4. ao chamar `appUpdate.refreshBlockers()` ou `appUpdate.notify(...)`;
5. **imediatamente antes de instalar** (checagem final: se algo mudou, não
   instala).

O download não espera os critérios (só bateria, rede limitada e disco).
`check` deve ser rápido e sem efeito colateral: ele roda várias vezes.

Avise o kit quando o estado mudar, para o modal reagir na hora:

```dart
appUpdate.notify(CheckTrigger.taskFinished);  // ou taskPaused, login
```

### Abrir sozinho

Com `auto_open: true` numa versão `normal`, o modal **só abre sozinho se
nenhum critério estiver recusado** (`fail`): não interrompe quem está no meio
de um trabalho. `urgent` abre quando termina o download em segundo plano e
`critical` abre sempre, nos dois casos com a lista do que falta.

## 4. Etapas antes de instalar e de fechar

```dart
final stages = UpdateSteps(
  beforeInstall: [
    UpdateStep('Backup dos dados', () => backup.copiar()),
  ],
  beforeExit: [
    UpdateStep('Fechar banco local', () => Hive.close()),
  ],
);
```

| Lista | Quando | Se falhar |
|---|---|---|
| `beforeInstall` | depois da checagem final, antes de abrir o instalador; em ordem | **não instala**; o modal mostra "Não foi possível concluir “Backup dos dados”..." e "Tentar novamente" (`appUpdate.failedStep` = `'Backup dos dados'`) |
| `beforeExit` | com o instalador já aberto, antes de fechar o app; em ordem; **10 s no total** | vai para o log e segue para a próxima; o app fecha mesmo assim |

Critério x etapa: critério **confere** (sem mudar nada); etapa **faz**. "A fila
precisa estar vazia" é critério; "fechar o Hive" é etapa.

## 5. Dados do aparelho

Bateria e rede limitada não são critérios: o kit já sabe o limite certo para
cada urgência (ex.: `normal` pede 30% de bateria e espera Wi-Fi; `critical`
aceita 15%). Você só diz como ler, no `appUpdateDevice` do
`lib/app_update/settings.dart` (arquivo seu; o `app_update.dart` gerado o
passa ao controlador):

```dart
// settings.dart
final UpdateDeviceInfo appUpdateDevice = UpdateDeviceInfo(
  batteryPercent: () async => Battery().batteryLevel,         // battery_plus
  charging: () async =>
      await Battery().batteryState == BatteryState.charging,
  metered: () async => null,          // null = desconhecido, não bloqueia
  checkDiskSpace: true,               // padrão: confere o disco livre
);
```

Com o modelo do ship (`UpdateDeviceInfo()`), bateria e rede não bloqueiam
(bom para desktop de mesa). O espaço em disco é sempre conferido, a menos
que `checkDiskSpace: false`.

## 6. Exemplos comuns

### Box do Hive precisa estar vazia (com sincronização)

```dart
UpdateCriterion(
  id: 'fila_vazia',
  label: 'Operações enviadas ao servidor',
  check: () async {
    final n = Hive.box('fila_sync').length;
    return n == 0 ? Criterion.pass() : Criterion.fail('$n aguardando envio');
  },
  fix: CriterionAction('Sincronizar agora', () => sync.enviarTudo(), auto: true),
),
```

### Nenhum trabalho em andamento

```dart
UpdateCriterion(
  id: 'nada_rodando',
  label: 'Nenhuma tarefa em andamento',
  check: () async => tarefasStore.temTarefaRodando
      ? Criterion.fail('pause ou conclua a tarefa para atualizar')
      : Criterion.pass(),
),
```

E, ao pausar/concluir: `appUpdate.notify(CheckTrigger.taskFinished)`.

### Itens que continuam guardados (só avisa)

```dart
UpdateCriterion(
  id: 'rascunhos',
  label: 'Rascunhos',
  check: () async {
    final n = Hive.box('rascunhos').length;
    return n == 0
        ? Criterion.pass()
        : Criterion.acknowledge('$n continuam guardados após atualizar');
  },
),
```

### Servidor compatível com a versão nova

```dart
UpdateCriterion(
  id: 'servidor',
  label: 'Servidor pronto para a nova versão',
  timeout: const Duration(seconds: 10),
  check: () async => await api.suportaVersao('${appUpdate.candidate?.version}')
      ? Criterion.pass()
      : Criterion.fail('aguarde a atualização do servidor'),
),
```

### Critério que só existe depois do login

```dart
// ao logar
appUpdate.addCriterion(UpdateCriterion(
  id: 'caixa_fechado',
  label: 'Caixa fechado',
  check: () async => caixa.aberto
      ? Criterion.fail('feche o caixa antes de atualizar')
      : Criterion.pass(),
));

// ao sair
appUpdate.removeCriterion('caixa_fechado');
```

Mesmo `id` em `addCriterion` substitui o anterior.

### Backup e fechar o banco

```dart
final stages = UpdateSteps(
  beforeInstall: [UpdateStep('Backup dos dados', () => backupHive())],
  beforeExit: [UpdateStep('Fechar banco local', () => Hive.close())],
);
```

## 7. Textos e tradução

O texto de um critério é o seu: `label` e a mensagem do `fail`/`acknowledge`.
`label` é fixo. Se o app troca de idioma com ele aberto, use as versões que
leem o texto na hora de mostrar:

```dart
UpdateCriterion(
  id: 'fila_vazia',
  labelOf: () => 'fila_vazia'.tr(),                  // easy_localization, por exemplo
  check: () async => n == 0
      ? Criterion.pass()
      : Criterion.fail('fila_pendente'.tr(args: ['$n'])),  // lido a cada avaliação
  fix: CriterionAction.of(() => 'sincronizar'.tr(), fila.enviar),
),

UpdateStep.of(() => 'backup'.tr(), () => banco.backup()),
```

| Fixo | Lido na hora |
|---|---|
| `label: '...'` | `labelOf: () => ...` |
| `CriterionAction('...', run)` | `CriterionAction.of(() => ..., run)` |
| `UpdateStep('...', run)` | `UpdateStep.of(() => ..., run)` |

Os textos fixos do kit (`Executando...`, "Não foi possível concluir...",
"Estou ciente") ficam em `UpdateTexts` ([05](05-integrar-no-app.md#textos-e-tradução)).

## 8. Testar os critérios

- **Unidade**: o `check` é uma função; chame e confira o resultado.
- **Tela**: `appUpdate.criteriaStates` traz o último resultado de cada um
  (é o que o modal mostra).
- **De ponta a ponta**: os testes do kit montam o controlador com
  `UpdateController.test(...)` e fakes do download/instalador; veja
  `packages/desktop_updater_flutter/test/update_ui_test.dart`.

## 9. Checklist ao criar um critério

- [ ] `check` só confere, é rápido e não muda nada.
- [ ] Erro esperado (sem rede, banco fechado) é tratado dentro do `check`
      (ou aceito como "não instala").
- [ ] Mensagem diz **o que o usuário faz** ("pause a tarefa"), não o que
      está errado por dentro.
- [ ] Se o usuário resolve com um clique, tem `fix` (e `auto: true` se for
      seguro tentar sozinho).
- [ ] Algo que sobrevive à atualização é `acknowledge`, não `fail`.
- [ ] Quando o estado muda, o app chama `appUpdate.notify(...)`.
- [ ] Fazer algo (backup, fechar banco) é **etapa**, não critério.
