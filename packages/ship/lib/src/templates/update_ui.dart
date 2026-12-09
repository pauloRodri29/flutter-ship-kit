/// `update_ui.dart`: a aparência da atualização no projeto
/// (docs/13-interface-personalizada.md). Um modelo por `updater.ui`.
library;

/// Nome do arquivo do projeto, dentro de `updater.dir`.
const updateUiFile = 'update_ui.dart';

/// Exemplo gravado ao lado quando o modo muda e o arquivo do projeto já
/// existe. Com `_` e não `.` no nome: o lint `file_names` (padrão nos
/// projetos Flutter) recusa ponto no nome de arquivo Dart.
String updateUiExampleFile(String mode) => 'update_ui_${mode}_exemplo.dart';

/// Reconhece os exemplos que sobraram (para o `doctor`).
final updateUiExamplePattern = RegExp(r'^update_ui_\w+_exemplo\.dart$');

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
      '      footerBuilder: buildUpdateFooter,\n',
};

/// O que `update_ui.dart` precisa ter para o `app_update.dart` de cada modo
/// compilar (aviso na troca de modo).
const updaterUiSymbols = {
  'default': ['appUpdateStyle(BuildContext)'],
  'components': ['appUpdateStyle(BuildContext)', 'appUpdateComponents'],
  'custom': [
    'appUpdateStyle(BuildContext)',
    'buildUpdateModal(BuildContext, UpdateModalView)',
    'buildWhatsNew(BuildContext, WhatsNewView)',
    'buildUpdateFooter(BuildContext, UpdateFooterView, {required bool showVersion})',
  ],
};

const _header = r'''
// Aparência da atualização: modal, rodapé e "Novidades".
// Arquivo SEU: o ship cria uma vez e não mexe mais (nem com --force). A 1ª
// linha diz o modo; o "ship doctor" avisa se ela difere de updater.ui.
//
// Três níveis (docs/13-interface-personalizada.md do kit):
//   default    — tokens: cores, textos, medidas e ícones (UpdateStyle);
//   components — troca peças (botão, linha, moldura...) por widgets seus;
//   custom     — desenha modal, rodapé e "Novidades" do zero.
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
  for (final (mode, extra) in [
    ('default', ''),
    ('components', _components),
    ('custom', _custom),
  ])
    // (o ''' engole a 1ª quebra de linha de cada trecho: vão aqui)
    mode: '${updateUiMarker(mode)}\n$_header\n$_style$extra',
};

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

  // --- rodapé ---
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

// Modal, "Novidades" e rodapé do zero, só com widgets básicos do Flutter
// sobre as visões do kit. Reproduz o visual padrão: troque os pontos
// marcados com "TROQUE:" pelos widgets do seu sistema de design.
// Os `switch` são exaustivos e sem caso genérico: se o kit ganhar um status
// novo, o compilador aponta aqui o que falta tratar.

ResolvedUpdateStyle _estilo(BuildContext context) =>
    UpdateScope.of(context).style.resolve(context);

/// O modal de atualização. A barreira escura atrás é do kit; a posição na
/// tela é sua.
Widget buildUpdateModal(BuildContext context, UpdateModalView v) {
  final s = _estilo(context);
  final (atual, nova) = (v.current, v.next);
  return _cartao(s, [
    // TROQUE: os seus textos.
    Text(v.title, style: s.titleStyle),
    const SizedBox(height: 8),
    Text(v.subtitle, style: s.subtitleStyle),
    if (atual != null && nova != null) ...[
      SizedBox(height: s.gap),
      Row(children: [
        Expanded(child: _versao(s, atual)),
        Expanded(child: _versao(s, nova)),
      ]),
    ],
    if (v.releaseNotes case final notas?) ...[
      SizedBox(height: s.gap),
      Text(notas.title, style: s.sectionStyle),
      const SizedBox(height: 8),
      if (notas.notes.isEmpty)
        Text(notas.emptyText, style: s.bodyStyle.copyWith(color: s.muted)),
      for (final nota in notas.notes) Text('•  $nota', style: s.bodyStyle),
      if (notas.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(notas.warningsTitle, style: s.sectionStyle),
        const SizedBox(height: 8),
        for (final aviso in notas.warnings) _linha(s, aviso),
      ],
    ],
    SizedBox(height: s.gap),
    _status(s, v.status),
    if (v.checklist case final lista?) ...[
      SizedBox(height: s.gap),
      _checklist(s, lista),
    ],
    if (v.countdown case final contagem?) ...[
      const SizedBox(height: 16),
      Text(contagem, style: s.countdownStyle),
    ],
    const SizedBox(height: 16),
    Text(v.restartNotice, style: s.captionStyle),
    const SizedBox(height: 24),
    if (v.primary case final principal?) _botao(s, principal),
    if (v.primary != null && v.secondary != null) const SizedBox(height: 12),
    if (v.secondary case final secundario?) _botao(s, secundario),
  ]);
}

/// "Novidades da versão X", logo depois de atualizar.
Widget buildWhatsNew(BuildContext context, WhatsNewView v) {
  final s = _estilo(context);
  return _cartao(s, [
    Icon(s.icons.whatsNew, size: 40, color: s.accent),
    const SizedBox(height: 12),
    Text(v.title, style: s.titleStyle),
    const SizedBox(height: 8),
    Text(v.subtitle, style: s.subtitleStyle),
    SizedBox(height: s.gap),
    for (final nota in v.notes)
      _linha(
          s,
          UpdateLineView(
              text: nota, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
    const SizedBox(height: 24),
    _botao(s, v.close),
  ]);
}

/// Versão instalada + "Atualização disponível" / "Verificar atualização".
Widget buildUpdateFooter(BuildContext context, UpdateFooterView v,
    {required bool showVersion}) {
  final s = _estilo(context);
  final versao = Text(v.versionText, style: s.footerVersionStyle);
  final Widget acao = switch (v.action) {
    // Atualização desligada (ex.: flutter run sem --dart-define).
    UpdateFooterHidden() => const SizedBox.shrink(),
    UpdateFooterAvailable(:final label, :final pulsing, :final onTap) =>
      UpdatePulse(
        active: pulsing,
        // TROQUE: o botão de destaque do seu sistema de design.
        child: FilledButton.icon(
          onPressed: onTap,
          icon: Icon(s.icons.footerUpdate, size: 18),
          label: Text(label),
        ),
      ),
    UpdateFooterManualCheck(:final text, :final tone, :final onCheck) =>
      // TROQUE: o link/botão discreto do seu sistema de design.
      TextButton.icon(
        onPressed: onCheck, // null enquanto verifica ou mostra o resultado
        icon: Icon(s.icons.refresh, size: 16, color: s.tone(tone)),
        label: Text(text,
            style: s.footerLinkStyle.copyWith(color: s.tone(tone))),
      ),
  };
  return Row(mainAxisSize: MainAxisSize.min, children: [
    acao,
    if (showVersion) ...[const SizedBox(width: 12), versao],
  ]);
}

/// TROQUE: o cartão (modal) do seu sistema de design.
Widget _cartao(ResolvedUpdateStyle s, List<Widget> filhos) => Center(
      child: Container(
        constraints:
            BoxConstraints(maxWidth: s.maxWidth, maxHeight: s.maxHeight),
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: s.surface,
          borderRadius: BorderRadius.circular(s.radius),
          border: Border.all(color: s.border),
        ),
        child: SingleChildScrollView(
          padding: s.padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: filhos,
          ),
        ),
      ),
    );

/// TROQUE: o botão do seu sistema de design. `onTap == null` = desabilitado.
Widget _botao(ResolvedUpdateStyle s, UpdateAction a) {
  final filho = Row(mainAxisSize: MainAxisSize.min, children: [
    if (a.loading) ...[
      const SizedBox(
          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 10),
    ],
    Flexible(child: Text(a.label, textAlign: TextAlign.center)),
  ]);
  final tamanho = Size.fromHeight(s.buttonHeight);
  return a.primary
      ? FilledButton(
          onPressed: a.onTap,
          style: FilledButton.styleFrom(
              minimumSize: tamanho, backgroundColor: s.accent),
          child: filho)
      : OutlinedButton(
          onPressed: a.onTap,
          style: OutlinedButton.styleFrom(minimumSize: tamanho),
          child: filho);
}

/// TROQUE: a linha com ícone (avisos, critérios, motivos, status).
Widget _linha(ResolvedUpdateStyle s, UpdateLineView l) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(s.icons.of(l.icon), size: 20, color: s.tone(l.tone)),
        const SizedBox(width: 10),
        Expanded(child: Text(l.text, style: s.bodyStyle)),
      ]),
    );

Widget _versao(ResolvedUpdateStyle s, UpdateVersionView v) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(v.label, style: s.captionStyle),
      const SizedBox(height: 4),
      Text(v.value, style: s.versionValueStyle),
    ]);

Widget _status(ResolvedUpdateStyle s, UpdateStatusView status) =>
    switch (status) {
      UpdateStatusChecking(:final text) ||
      UpdateStatusInstalling(:final text) =>
        Row(children: [
          // TROQUE: o seu indicador de carregamento.
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: s.accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: s.bodyStyle)),
        ]),
      UpdateStatusDownloading(:final text, :final fraction) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: s.bodyStyle),
          const SizedBox(height: 8),
          // TROQUE: a sua barra de progresso.
          LinearProgressIndicator(value: fraction, color: s.accent),
        ]),
      UpdateStatusUpToDate(:final text) => _linha(
          s,
          UpdateLineView(
              text: text, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
      UpdateStatusReady(:final text) => _linha(
          s,
          UpdateLineView(
              text: text,
              tone: UpdateTone.success,
              icon: UpdateIconKind.downloaded)),
      UpdateStatusError(:final text) => _linha(
          s,
          UpdateLineView(
              text: text, tone: UpdateTone.danger, icon: UpdateIconKind.error)),
      // Disponível: os botões dizem o resto.
      UpdateStatusNone() => const SizedBox.shrink(),
    };

/// "Antes de atualizar": critérios do projeto, motivos do aparelho e
/// "Estou ciente".
Widget _checklist(ResolvedUpdateStyle s, UpdateChecklistView lista) {
  final ciencia = lista.acknowledge;
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: s.panel,
      borderRadius: BorderRadius.circular(s.radius / 2),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(lista.title, style: s.sectionStyle),
      const SizedBox(height: 10),
      for (final criterio in lista.criteria) ...[
        _linha(s, criterio.line),
        if (criterio.fix case final correcao?) ...[
          _botao(s, correcao),
          const SizedBox(height: 8),
        ],
      ],
      for (final motivo in lista.engine) _linha(s, motivo),
      if (ciencia != null)
        // TROQUE: a sua caixa de marcar.
        CheckboxListTile(
          value: ciencia.value,
          onChanged: (marcado) => ciencia.onChanged(marcado ?? false),
          title: Text(ciencia.text, style: s.bodyStyle),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
    ]),
  );
}
''';
