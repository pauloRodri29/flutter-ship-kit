# Changelog

Formato: versão, data, o que mudou e **se exige ação nos projetos**.

## 0.2.0 — a publicar

Interface personalizável: o visual do kit ou o do sistema de design do
projeto, com as regras sempre no kit. Guia:
[docs/13-interface-personalizada.md](docs/13-interface-personalizada.md).

**Ação nos projetos:** quem tem `kit.ref: v0.1.0` precisa trocar para
`v0.2.0` (a tag `v0.1.0` nunca existiu, e o `pub get` falha com ela).
Fora isso, nenhuma. Opcional:
`dart run ship:ship add updater` para ganhar o `update_ui.dart`. Um
`app_update.dart` que você editou é mantido e continua compilando.

- `desktop_updater_flutter`:
  - **Visões** (`UpdateModalView`, `UpdateFooterView`, `WhatsNewView` e as
    peças `UpdateAction`, `UpdateLineView`, `UpdateStatusView` selada...):
    toda regra da interface (qual botão, habilitado ou não, status, texto)
    saiu dos widgets para construtores `from(...)` puros e testados.
  - **Tokens:** `UpdateStyle` ganha textos, cores de superfície, medidas,
    `UpdateIcons` e o pulso, todos opcionais (sem eles, o visual de antes),
    mais `copyWith`, `==` e `resolve(context)` → `ResolvedUpdateStyle`.
  - **Peças:** `UpdateComponents` (17 peças: botão, linha, moldura,
    cabeçalho, status, checklist, rodapé...) e `UpdatePulse` público.
  - **Do zero:** `modalBuilder`, `whatsNewBuilder` e `footerBuilder` no
    `UpdateOverlay`; `UpdateFooter(builder:)`; `DefaultUpdateModal`,
    `DefaultWhatsNew` e `DefaultUpdateFooter` públicos.
  - Botões, spinners e a caixa "Estou ciente" recebem as cores do estilo
    explicitamente. Quem define `accent` diferente do `colorScheme.primary`
    vê o spinner, o texto do botão secundário e a caixa de marcar seguirem o
    `accent` (antes, o `primary`). Sem `accent`, nada muda.
  - Correção: a barreira atrás do modal não reage mais a clique (antes,
    `dismissible` padrão chamava `Navigator.maybePop` e podia fechar a tela
    de baixo).
- `ship`:
  - `updater.ui` no `ship.yaml`: `default` (padrão), `components` ou
    `custom`.
  - `add updater` cria `<updater.dir>/update_ui.dart` uma vez (do projeto,
    nunca sobrescrito), com o modelo do modo, e liga `style:` e os
    argumentos do modo no `app_update.dart`. Ao trocar de modo, grava
    `update_ui_<modo>_exemplo.dart` ao lado e avisa.
  - `doctor`: avisa `update_ui.dart` ausente, modo diferente do `ship.yaml`
    e exemplo esquecido.
- Documentação:
  - [15. Como funciona por dentro](docs/15-como-funciona.md): pipeline passo a
    passo, formato do manifesto e das chaves, ordem da validação, estados,
    bloqueios, download, instalação, instalador, arquivos na máquina, rede,
    logs, ensaio local e a tabela de tempos e limites.
  - [16. Riscos e modelo de ameaças](docs/16-riscos.md): raízes de
    confiança, cenários de ataque, riscos residuais, riscos de operação e
    checklist antes de produção.
  - Visão geral com "por onde começar" e glossário; avisos novos no doc 02
    (histórico da área de transferência, dependências e kit como raízes de
    confiança, rotação com máquinas desligadas); `kit.ref` explicado no doc
    03; correções no doc 09 (o instalador segue depois de 30 s; proxy;
    SmartScreen; tag inexistente).
  - [14. Biblioteca e geração](docs/14-biblioteca-e-geracao.md): plano da
    0.3.0 (ainda não implementado).

## 0.1.0 — 2026-12-08 (sem tag)

Primeira versão, extraída do sistema de atualização interna do app de origem.
Existiu só no código: a tag `v0.1.0` nunca foi criada. A primeira versão
publicada é a `0.2.0`.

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
