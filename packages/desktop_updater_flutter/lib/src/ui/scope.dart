import 'package:flutter/material.dart';

import '../controller.dart';
import '../texts.dart';
import 'components.dart';
import 'style.dart';

export 'components.dart';
export 'style.dart';

/// Entrega controlador, textos, estilo e peças para o modal e o rodapé. O
/// [UpdateOverlay] já cria um: normalmente você não usa este direto.
class UpdateScope extends InheritedWidget {
  final UpdateController controller;
  final UpdateTexts texts;
  final UpdateStyle style;
  final UpdateComponents components;

  const UpdateScope({
    super.key,
    required this.controller,
    required this.texts,
    this.style = const UpdateStyle(),
    this.components = const UpdateComponents(),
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
      components != old.components;
}
