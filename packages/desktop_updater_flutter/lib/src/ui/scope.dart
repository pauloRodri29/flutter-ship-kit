import 'package:flutter/material.dart';

import '../controller.dart';
import '../texts.dart';

/// Cores e formas da interface. Sem valor, segue o `ColorScheme` do app.
class UpdateStyle {
  final Color? accent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color barrier;
  final double radius;
  final double maxWidth;

  const UpdateStyle({
    this.accent,
    this.success = const Color(0xFF2E7D32),
    this.warning = const Color(0xFFEF6C00),
    this.danger = const Color(0xFFC62828),
    this.barrier = const Color(0x99000000),
    this.radius = 16,
    this.maxWidth = 640,
  });

  Color accentOf(BuildContext context) =>
      accent ?? Theme.of(context).colorScheme.primary;
}

/// Entrega controlador, textos e estilo para o modal e o rodapé. O
/// [UpdateOverlay] já cria um: normalmente você não usa este direto.
class UpdateScope extends InheritedWidget {
  final UpdateController controller;
  final UpdateTexts texts;
  final UpdateStyle style;

  const UpdateScope({
    super.key,
    required this.controller,
    required this.texts,
    this.style = const UpdateStyle(),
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
      controller != old.controller || texts != old.texts || style != old.style;
}
