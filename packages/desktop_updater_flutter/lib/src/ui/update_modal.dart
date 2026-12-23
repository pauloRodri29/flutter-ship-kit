import 'package:flutter/material.dart';

import '../controller.dart';
import '../texts.dart';
import 'parts.dart';
import 'scope.dart';
import 'views.dart';

/// Camada do modal de atualização e do "Novidades". Coloque no topo do app:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => UpdateOverlay(
///     controller: appUpdate,
///     texts: UpdateTexts.pt(appName: 'Meu App'),
///     child: child!,
///   ),
/// )
/// ```
///
/// Aparece em qualquer tela, inclusive antes do login.
class UpdateOverlay extends StatelessWidget {
  final UpdateController controller;
  final UpdateTexts texts;

  /// Tokens (nível 1 do doc 13).
  final UpdateStyle style;

  /// Peças substituíveis (nível 2 do doc 13).
  final UpdateComponents components;

  /// Modal desenhado do zero (nível 3 do doc 13). A barreira é do kit.
  final UpdateModalBuilder? modalBuilder;

  /// "Novidades" desenhado do zero (nível 3). A barreira é do kit.
  final WhatsNewBuilder? whatsNewBuilder;

  /// Ponto de acesso desenhado do zero (nível 3): vale para todo
  /// `UpdateAccess()` que não tiver o próprio `builder` (os presets
  /// `.icon()`, `.tile()` e `.banner()` não usam).
  final UpdateAccessBuilder? accessBuilder;

  /// Nome de até a 0.5.x de [accessBuilder] (vale o [accessBuilder] quando
  /// vierem os dois).
  final UpdateAccessBuilder? footerBuilder;
  final Widget child;

  const UpdateOverlay({
    super.key,
    required this.controller,
    required this.texts,
    this.style = const UpdateStyle(),
    this.components = const UpdateComponents(),
    this.modalBuilder,
    this.whatsNewBuilder,
    this.accessBuilder,
    this.footerBuilder,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return UpdateScope(
      controller: controller,
      texts: texts,
      style: style,
      components: components,
      modalBuilder: modalBuilder,
      whatsNewBuilder: whatsNewBuilder,
      accessBuilder: accessBuilder ?? footerBuilder,
      child: ListenableBuilder(
        listenable: controller,
        child: child,
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            child!,
            // A atualização tem prioridade (ex.: crítica logo depois de outra).
            if (controller.modalOpen)
              const UpdateModal()
            else if (controller.whatsNew != null)
              WhatsNewModal(
                whatsNew: controller.whatsNew!,
                onClose: controller.dismissWhatsNew,
              ),
          ],
        ),
      ),
    );
  }
}

/// "Novidades da versão X": aparece logo que o app reabre atualizado.
class WhatsNewModal extends StatelessWidget {
  final WhatsNew whatsNew;
  final VoidCallback onClose;
  const WhatsNewModal(
      {super.key, required this.whatsNew, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:texts, :whatsNewBuilder) = UpdateScope.of(context);
    final view = WhatsNewView.from(whatsNew, texts, onClose);
    return _Barrier(
      child: whatsNewBuilder?.call(context, view) ?? DefaultWhatsNew(view),
    );
  }
}

/// O modal da atualização (versões, notas, status, motivos e botões).
class UpdateModal extends StatelessWidget {
  const UpdateModal({super.key});

  @override
  Widget build(BuildContext context) {
    final UpdateScope(:controller, :texts, :modalBuilder) =
        UpdateScope.of(context);
    // Escuta por conta própria: como `const`, o pai não o reconstrói. A
    // visão é nova a cada notificação do controlador.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final view = UpdateModalView.from(controller, texts);
        return _Barrier(
          child: modalBuilder?.call(context, view) ?? DefaultUpdateModal(view),
        );
      },
    );
  }
}

/// Camada do kit em volta de qualquer modal (padrão ou do projeto): fundo
/// escuro que **não** fecha com clique (o modal pode ser obrigatório).
class _Barrier extends StatelessWidget {
  final Widget child;
  const _Barrier({required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ModalBarrier(
              color: updateStyleOf(context).barrier, dismissible: false),
          child,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Padrão: só desenha o que a visão manda, com os tokens resolvidos. Cada
// bloco passa pela peça correspondente de UpdateComponents.
// ---------------------------------------------------------------------------

/// Moldura (peça `frame`). A barreira fica com o [_Barrier].
class _Frame extends StatelessWidget {
  final List<Widget> children;
  final bool isWhatsNew;
  const _Frame({required this.children, required this.isWhatsNew});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final fallback = Center(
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
            children: children,
          ),
        ),
      ),
    );
    return updateComponentsOf(context).frame.apply(context,
        UpdateFrameData(children: children, isWhatsNew: isWhatsNew), fallback);
  }
}

/// Um bloco em coluna, largura cheia (como os filhos diretos da moldura).
Widget _block(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );

/// O "Novidades" padrão (cartão centralizado), a partir da visão. Use num
/// `whatsNewBuilder` para embrulhar ou complementar o padrão. A barreira
/// atrás é do kit: este widget é só o conteúdo. Precisa de um
/// `UpdateScope` acima (estilo e peças).
class DefaultWhatsNew extends StatelessWidget {
  final WhatsNewView view;
  const DefaultWhatsNew(this.view, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final c = updateComponentsOf(context);
    return _Frame(isWhatsNew: true, children: [
      c.whatsNewHeader.apply(
        context,
        view,
        _block([
          Icon(s.icons.whatsNew, size: 40, color: s.accent),
          const SizedBox(height: 12),
          Text(view.title, style: s.titleStyle),
          const SizedBox(height: 8),
          Text(view.subtitle, style: s.subtitleStyle),
        ]),
      ),
      SizedBox(height: s.gap),
      for (final note in view.notes)
        _Line(UpdateLineView(
            text: note, tone: UpdateTone.success, icon: UpdateIconKind.pass)),
      if (view.previous.isNotEmpty) ...[
        const SizedBox(height: 12),
        _PreviousVersions(
          title: view.previousTitle ?? '',
          subtitle: view.changesSince,
          versions: view.previous.toList(),
        ),
      ],
      const SizedBox(height: 24),
      _Button(view.close),
    ]);
  }
}

/// O modal de atualização padrão (cartão centralizado), a partir da visão.
/// Use num `modalBuilder` para embrulhar ou complementar o padrão. A
/// barreira atrás é do kit: este widget é só o conteúdo. Precisa de um
/// `UpdateScope` acima (estilo e peças).
class DefaultUpdateModal extends StatelessWidget {
  final UpdateModalView view;
  const DefaultUpdateModal(this.view, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final c = updateComponentsOf(context);
    final v = view;
    final gap = SizedBox(height: s.gap);
    final (current, next) = (v.current, v.next);

    return _Frame(isWhatsNew: false, children: [
      c.header.apply(
        context,
        v,
        _block([
          Text(v.title, style: s.titleStyle),
          const SizedBox(height: 8),
          Text(v.subtitle, style: s.subtitleStyle),
        ]),
      ),
      if (current != null && next != null) ...[
        gap,
        c.versions.apply(context, (current, next),
            Row(children: [_Version(current), _Version(next)])),
      ],
      if (v.releaseNotes case final notes?) ...[
        gap,
        c.releaseNotes.apply(context, notes, _ReleaseNotes(notes)),
      ],
      gap,
      c.status.apply(context, v.status, _Status(v.status)),
      if (v.checklist case final checklist?) ...[
        gap,
        c.checklist.apply(context, checklist, _Checklist(checklist)),
      ],
      if (v.countdown case final countdown?) ...[
        const SizedBox(height: 16),
        c.countdown.apply(
            context, countdown, Text(countdown, style: s.countdownStyle)),
      ],
      const SizedBox(height: 16),
      c.restartNotice.apply(context, v.restartNotice,
          Text(v.restartNotice, style: s.captionStyle)),
      const SizedBox(height: 24),
      c.actions.apply(context, (v.primary, v.secondary),
          _Actions(primary: v.primary, secondary: v.secondary)),
    ]);
  }
}

class _Version extends StatelessWidget {
  final UpdateVersionView view;
  const _Version(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.label, style: s.captionStyle),
        const SizedBox(height: 4),
        Text(view.value, style: s.versionValueStyle),
      ]),
    );
  }
}

class _ReleaseNotes extends StatelessWidget {
  final UpdateReleaseNotesView view;
  const _ReleaseNotes(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (view.urgencyNotice case final notice?) ...[
        _Line(notice),
        const SizedBox(height: 4),
      ],
      Text(view.title, style: s.sectionStyle),
      const SizedBox(height: 8),
      if (view.notes.isEmpty)
        Text(view.emptyText, style: s.bodyStyle.copyWith(color: s.muted)),
      for (final note in view.notes) _Bullet(note),
      if (view.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(view.warningsTitle, style: s.sectionStyle),
        const SizedBox(height: 8),
        for (final w in view.warnings) _Line(w),
      ],
      if (view.previous.isNotEmpty) ...[
        const SizedBox(height: 12),
        _PreviousVersions(
          title: view.previousTitle ?? '',
          subtitle: view.changesSince,
          versions: view.previous.toList(),
        ),
      ],
    ]);
  }
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text('•  $text', style: updateStyleOf(context).bodyStyle),
      );
}

/// "Versões anteriores (N)": fechado por padrão, abre ao clicar. Só leitura:
/// o que se instala é sempre a versão nova.
class _PreviousVersions extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<UpdateVersionNotesView> versions;
  const _PreviousVersions(
      {required this.title, this.subtitle, required this.versions});

  @override
  State<_PreviousVersions> createState() => _PreviousVersionsState();
}

class _PreviousVersionsState extends State<_PreviousVersions> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _open = !_open),
          child: Row(children: [
            AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(s.icons.expand, size: 20, color: s.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: s.sectionStyle),
                  if (widget.subtitle case final sub?)
                    Text(sub, style: s.captionStyle),
                ],
              ),
            ),
          ]),
        ),
      ),
      if (_open)
        for (final v in widget.versions) ...[
          const SizedBox(height: 12),
          Row(children: [
            Text(v.title,
                style: s.bodyStyle.copyWith(fontWeight: FontWeight.w600)),
            if (v.urgencyLabel case final label?) ...[
              const SizedBox(width: 8),
              Text(label,
                  style: s.captionStyle.copyWith(color: s.tone(v.tone))),
            ],
          ]),
          const SizedBox(height: 6),
          for (final note in v.notes) _Bullet(note),
          for (final w in v.warnings) _Line(w),
        ],
    ]);
  }
}

class _Status extends StatelessWidget {
  final UpdateStatusView status;
  const _Status(this.status);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);

    Widget spinner(String text) => Row(children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: s.accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: s.bodyStyle)),
        ]);

    Widget line(String text, UpdateTone tone, UpdateIconKind icon) =>
        _Line(UpdateLineView(text: text, tone: tone, icon: icon));

    return switch (status) {
      UpdateStatusChecking(:final text) ||
      UpdateStatusInstalling(:final text) =>
        spinner(text),
      UpdateStatusUpToDate(:final text) =>
        line(text, UpdateTone.success, UpdateIconKind.pass),
      UpdateStatusDownloading(:final text, :final fraction) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: s.bodyStyle),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              color: s.accent,
            ),
          ),
        ]),
      // Android: tentativa cancelada ou sem permissão; o texto explica.
      UpdateStatusReady(:final text, attempt: _?) =>
        line(text, UpdateTone.warning, UpdateIconKind.warning),
      UpdateStatusReady(:final text) =>
        line(text, UpdateTone.success, UpdateIconKind.downloaded),
      UpdateStatusError(:final text) =>
        line(text, UpdateTone.danger, UpdateIconKind.error),
      UpdateStatusNone() => const SizedBox.shrink(),
    };
  }
}

/// "Antes de atualizar": os critérios do projeto como checklist (✓ aceito,
/// ✗ recusado com a ação de correção, ! pede "Estou ciente") e os motivos do
/// motor (bateria, disco, conexão...).
class _Checklist extends StatelessWidget {
  final UpdateChecklistView view;
  const _Checklist(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final c = updateComponentsOf(context);
    final ack = view.acknowledge;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: s.panel,
        borderRadius: BorderRadius.circular(s.radius / 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(view.title, style: s.sectionStyle),
        const SizedBox(height: 10),
        for (final criterion in view.criteria)
          c.criterion.apply(context, criterion, _CriterionRow(criterion)),
        for (final line in view.engine) _Line(line),
        if (ack != null) ...[
          const SizedBox(height: 8),
          c.acknowledge.apply(context, ack, _Acknowledge(ack)),
        ],
      ]),
    );
  }
}

class _Acknowledge extends StatelessWidget {
  final UpdateAcknowledgeView view;
  const _Acknowledge(this.view);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return InkWell(
      onTap: () => view.onChanged(!view.value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          Checkbox(
            value: view.value,
            activeColor: s.accent,
            checkColor: s.onAccent,
            onChanged: (v) => view.onChanged(v ?? false),
          ),
          Expanded(child: Text(view.text, style: s.bodyStyle)),
        ]),
      ),
    );
  }
}

class _CriterionRow extends StatelessWidget {
  final UpdateCriterionView view;
  const _CriterionRow(this.view);

  @override
  Widget build(BuildContext context) {
    final fix = view.fix;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Line(view.line),
      if (fix != null) ...[
        _Button(fix),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _Actions extends StatelessWidget {
  final UpdateAction? primary;
  final UpdateAction? secondary;
  const _Actions({this.primary, this.secondary});

  @override
  Widget build(BuildContext context) {
    // Um embaixo do outro, largura cheia: cabe em qualquer idioma.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (primary != null) _Button(primary!),
      if (primary != null && secondary != null) const SizedBox(height: 12),
      if (secondary != null) _Button(secondary!),
    ]);
  }
}

/// Qualquer botão do modal: passa pela peça `button`.
class _Button extends StatelessWidget {
  final UpdateAction action;
  const _Button(this.action);

  @override
  Widget build(BuildContext context) => updateComponentsOf(context)
      .button
      .apply(context, action, _DefaultButton(action));
}

class _DefaultButton extends StatelessWidget {
  final UpdateAction action;
  const _DefaultButton(this.action);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (action.loading) ...[
        SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: s.accent)),
        const SizedBox(width: 10),
      ],
      Flexible(child: Text(action.label, textAlign: TextAlign.center)),
    ]);
    final size = Size.fromHeight(s.buttonHeight);
    final border = s.secondaryBorder;
    return action.primary
        ? FilledButton(
            onPressed: action.onTap,
            style: FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: s.accent,
              foregroundColor: s.onAccent,
              textStyle: s.buttonTextStyle,
            ),
            child: child)
        : OutlinedButton(
            onPressed: action.onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              foregroundColor: s.accent,
              textStyle: s.buttonTextStyle,
              side: border == null ? null : BorderSide(color: border),
            ),
            child: child);
  }
}

/// Qualquer linha com ícone: passa pela peça `line`.
class _Line extends StatelessWidget {
  final UpdateLineView line;
  const _Line(this.line);

  @override
  Widget build(BuildContext context) =>
      updateComponentsOf(context).line.apply(context, line, _DefaultLine(line));
}

class _DefaultLine extends StatelessWidget {
  final UpdateLineView line;
  const _DefaultLine(this.line);

  @override
  Widget build(BuildContext context) {
    final s = updateStyleOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(s.icons.of(line.icon), size: 20, color: s.tone(line.tone)),
        const SizedBox(width: 10),
        Expanded(child: Text(line.text, style: s.bodyStyle)),
      ]),
    );
  }
}
