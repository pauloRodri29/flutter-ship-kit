import 'package:flutter/material.dart';

import '../controller.dart';
import '../texts.dart';
import 'components.dart';
import 'style.dart';
import 'views.dart';

export 'components.dart';
export 'style.dart';

/// Desenha o modal inteiro (nível 3 do doc 13). Devolve só o conteúdo: a
/// barreira escura atrás é do kit, e a posição na tela é sua (ex.: `Center`).
typedef UpdateModalBuilder = Widget Function(
    BuildContext context, UpdateModalView view);

/// Desenha o "Novidades" inteiro (nível 3). Mesmas regras do
/// [UpdateModalBuilder].
typedef WhatsNewBuilder = Widget Function(
    BuildContext context, WhatsNewView view);

/// Desenha o rodapé inteiro (nível 3). [showVersion] vem do `UpdateFooter`.
typedef UpdateFooterBuilder = Widget Function(
    BuildContext context, UpdateFooterView view,
    {required bool showVersion});

/// Entrega controlador, textos, estilo, peças e builders para o modal e o
/// rodapé. O [UpdateOverlay] já cria um: normalmente você não usa este
/// direto.
class UpdateScope extends InheritedWidget {
  final UpdateController controller;
  final UpdateTexts texts;
  final UpdateStyle style;
  final UpdateComponents components;
  final UpdateModalBuilder? modalBuilder;
  final WhatsNewBuilder? whatsNewBuilder;
  final UpdateFooterBuilder? footerBuilder;

  const UpdateScope({
    super.key,
    required this.controller,
    required this.texts,
    this.style = const UpdateStyle(),
    this.components = const UpdateComponents(),
    this.modalBuilder,
    this.whatsNewBuilder,
    this.footerBuilder,
    required super.child,
  });

  static UpdateScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>();

  static UpdateScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null,
        'UpdateScope não encontrado: coloque o UpdateOverlay no MaterialApp.builder');
    return scope!;
  }

  @override
  bool updateShouldNotify(UpdateScope old) =>
      controller != old.controller ||
      texts != old.texts ||
      style != old.style ||
      components != old.components ||
      modalBuilder != old.modalBuilder ||
      whatsNewBuilder != old.whatsNewBuilder ||
      footerBuilder != old.footerBuilder;
}
