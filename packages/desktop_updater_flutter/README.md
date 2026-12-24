# desktop_updater_flutter

Interface e controlador Flutter da atualização interna do
[flutter-ship-kit](../../README.md): modal, botão "Atualização disponível"
pulsando, "Verificar atualização" e a tela "Novidades" depois de atualizar.

Windows e Android. No Windows não há código nativo: o instalador roda e o
app fecha. No Android o pacote é um plugin (Kotlin, sem dependências) que
instala o `.apk` pela sessão do `PackageInstaller`, com a confirmação do
usuário, e declara `INTERNET` e `REQUEST_INSTALL_PACKAGES`. Guia:
[docs/18-android.md](../../docs/18-android.md).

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
  home: const Scaffold(bottomNavigationBar: UpdateAccess()),
);
```

| Peça | Faz |
|---|---|
| `UpdateSettings.load` | lê `--dart-define` (`UPDATE_DIST_REPO`, `UPDATE_CHANNEL`, `UPDATE_RTDB_URL`, `UPDATE_RTDB_PATH`; no ensaio local, `UPDATE_REHEARSAL_URL` e `UPDATE_REHEARSAL_VERSION`), as chaves do asset e a versão instalada; diz por que está desligado |
| `UpdateController` | estado do modal, rodapé, "Novidades", adiamentos, contagem regressiva, bloqueios e ganchos |
| `UpdateOverlay` / `UpdateModal` / `WhatsNewModal` | interface Material; sem configurar, segue o `Theme` do app |
| `UpdateAccess` | o ponto de acesso (versão, "Verificar atualização", "Atualização disponível"), em qualquer lugar: presets `UpdateAccess()` (rodapé), `.icon()` (AppBar), `.tile()` (menu) e `.banner()` (faixa). Até a 0.5.x, `UpdateFooter` (continua funcionando) |
| `UpdateModalView` / `UpdateAccessView` / `WhatsNewView` | o que mostrar, já decidido (botões, status, checklist, notas com o histórico das versões puladas): a base dos três níveis de personalização |
| `UpdateStyle` / `UpdateIcons` | tokens: textos, cores, medidas, ícones, pulso |
| `UpdateComponents` / `UpdatePulse` | peças trocáveis (botão, linha, moldura, rodapé...) e o pulso do botão |
| `modalBuilder` / `whatsNewBuilder` / `accessBuilder`, `UpdateAccess(builder:)`, `Default*` | desenho do zero, podendo reaproveitar o padrão |
| `UpdatePreviewPage` / `UpdatePreviewController` | pré-visualização, só para debug: o modal, o "Novidades" e o ponto de acesso em cada estado, com dados de exemplo e hot reload (o `appUpdatePreview()` gerado abre) |
| `UpdateTexts` | todos os textos (`.pt`, `.en`, `copyWith`) e o formato da versão, igual no modal e no rodapé (`versionFormat`; padrão `1.0.0+8`) |
| `UpdateStorage` | onde guardar o estado (`FileUpdateStorage` padrão, `MemoryUpdateStorage` para testes) |
| `AndroidInstaller` / `AndroidInstallerLauncher` | o canal com o plugin Android e o launcher que o controlador usa no Android (escolhido sozinho) |

## Personalizar a interface

Três níveis, combináveis (do mais simples ao mais livre):

```dart
UpdateOverlay(
  controller: appUpdate,
  texts: appUpdateTexts(context),
  // 1. tokens: o visual do kit com os seus textos, cores e ícones
  style: UpdateStyle(accent: minhaCor, titleStyle: meuTitulo),
  // 2. peças: os seus widgets em pontos pontuais
  components: UpdateComponents(
    button: (context, action, _) =>
        MeuBotao(texto: action.label, aoTocar: action.onTap),
  ),
  // 3. do zero: o modal inteiro (a barreira e as regras continuam no kit)
  modalBuilder: (context, view) => MeuModal(view),
  child: child!,
)
```

Com o `ship`, escolha o nível em `updater.ui` e ele gera um
`update_ui.dart` pronto para editar. Guia completo:
[docs/13-interface-personalizada.md](../../docs/13-interface-personalizada.md).

Testes: `flutter test`. Veja `test/update_ui_test.dart` para usar
`UpdateController.test` com fakes e `test/support/fake_controller.dart` para
testar as visões e os níveis sem o motor.

Por dentro (quando checa, bloqueios, instalação, arquivos na máquina):
[docs/15-como-funciona.md](../../docs/15-como-funciona.md). Riscos:
[docs/16-riscos.md](../../docs/16-riscos.md).
