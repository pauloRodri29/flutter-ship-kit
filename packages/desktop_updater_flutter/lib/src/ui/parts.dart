// Uso interno dos widgets padrão (não exportado).
import 'package:flutter/widgets.dart';

import 'scope.dart';

/// Estilo resolvido do scope.
ResolvedUpdateStyle updateStyleOf(BuildContext context) =>
    UpdateScope.of(context).style.resolve(context);

/// Peças do scope.
UpdateComponents updateComponentsOf(BuildContext context) =>
    UpdateScope.of(context).components;

extension UpdatePartApply<T> on UpdatePartBuilder<T>? {
  /// A peça do projeto, se houver; senão o [fallback] (o padrão).
  Widget apply(BuildContext context, T data, Widget fallback) {
    final part = this;
    return part == null ? fallback : part(context, data, fallback);
  }
}
