/// Modelos com marcadores `@@nome@@` (não `{{ }}`: conflita com o GitHub
/// Actions `${{ }}` e com o `{{GUID}` do Inno Setup).
library;

final _marker = RegExp(r'@@(\w+)@@');

/// Troca cada `@@nome@@` por [values]. Marcador sem valor é erro (nunca sai
/// arquivo pela metade).
String render(String template, Map<String, String> values) {
  final missing = <String>{};
  final out = template.replaceAllMapped(_marker, (m) {
    final v = values[m[1]];
    if (v == null) missing.add(m[1]!);
    return v ?? m[0]!;
  });
  if (missing.isNotEmpty) {
    throw StateError('modelo sem valor para: ${missing.join(', ')}');
  }
  return out;
}

/// Quebras de linha do Windows (arquivos .iss, .ps1, .cpp).
String crlf(String s) => s.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
