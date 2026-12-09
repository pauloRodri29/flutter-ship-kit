# desktop_updater

Atualização interna para apps desktop Windows. Dart puro, sem interface e sem
dependência de Flutter: cada app monta o próprio modal a partir dos estados.
Parte do flutter-ship-kit: a interface pronta está em
[desktop_updater_flutter](../desktop_updater_flutter) e a visão geral em
[docs/00-visao-geral.md](../../docs/00-visao-geral.md).

Funciona com o que o pipeline do kit publica ([ship](../ship)):
`version.json`, `version.json.sig` e o instalador Inno Setup no GitHub Releases.

## Peças

| Peça | Faz |
|---|---|
| `UpdaterConfig` | O que muda por app: `appId`, canal, URL do manifesto, chaves públicas, prefixos permitidos, versão instalada, pasta de download |
| `DesktopUpdater` | Checar → validar → bloqueios → baixar → instalar. Expõe `states` |
| `validateManifest` | Assinatura Ed25519 sobre os bytes exatos → app e canal → só versão mais nova → instalador da arquitetura → URL HTTPS dentro do prefixo |
| `InstallerDownloader` | Download retomável (HTTP Range), retentativas com espera crescente, tamanho e SHA-256 no final |
| `UpdateCheckScheduler` | Quando checar: eventos, aviso em tempo real e reserva a cada 2–4 h com atraso aleatório |
| `ReleaseHintListener` | Firebase RTDB por streaming REST (sem SDK). Só um aviso para checar |
| `UrgencyPolicies` / `PostponeTracker` | Comportamento por urgência (`normal`, `urgent`, `critical`) e limite do "Adiar" |
| `DeviceProbe` | Bateria e rede limitada (vêm do app, via plugin) e espaço em disco (Windows, FFI) |

## Uso

```dart
final updater = DesktopUpdater(
  config: UpdaterConfig(
    appId: 'com.empresa.app',
    channel: 'stable',
    manifestUrl: Uri.parse(
        'https://github.com/<dono>/<dist>/releases/latest/download/version.json'),
    publicKeys: ['<chave pública base64>'],
    allowedInstallerPrefixes: ['https://github.com/<dono>/<dist>/releases/download/'],
    currentVersion: '1.0.0',
    currentBuild: 8,
    downloadDir: Directory('<%LOCALAPPDATA%>\\<app>\\updates'),
  ),
  device: DeviceProbe(
    batteryPercent: () async => (await Battery().batteryLevel),
    charging: () async => ...,
  ),
  // Motivos do app. blocking: false = só pede "Estou ciente".
  appBlockers: (candidate) async => [
    if (await temPendencias()) const UpdateBlocker('pending_sync'),
  ],
);

final scheduler = UpdateCheckScheduler(onCheck: (_) => updater.check())..start();
scheduler.trigger(CheckTrigger.startup);

updater.states.listen((state) {
  switch (state) {
    case UpdateAvailable(:final candidate, :final blockers): ...
    case UpdateDownloading(:final progress): ...
    case UpdateReady(:final isBlocked, :final needsAcknowledgement): ...
    case UpdateFailed(:final kind): ...
    default: ...
  }
});

// No botão "Atualizar" (lança UpdateBlockedException se algo impede):
await updater.install(
  acknowledged: operadorConfirmou,
  beforeLaunch: () async { /* backup e Hive.close() */ },
);
```

Os códigos dos motivos (`low_battery`, `metered_connection`, `low_disk_space`,
`release_warning_check` e os do app) não têm texto: o app traduz.

## Testes

```powershell
dart test                              # unitários e com servidor HTTP local
dart run tool/github_cdn_check.dart    # retomada contra o CDN real do GitHub
```

## Mais

- Cada etapa, a ordem da validação, os estados, os tempos e os limites:
  [docs/15-como-funciona.md](../../docs/15-como-funciona.md).
- O que o pacote protege e o que não protege:
  [docs/16-riscos.md](../../docs/16-riscos.md).
