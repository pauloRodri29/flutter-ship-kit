# Changelog

Formato: versão, data, o que mudou e **se exige ação nos projetos**.

## 0.1.0 — 2026-12-08

Primeira versão, extraída do sistema de atualização interna do app de origem.

- `desktop_updater`: manifesto assinado (Ed25519), download retomável,
  urgência (`normal`/`urgent`/`critical`), `auto_open`, agendador de
  checagens, aviso pelo Firebase RTDB.
- `desktop_updater_flutter`: `UpdateController` (`ChangeNotifier`) com
  critérios de aceite por projeto (`UpdateCriterion`: pass / fail /
  acknowledge, ação de correção opcional e automática, timeout), etapas
  (`UpdateSteps.beforeInstall` / `beforeExit`) e dados do aparelho
  (`UpdateDeviceInfo`: bateria, rede limitada, disco); modal com checklist;
  `UpdateOverlay`, `UpdateModal`, `UpdateFooter` (botão pulsando e "Verificar
  atualização"), `WhatsNewModal`; textos pt/en.
- `ship`: `init`, `add release`, `add updater` (MobX, GetX, Bloc, Provider;
  gera `criterios.dart`), `add criterion`,
  `keygen`, `doctor`, `prepare`, `check-notes`, `manifest`, `sign` (recusa
  chave que não é par), `verify`, `public-key`, `ci-check`.
- Workflow reutilizável `windows-release.yml`.
