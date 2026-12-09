import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'scope.dart';
import 'views.dart';

/// Monta uma peça da interface. Recebe os dados da peça e o widget padrão
/// já montado ([fallback]): dá para substituir (ignorar o `fallback`) ou
/// embrulhar (ex.: `Tooltip(message: '...', child: fallback)`).
typedef UpdatePartBuilder<T> = Widget Function(
    BuildContext context, T data, Widget fallback);

/// Peças substituíveis (nível 2 do doc 13). Cada uma é opcional: sem ela,
/// vale o widget padrão. A lógica continua no kit: a peça recebe os dados
/// prontos (texto, habilitado, carregando...).
///
/// ```dart
/// final appUpdateComponents = UpdateComponents(
///   button: (context, action, _) => MeuBotao(
///     texto: action.label,
///     carregando: action.loading,
///     aoTocar: action.onTap, // null = desabilitado
///     destaque: action.primary,
///   ),
/// );
/// ```
@immutable
class UpdateComponents {
  // --- rodapé ---
  /// "Versão X".
  final UpdatePartBuilder<String>? footerVersion;

  /// Botão "Atualização disponível" (use [UpdatePulse] para manter o pulso).
  final UpdatePartBuilder<UpdateFooterAvailable>? footerUpdateButton;

  /// "Verificar atualização" e o resultado.
  final UpdatePartBuilder<UpdateFooterManualCheck>? footerManualCheck;

  // --- modal e "Novidades" ---
  /// Moldura (cartão) do modal e do "Novidades". A barreira escura atrás
  /// continua com o kit.
  final UpdatePartBuilder<UpdateFrameData>? frame;

  /// Título e subtítulo do modal.
  final UpdatePartBuilder<UpdateModalView>? header;

  /// Versão atual e nova.
  final UpdatePartBuilder<(UpdateVersionView, UpdateVersionView)>? versions;
  final UpdatePartBuilder<UpdateReleaseNotesView>? releaseNotes;
  final UpdatePartBuilder<UpdateStatusView>? status;

  /// "Antes de atualizar" inteiro.
  final UpdatePartBuilder<UpdateChecklistView>? checklist;

  /// Um critério do checklist (linha + correção).
  final UpdatePartBuilder<UpdateCriterionView>? criterion;

  /// Caixa "Estou ciente".
  final UpdatePartBuilder<UpdateAcknowledgeView>? acknowledge;
  final UpdatePartBuilder<String>? countdown;
  final UpdatePartBuilder<String>? restartNotice;

  /// Os botões do modal (principal, secundário), já decididos.
  final UpdatePartBuilder<(UpdateAction?, UpdateAction?)>? actions;

  /// Qualquer botão: Baixar, Atualizar, Depois, Tentar de novo, Entendi e a
  /// correção dos critérios.
  final UpdatePartBuilder<UpdateAction>? button;

  /// Qualquer linha com ícone: avisos, critérios, motivos, status, notas do
  /// "Novidades".
  final UpdatePartBuilder<UpdateLineView>? line;

  /// Ícone, título e subtítulo do "Novidades".
  final UpdatePartBuilder<WhatsNewView>? whatsNewHeader;

  const UpdateComponents({
    this.footerVersion,
    this.footerUpdateButton,
    this.footerManualCheck,
    this.frame,
    this.header,
    this.versions,
    this.releaseNotes,
    this.status,
    this.checklist,
    this.criterion,
    this.acknowledge,
    this.countdown,
    this.restartNotice,
    this.actions,
    this.button,
    this.line,
    this.whatsNewHeader,
  });

  List<Object?> get _props => [
        footerVersion,
        footerUpdateButton,
        footerManualCheck,
        frame,
        header,
        versions,
        releaseNotes,
        status,
        checklist,
        criterion,
        acknowledge,
        countdown,
        restartNotice,
        actions,
        button,
        line,
        whatsNewHeader,
      ];

  @override
  bool operator ==(Object other) =>
      other is UpdateComponents && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}

/// Dados da peça [UpdateComponents.frame].
@immutable
class UpdateFrameData {
  /// Os blocos já montados (cabeçalho, versões, status, botões...).
  final List<Widget> children;

  /// `true` no "Novidades", `false` no modal de atualização.
  final bool isWhatsNew;

  const UpdateFrameData({required this.children, required this.isWhatsNew});
}

/// O pulso do botão "Atualização disponível" (escala e brilho), para quem
/// monta o próprio botão e quer manter o efeito. Lê `pulseDuration` e
/// `pulseScale` do estilo.
///
/// ```dart
/// footerUpdateButton: (context, data, _) => UpdatePulse(
///   active: data.pulsing,
///   child: MeuBotao(texto: data.label, aoTocar: data.onTap),
/// ),
/// ```
class UpdatePulse extends StatefulWidget {
  /// Pulsa enquanto `true`; parado (tamanho normal, sem brilho) com `false`.
  final bool active;
  final Widget child;

  /// Cor do brilho. `null` = `accent`.
  final Color? glow;

  /// Forma do brilho. `null` = `footerButtonRadius`.
  final BorderRadius? borderRadius;

  const UpdatePulse({
    super.key,
    required this.active,
    required this.child,
    this.glow,
    this.borderRadius,
  });

  @override
  State<UpdatePulse> createState() => _UpdatePulseState();
}

class _UpdatePulseState extends State<UpdatePulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A duração vem do estilo (UpdateScope), que pode mudar.
    final duration = _resolved(context).pulseDuration;
    if (_pulse.duration != duration) {
      _pulse.duration = duration;
      _apply();
    }
  }

  @override
  void didUpdateWidget(covariant UpdatePulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _apply();
  }

  void _apply() {
    if (widget.active) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _resolved(context);
    final glow = widget.glow ?? s.accent;
    final radius =
        widget.borderRadius ?? BorderRadius.circular(s.footerButtonRadius);
    return AnimatedBuilder(
      animation: _pulse,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return Transform.scale(
          scale: 1 + s.pulseScale * t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: 0.45 * t),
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
}

ResolvedUpdateStyle _resolved(BuildContext context) {
  // Sem scope (ex.: um teste do botão sozinho): estilo padrão.
  final style = UpdateScope.maybeOf(context)?.style ?? const UpdateStyle();
  return style.resolve(context);
}
