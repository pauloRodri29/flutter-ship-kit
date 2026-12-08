# desktop_updater_flutter

Interface e controlador Flutter da atualização interna do
[flutter-ship-kit](../../README.md): modal, botão "Atualização disponível"
pulsando, "Verificar atualização" e a tela "Novidades" depois de atualizar.

Sem gerência de estado imposta: o `UpdateController` é um `ChangeNotifier`.
Normalmente você não adiciona este pacote à mão: `ship add updater` faz isso
e gera a integração. Guia completo: [docs/05-integrar-no-app.md](../../docs/05-integrar-no-app.md);
critérios de aceite: [docs/12-criterios-de-aceite.md](../../docs/12-criterios-de-aceite.md).

```dart
final appUpdate = UpdateController(
  criteria: [
    UpdateCriterion(
      id: 'nada_rodando',
      label: 'Nenhuma tarefa em andamento',
      check: () async =>
          tarefaRodando ? Criterion.fail('pause a tarefa') : Criterion.pass(),
    ),
  ],
  steps: UpdateSteps(
    beforeInstall: [UpdateStep('Backup', () => db.backup())],
    beforeExit: [UpdateStep('Fechar banco', () => db.close())],
  ),
);

Future<void> startAppUpdate() async {
  await appUpdate.start(await UpdateSettings.load(
    appId: 'com.empresa.app',
    dataFolder: 'com.empresa.app',
    keysAsset: 'assets/update/public_keys.json',
  ));
}

MaterialApp(
  builder: (context, child) => UpdateOverlay(
    controller: appUpdate,
    texts: UpdateTexts.pt(appName: 'Meu App'),
    child: child!,
  ),
  home: const Scaffold(bottomNavigationBar: UpdateFooter()),
);
```

| Peça | Faz |
|---|---|
| `UpdateSettings.load` | lê `--dart-define` (`UPDATE_DIST_REPO`, `UPDATE_CHANNEL`, `UPDATE_RTDB_URL`, `UPDATE_RTDB_PATH`), as chaves do asset e a versão instalada; diz por que está desligado |
| `UpdateController` | estado do modal, rodapé, "Novidades", adiamentos, contagem regressiva, bloqueios e ganchos |
| `UpdateOverlay` / `UpdateModal` / `WhatsNewModal` / `UpdateFooter` | interface Material, segue o `Theme` do app; `UpdateStyle` ajusta cores |
| `UpdateTexts` | todos os textos (`.pt`, `.en`, `copyWith`) |
| `UpdateStorage` | onde guardar o estado (`FileUpdateStorage` padrão, `MemoryUpdateStorage` para testes) |

Testes: `flutter test` (veja `test/update_ui_test.dart` para usar
`UpdateController.test` com fakes).
