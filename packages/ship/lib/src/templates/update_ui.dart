/// `update_ui.dart`: a aparência da atualização no projeto
/// (docs/13-interface-personalizada.md). Um modelo por `updater.ui`.
///
/// Os modelos têm o marcador `@@kit_docs@@` (pasta `docs` do kit no GitHub,
/// na tag do `kit.ref`): grave com `render(..., {'kit_docs': ...})`.
library;

/// Nome do arquivo do projeto, dentro de `updater.dir`.
const updateUiFile = 'update_ui.dart';

/// Exemplo gravado ao lado quando o modo muda e o arquivo do projeto já
/// existe. Com `_` e não `.` no nome: o lint `file_names` (padrão nos
/// projetos Flutter) recusa ponto no nome de arquivo Dart.
String updateUiExampleFile(String mode) => 'update_ui_${mode}_example.dart';

/// Reconhece os exemplos que sobraram (para o `doctor`), inclusive com o
/// nome de até a 0.4.0 (`_exemplo`).
final updateUiExamplePattern =
    RegExp(r'^update_ui_\w+_(?:example|exemplo)\.dart$');

/// No modo custom, usos que fazem parte da aparência vir do kit
/// (padrões que podem mudar ao atualizar o kit). Para o `doctor`.
const customKitLookUses = {
  '.icons.': 'ícones do UpdateStyle',
  '.tone(': 'cores de tom do UpdateStyle',
  'UpdatePulse(': 'pulsar do kit (UpdatePulse)',
  '.resolve(context)': 'estilo resolvido do kit (textos, medidas, cores)',
};

/// Marca da primeira linha: `// ship:ui=<modo>`.
String updateUiMarker(String mode) => '// ship:ui=$mode';

/// Modo marcado na primeira linha de [content], ou `null` sem marca.
String? updateUiModeOf(String content) {
  final first = content.split('\n').first.trim();
  final m = RegExp(r'^// ship:ui=(\w+)$').firstMatch(first);
  return m?[1];
}

/// Argumentos do `UpdateOverlay` em `app_update.dart`, por modo (o
/// `style: appUpdateStyle(context),` vale para todos).
const updaterUiOverlayArgs = {
  'default': '',
  'components': '      components: appUpdateComponents,\n',
  'custom': '      modalBuilder: buildUpdateModal,\n'
      '      whatsNewBuilder: buildWhatsNew,\n'
      '      accessBuilder: buildUpdateAccess,\n',
};

/// Modo custom com o `update_ui.dart` de até a 0.5.x (`buildUpdateFooter`):
/// o `app_update.dart` continua chamando a função que o projeto tem.
const updaterUiOverlayArgsLegacyFooter =
    '      modalBuilder: buildUpdateModal,\n'
    '      whatsNewBuilder: buildWhatsNew,\n'
    '      footerBuilder: buildUpdateFooter,\n';

/// [content] (o `update_ui.dart` do projeto) declara o `buildUpdateFooter`
/// de até a 0.5.x e não o `buildUpdateAccess`.
bool usesLegacyFooterBuilder(String content) =>
    RegExp(r'^Widget\s+buildUpdateFooter\s*\(', multiLine: true)
        .hasMatch(content) &&
    !RegExp(r'^Widget\s+buildUpdateAccess\s*\(', multiLine: true)
        .hasMatch(content);

/// O que `update_ui.dart` precisa ter para o `app_update.dart` de cada modo
/// compilar (aviso na troca de modo).
const updaterUiSymbols = {
  'default': ['appUpdateStyle(BuildContext)'],
  'components': ['appUpdateStyle(BuildContext)', 'appUpdateComponents'],
  'custom': [
    'appUpdateStyle(BuildContext)',
    'buildUpdateModal(BuildContext, UpdateModalView)',
    'buildWhatsNew(BuildContext, WhatsNewView)',
    'buildUpdateAccess(BuildContext, UpdateAccessView, {required bool showVersion})',
  ],
};

const _header = r'''
// Aparência da atualização: modal, ponto de acesso (UpdateAccess) e
// "Novidades".
// Arquivo SEU: o ship cria uma vez e não mexe mais (nem com --force). A 1ª
// linha diz o modo; o "ship doctor" avisa se ela difere de updater.ui.
//
// Três níveis (@@kit_docs@@/13-interface-personalizada.md):
//   default    — tokens: cores, textos, medidas e ícones (UpdateStyle);
//   components — troca peças (botão, linha, moldura...) por widgets seus;
//   custom     — desenha modal, ponto de acesso e "Novidades" do zero.
// A lógica (quando abrir, qual botão, habilitado ou não) é sempre do kit:
// aqui você só cuida do visual.
//
// Mudar de nível: updater.ui no ship.yaml e "ship add updater" (grava um
// exemplo ao lado, sem tocar neste arquivo).
import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter/material.dart';
''';

const _style = r'''
/// Tokens da interface. Tudo comentado = visual padrão, que segue o Theme
/// do app. O [context] é o do MaterialApp.builder: dá para ler o seu tema,
/// ex.: `final t = Theme.of(context).extension<MeuTema>()!;`.
/// (Tire o `const` se usar um valor que não é constante.)
UpdateStyle appUpdateStyle(BuildContext context) {
  return const UpdateStyle(
    // --- cores ---
    // accent: Color(0xFF1565C0),     // destaque (null = colorScheme.primary)
    // onAccent: Colors.white,        // texto/ícone sobre o destaque
    // success: Color(0xFF2E7D32),
    // warning: Color(0xFFEF6C00),
    // danger: Color(0xFFC62828),
    // surface: Colors.white,         // fundo do modal
    // border: Color(0xFFE0E0E0),     // borda do modal e do botão secundário
    // panel: Color(0xFFF5F5F5),      // fundo do "Antes de atualizar"
    // muted: Color(0xFF757575),      // texto secundário
    // barrier: Color(0x99000000),    // fundo escuro atrás do modal
    //
    // --- textos (null = textTheme do app) ---
    // titleStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    // subtitleStyle: TextStyle(fontSize: 14),
    // sectionStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    // bodyStyle: TextStyle(fontSize: 14),
    // captionStyle: TextStyle(fontSize: 12, color: Color(0xFF757575)),
    // versionValueStyle: TextStyle(fontSize: 16),
    // countdownStyle: TextStyle(fontSize: 14, color: Color(0xFFEF6C00)),
    // buttonTextStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    // footerVersionStyle: TextStyle(fontSize: 12),
    // footerButtonStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
    // footerLinkStyle: TextStyle(fontSize: 12),
    //
    // --- medidas ---
    // radius: 16,
    // maxWidth: 640,
    // maxHeight: 720,
    // padding: EdgeInsets.all(32),
    // gap: 20,                       // entre os blocos do modal
    // buttonHeight: 48,
    // footerButtonRadius: 24,
    //
    // --- ícones e animação ---
    // icons: UpdateIcons(refresh: Icons.sync, footerUpdate: Icons.upgrade),
    // pulseDuration: Duration(milliseconds: 750),
    // pulseScale: 0.06,
  );
}
''';

/// Modelos de `update_ui.dart`, por modo. Cada um começa com a marca.
final updaterUiTemplates = {
  for (final (mode, style, extra) in [
    ('default', _style, ''),
    ('components', _style, _components),
    ('custom', _customStyle, _custom),
  ])
    // (o ''' engole a 1ª quebra de linha de cada trecho: vão aqui)
    mode: '${updateUiMarker(mode)}\n$_header\n$style$extra',
};

/// No custom, o estilo só leva a barreira: o resto da aparência é do
/// arquivo do projeto, e não muda quando o kit muda um padrão.
const _customStyle = r'''
/// No modo custom, só a barreira (o fundo escuro atrás do modal, que não
/// fecha com clique) vem do estilo: ela é do kit porque garante que o modal
/// obrigatório não seja contornado. O resto da aparência está neste arquivo.
UpdateStyle appUpdateStyle(BuildContext context) {
  // TROQUE: a cor da barreira.
  return const UpdateStyle(barrier: Color(0x99000000));
}
''';

const _components = r'''

/// Peças substituíveis. Cada uma recebe `(context, dados, fallback)`:
/// devolva o `fallback` (o padrão), embrulhe-o ou troque por um widget seu.
/// Os dados já vêm decididos pelo kit (texto, habilitado, carregando...).
final appUpdateComponents = UpdateComponents(
  // Exemplo ativo: todo botão do modal (Baixar, Atualizar, Depois, Tentar de
  // novo, Entendi e a correção dos critérios). Devolve o padrão.
  button: (context, action, fallback) => fallback,
  // Para usar o seu botão:
  // button: (context, action, _) => MeuBotao(
  //   texto: action.label,
  //   carregando: action.loading,
  //   aoTocar: action.onTap, // null = desabilitado
  //   destaque: action.primary,
  // ),

  // --- ponto de acesso: UpdateAccess() (o "rodapé") ---
  // footerVersion: (context, text, fallback) => fallback,
  // footerUpdateButton: (context, data, fallback) => UpdatePulse(
  //   active: data.pulsing, // pulsa até o usuário abrir o modal
  //   child: MeuBotao(texto: data.label, aoTocar: data.onTap),
  // ),
  // footerManualCheck: (context, data, fallback) => fallback,

  // --- modal e "Novidades" ---
  // frame: (context, data, fallback) => fallback, // moldura (cartão)
  // header: (context, view, fallback) => fallback, // título e subtítulo
  // versions: (context, versions, fallback) => fallback, // (atual, nova)
  // releaseNotes: (context, notes, fallback) => fallback,
  // status: (context, status, fallback) => fallback,
  // checklist: (context, checklist, fallback) => fallback,
  // criterion: (context, criterion, fallback) => fallback,
  // acknowledge: (context, ack, fallback) => fallback, // "Estou ciente"
  // countdown: (context, text, fallback) => fallback,
  // restartNotice: (context, text, fallback) => fallback,
  // actions: (context, actions, fallback) => fallback, // (principal, secundário)
  // line: (context, line, fallback) => fallback, // toda linha com ícone
  // whatsNewHeader: (context, view, fallback) => fallback,
);
''';

const _custom = r'''

// Modal, "Novidades" e ponto de acesso do zero, só com widgets básicos do Flutter
// sobre as visões do kit. A APARÊNCIA É TODA DESTE ARQUIVO: cores, ícones,
// textos, medidas e o pulsar do rodapé. Atualizar o kit não muda nada daqui.
// Do kit vêm só o conteúdo (as visões: textos, tom, tipo de ícone, botões
// habilitados), quando mostrar e a barreira atrás do modal.
// Os valores reproduzem o visual padrão do kit: troque os pontos marcados
// com "TROQUE:" pelos do seu sistema de design.
// Os `switch` são exaustivos e sem caso genérico: se o kit ganhar um status,
// tom ou tipo de ícone novo, o compilador aponta aqui o que falta tratar.

// TROQUE: medidas.
const _radius = 16.0;
const _maxWidth = 640.0;
const _maxHeight = 720.0;
const _padding = EdgeInsets.all(32);
const _gap = 20.0;
const _buttonHeight = 48.0;
const _footerButtonRadius = 24.0;

// TROQUE: cores fixas dos tons (as demais vêm do Theme do app, em _Look).
const _success = Color(0xFF2E7D32);
const _warning = Color(0xFFEF6C00);
const _danger = Color(0xFFC62828);

/// TROQUE: o ícone de cada tipo de linha.
IconData _iconOf(UpdateIconKind kind) => switch (kind) {
      UpdateIconKind.pass => Icons.check_circle_outline,
      UpdateIconKind.fail => Icons.cancel_outlined,
      UpdateIconKind.acknowledge => Icons.info_outline,
      UpdateIconKind.blocked => Icons.block,
      UpdateIconKind.info => Icons.info_outline,
      UpdateIconKind.warning => Icons.warning_amber_rounded,
      UpdateIconKind.check => Icons.fact_check_outlined,
      UpdateIconKind.error => Icons.error_outline,
      UpdateIconKind.downloaded => Icons.download_done,
    };

/// Cores e textos, lidos do Theme do app (não do kit).
/// TROQUE: pelos do seu sistema de design.
class _Look {
  final Color accent;
  final Color muted;
  final Color surface;
  final Color border;
  final Color panel;
  final TextStyle title;
  final TextStyle subtitle;
  final TextStyle section;
  final TextStyle body;
  final TextStyle caption;
  final TextStyle versionValue;
  final TextStyle countdown;
  final TextStyle footerVersion;
  final TextStyle footerLink;

  const _Look._({
    required this.accent,
    required this.muted,
    required this.surface,
    required this.border,
    required this.panel,
    required this.title,
    required this.subtitle,
    required this.section,
    required this.body,
    required this.caption,
    required this.versionValue,
    required this.countdown,
    required this.footerVersion,
    required this.footerLink,
  });

  factory _Look.of(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = theme.hintColor;
    const none = TextStyle();
    return _Look._(
      accent: theme.colorScheme.primary,
      muted: muted,
      surface: theme.colorScheme.surface,
      border: theme.dividerColor,
      panel: theme.colorScheme.surfaceContainerHighest,
      title: text.headlineSmall ?? none,
      subtitle: text.bodyMedium ?? none,
      section: text.titleSmall ?? none,
      body: text.bodyMedium ?? none,
      caption: (text.bodySmall ?? none).copyWith(color: muted),
      versionValue: text.titleMedium ?? none,
      countdown: (text.titleSmall ?? none).copyWith(color: _warning),
      footerVersion: (text.bodySmall ?? none).copyWith(color: muted),
      footerLink: text.bodySmall ?? none,
    );
  }

  /// TROQUE: a cor de cada tom.
  Color toneColor(UpdateTone tone) => switch (tone) {
        UpdateTone.neutral => muted,
        UpdateTone.info => accent,
        UpdateTone.success => _success,
        UpdateTone.warning => _warning,
        UpdateTone.danger => _danger,
      };
}

/// O modal de atualização. A barreira escura atrás é do kit; a posição na
/// tela é sua.
Widget buildUpdateModal(BuildContext context, UpdateModalView v) {
  final look = _Look.of(context);
  final (current, next) = (v.current, v.next);
  return _card(look, [
    // TROQUE: os seus textos.
    Text(v.title, style: look.title),
    const SizedBox(height: 8),
    Text(v.subtitle, style: look.subtitle),
    if (current != null && next != null) ...[
      const SizedBox(height: _gap),
      Row(children: [
        Expanded(child: _version(look, current)),
        Expanded(child: _version(look, next)),
      ]),
    ],
    if (v.releaseNotes case final notes?) ...[
      const SizedBox(height: _gap),
      // Uma versão pulada era mais urgente que a nova.
      if (notes.urgencyNotice case final notice?) _line(look, notice),
      Text(notes.title, style: look.section),
      const SizedBox(height: 8),
      if (notes.notes.isEmpty)
        Text(notes.emptyText, style: look.body.copyWith(color: look.muted)),
      for (final note in notes.notes) Text('•  $note', style: look.body),
      if (notes.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(notes.warningsTitle, style: look.section),
        const SizedBox(height: 8),
        for (final warning in notes.warnings) _line(look, warning),
      ],
      _previousVersions(
          look, notes.previousTitle, notes.changesSince, notes.previous),
    ],
    const SizedBox(height: _gap),
    _status(look, v.status),
    if (v.checklist case final checklist?) ...[
      const SizedBox(height: _gap),
      _checklist(look, checklist),
    ],
    if (v.countdown case final countdown?) ...[
      const SizedBox(height: 16),
      Text(countdown, style: look.countdown),
    ],
    const SizedBox(height: 16),
    Text(v.restartNotice, style: look.caption),
    const SizedBox(height: 24),
    if (v.primary case final primary?) _button(look, primary),
    if (v.primary != null && v.secondary != null) const SizedBox(height: 12),
    if (v.secondary case final secondary?) _button(look, secondary),
  ]);
}

/// "Novidades da versão X", logo depois de atualizar.
Widget buildWhatsNew(BuildContext context, WhatsNewView v) {
  final look = _Look.of(context);
  return _card(look, [
    // TROQUE: o ícone do topo.
    Icon(Icons.celebration_outlined, size: 40, color: look.accent),
    const SizedBox(height: 12),
    Text(v.title, style: look.title),
    const SizedBox(height: 8),
    Text(v.subtitle, style: look.subtitle),
    const SizedBox(height: _gap),
    for (final note in v.notes)
      _line(
          look,
          UpdateLineView(
              text: note, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
    _previousVersions(look, v.previousTitle, v.changesSince, v.previous),
    const SizedBox(height: 24),
    _button(look, v.close),
  ]);
}

/// O ponto de acesso (todo UpdateAccess() sem builder próprio): versão
/// instalada + "Atualização disponível" / "Verificar atualização". Pode ser
/// o que o seu design pedir: botão, ícone, item de menu.
Widget buildUpdateAccess(BuildContext context, UpdateAccessView v,
    {required bool showVersion}) {
  final look = _Look.of(context);
  final version = Text(v.versionText, style: look.footerVersion);
  final Widget action = switch (v.action) {
    // Atualização desligada (ex.: flutter run sem --dart-define).
    UpdateAccessHidden() => const SizedBox.shrink(),
    UpdateAccessAvailable(:final label, :final pulsing, :final onTap) =>
      _Pulse(
        active: pulsing, // pulsa até o usuário abrir o modal
        glow: look.accent,
        // TROQUE: o botão de destaque do seu sistema de design.
        child: FilledButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.system_update_alt, size: 18),
          label: Text(label),
        ),
      ),
    UpdateAccessManualCheck(:final text, :final tone, :final onCheck) =>
      // TROQUE: o link/botão discreto do seu sistema de design.
      TextButton.icon(
        onPressed: onCheck, // null enquanto verifica ou mostra o resultado
        icon: Icon(Icons.refresh, size: 16, color: look.toneColor(tone)),
        label: Text(text,
            style: look.footerLink.copyWith(color: look.toneColor(tone))),
      ),
  };
  return Row(mainAxisSize: MainAxisSize.min, children: [
    action,
    if (showVersion) ...[const SizedBox(width: 12), version],
  ]);
}

/// TROQUE: o cartão (modal) do seu sistema de design.
Widget _card(_Look look, List<Widget> children) => Center(
      child: Container(
        constraints:
            const BoxConstraints(maxWidth: _maxWidth, maxHeight: _maxHeight),
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: look.surface,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: look.border),
        ),
        child: SingleChildScrollView(
          padding: _padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );

/// TROQUE: o botão do seu sistema de design. `onTap == null` = desabilitado.
Widget _button(_Look look, UpdateAction a) {
  final child = Row(mainAxisSize: MainAxisSize.min, children: [
    if (a.loading) ...[
      const SizedBox(
          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 10),
    ],
    Flexible(child: Text(a.label, textAlign: TextAlign.center)),
  ]);
  const size = Size.fromHeight(_buttonHeight);
  return a.primary
      ? FilledButton(
          onPressed: a.onTap,
          style: FilledButton.styleFrom(
              minimumSize: size, backgroundColor: look.accent),
          child: child)
      : OutlinedButton(
          onPressed: a.onTap,
          style: OutlinedButton.styleFrom(minimumSize: size),
          child: child);
}

/// TROQUE: as versões que o usuário pulou, num card que abre ao clicar.
/// Só exibição: o que se instala é sempre a versão nova. Os dados estão em
/// `versions` (a nova primeiro): dá para mostrar em lista, num modal
/// próprio, como preferir.
Widget _previousVersions(_Look look, String? title, String? subtitle,
    Iterable<UpdateVersionNotesView> versions) {
  if (versions.isEmpty) return const SizedBox.shrink();
  return ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    shape: const Border(),
    collapsedShape: const Border(),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    title: Text(title ?? '', style: look.section),
    subtitle: subtitle == null ? null : Text(subtitle, style: look.caption),
    children: [
      for (final version in versions) ...[
        const SizedBox(height: 8),
        Row(children: [
          Text(version.title,
              style: look.body.copyWith(fontWeight: FontWeight.w600)),
          if (version.urgencyLabel case final label?) ...[
            const SizedBox(width: 8),
            Text(label,
                style: look.caption
                    .copyWith(color: look.toneColor(version.tone))),
          ],
        ]),
        const SizedBox(height: 4),
        for (final note in version.notes) Text('•  $note', style: look.body),
        for (final warning in version.warnings) _line(look, warning),
      ],
    ],
  );
}

/// TROQUE: a linha com ícone (avisos, critérios, motivos, status).
Widget _line(_Look look, UpdateLineView l) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_iconOf(l.icon), size: 20, color: look.toneColor(l.tone)),
        const SizedBox(width: 10),
        Expanded(child: Text(l.text, style: look.body)),
      ]),
    );

Widget _version(_Look look, UpdateVersionView v) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(v.label, style: look.caption),
      const SizedBox(height: 4),
      Text(v.value, style: look.versionValue),
    ]);

Widget _status(_Look look, UpdateStatusView status) => switch (status) {
      UpdateStatusChecking(:final text) ||
      UpdateStatusInstalling(:final text) =>
        Row(children: [
          // TROQUE: o seu indicador de carregamento.
          SizedBox(
            width: 22,
            height: 22,
            child:
                CircularProgressIndicator(strokeWidth: 2.5, color: look.accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: look.body)),
        ]),
      UpdateStatusDownloading(:final text, :final fraction) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: look.body),
          const SizedBox(height: 8),
          // TROQUE: a sua barra de progresso.
          LinearProgressIndicator(value: fraction, color: look.accent),
        ]),
      UpdateStatusUpToDate(:final text) => _line(
          look,
          UpdateLineView(
              text: text, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
      // Android: instalação cancelada ou sem permissão (o texto explica e o
      // botão principal vira "Permitir" quando falta a permissão).
      UpdateStatusReady(:final text, attempt: _?) => _line(
          look,
          UpdateLineView(
              text: text,
              tone: UpdateTone.warning,
              icon: UpdateIconKind.warning)),
      UpdateStatusReady(:final text) => _line(
          look,
          UpdateLineView(
              text: text,
              tone: UpdateTone.success,
              icon: UpdateIconKind.downloaded)),
      UpdateStatusError(:final text) => _line(
          look,
          UpdateLineView(
              text: text, tone: UpdateTone.danger, icon: UpdateIconKind.error)),
      // Disponível: os botões dizem o resto.
      UpdateStatusNone() => const SizedBox.shrink(),
    };

/// "Antes de atualizar": critérios do projeto, motivos do aparelho e
/// "Estou ciente".
Widget _checklist(_Look look, UpdateChecklistView checklist) {
  final acknowledge = checklist.acknowledge;
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: look.panel,
      borderRadius: BorderRadius.circular(_radius / 2),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(checklist.title, style: look.section),
      const SizedBox(height: 10),
      for (final criterion in checklist.criteria) ...[
        _line(look, criterion.line),
        if (criterion.fix case final fix?) ...[
          _button(look, fix),
          const SizedBox(height: 8),
        ],
      ],
      for (final reason in checklist.engine) _line(look, reason),
      if (acknowledge != null)
        // TROQUE: a sua caixa de marcar.
        CheckboxListTile(
          value: acknowledge.value,
          onChanged: (checked) => acknowledge.onChanged(checked ?? false),
          title: Text(acknowledge.text, style: look.body),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
    ]),
  );
}

/// Pulsar do botão do rodapé enquanto o modal está fechado.
/// TROQUE: duração, escala e brilho.
class _Pulse extends StatefulWidget {
  final bool active;
  final Color glow;
  final Widget child;
  const _Pulse({required this.active, required this.glow, required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 750));

  @override
  void initState() {
    super.initState();
    _apply();
  }

  @override
  void didUpdateWidget(covariant _Pulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _apply();
  }

  void _apply() {
    if (widget.active) {
      _controller.repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_controller.value);
          return Transform.scale(
            scale: 1 + 0.06 * t,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_footerButtonRadius),
                boxShadow: [
                  BoxShadow(
                    color: widget.glow.withValues(alpha: 0.45 * t),
                    blurRadius: 6 + 10 * t,
                    spreadRadius: 1 + 3 * t,
                  ),
                ],
              ),
              child: child,
            ),
          );
        },
      );
}
''';
