# ship

CLI do [flutter-ship-kit](../../README.md): configura um projeto Flutter para
release Windows com atualização interna e roda os passos da release.

```powershell
dart pub global activate --source git <url-do-kit> --git-path packages/ship
ship --help
```

| Configurar (uma vez) | Cada release | Usado pelo pipeline |
|---|---|---|
| `init`, `add release`, `add updater`, `keygen`, `doctor` | `prepare`, `check-notes` | `ci-check`, `manifest`, `sign`, `verify`, `public-key` |

Referência completa (entradas, saídas, arquivos, códigos de saída):
[docs/11-referencia-cli.md](../../docs/11-referencia-cli.md).

Testes: `dart test` (unitários, fluxo completo como processo e regras de
segurança do workflow).
