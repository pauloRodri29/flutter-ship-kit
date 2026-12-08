/// Mudanças pontuais em arquivos do projeto que não são do kit (pubspec,
/// main.cpp, CMakeLists, .gitignore). Cada uma é idempotente: detecta se já
/// foi aplicada e preserva as quebras de linha do arquivo.
library;

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import 'templates/render.dart';
import 'templates/windows.dart';

/// Resultado de um patch: o texto novo (igual ao antigo se nada mudou) e uma
/// mensagem quando há algo para o usuário resolver à mão.
class Patch {
  final String text;
  final bool changed;
  final String? warning;
  const Patch(this.text, {this.changed = false, this.warning});
}

bool _isCrlf(String s) => s.contains('\r\n');
String _toLf(String s) => s.replaceAll('\r\n', '\n');
String _restore(String original, String lf) =>
    _isCrlf(original) ? crlf(lf) : lf;

/// Garante `name: value` em `dependencies`/`dev_dependencies`. Se já existe,
/// só troca quando [replace] (ex.: atualizar o ref do kit).
Patch ensureDependency(
    String pubspec, String section, String name, Object value,
    {bool replace = false}) {
  final lf = _toLf(pubspec);
  final doc = loadYaml(lf);
  final current = doc is YamlMap ? doc[section] : null;
  final exists = current is YamlMap && current.containsKey(name);
  if (exists && (!replace || _same(current[name], value))) {
    return Patch(pubspec);
  }
  final editor = YamlEditor(lf);
  if (current is! YamlMap) {
    editor.update([section], {name: value});
  } else {
    editor.update([section, name], value);
  }
  return Patch(_restore(pubspec, editor.toString()), changed: true);
}

bool _same(Object? yaml, Object value) =>
    _plain(yaml).toString() == _plain(value).toString();

Object? _plain(Object? v) => switch (v) {
      Map m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
      List l => l.map(_plain).toList(),
      _ => v,
    };

/// Garante [asset] em `flutter.assets`.
Patch ensureAsset(String pubspec, String asset) {
  final lf = _toLf(pubspec);
  final doc = loadYaml(lf) as YamlMap;
  final flutter = doc['flutter'];
  final assets = flutter is YamlMap ? flutter['assets'] : null;
  if (assets is YamlList && assets.contains(asset)) return Patch(pubspec);
  // Pasta declarada (ex.: assets/update/) também cobre o arquivo.
  final dir = asset.substring(0, asset.lastIndexOf('/') + 1);
  if (assets is YamlList && dir.isNotEmpty && assets.contains(dir)) {
    return Patch(pubspec);
  }
  final editor = YamlEditor(lf);
  if (flutter is! YamlMap) {
    editor.update([
      'flutter'
    ], {
      'uses-material-design': true,
      'assets': [asset],
    });
  } else if (assets is! YamlList) {
    editor.update(['flutter', 'assets'], [asset]);
  } else {
    editor.appendToList(['flutter', 'assets'], asset);
  }
  return Patch(_restore(pubspec, editor.toString()), changed: true);
}

/// Troca `version:` do pubspec.
Patch setVersion(String pubspec, String version, int build) {
  final lf = _toLf(pubspec);
  final editor = YamlEditor(lf)..update(['version'], '$version+$build');
  return Patch(_restore(pubspec, editor.toString()), changed: true);
}

/// Instância única no `windows/runner/main.cpp` (o instalador depende dela).
Patch patchMainCpp(String source, String mutex) {
  final lf = _toLf(source);
  if (lf.contains('kSingleInstanceMutex')) {
    final ok = lf.contains('kSingleInstanceMutex[] = L"$mutex"');
    return Patch(source,
        warning: ok
            ? null
            : 'windows/runner/main.cpp já tem kSingleInstanceMutex com outro '
                'nome. Deixe igual a windows.mutex do ship.yaml ("$mutex"), '
                'senão o instalador não detecta o app aberto.');
  }
  final entry = lf.indexOf('int APIENTRY wWinMain(');
  final brace = entry < 0 ? -1 : lf.indexOf('{', entry);
  if (brace < 0) {
    return Patch(source,
        warning: 'não achei o wWinMain em windows/runner/main.cpp: adicione o '
            'mutex de instância única à mão (docs/08-referencia-arquivos.md)');
  }
  final title = RegExp(r'window\.Create\(L"([^"]*)"').firstMatch(lf)?[1] ?? '';
  final values = {'mutex': mutex, 'window_title': title};
  final patched = lf.substring(0, entry) +
      render(mainCppDeclarations, values) +
      lf.substring(entry, brace + 1) +
      mainCppGuard +
      lf.substring(brace + 1);
  return Patch(_restore(source, patched), changed: true);
}

/// Define do coroutine no `windows/CMakeLists.txt` (só com webview_windows).
Patch patchCmake(String source) {
  final lf = _toLf(source);
  if (lf.contains('_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS')) {
    return Patch(source);
  }
  const anchor = 'add_definitions(-DUNICODE -D_UNICODE)';
  final at = lf.indexOf(anchor);
  if (at < 0) {
    return Patch(source,
        warning: 'não achei "$anchor" no windows/CMakeLists.txt: adicione à '
            'mão add_definitions(-D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)');
  }
  final end = at + anchor.length;
  final patched =
      lf.substring(0, end) + cmakeCoroutineDefine + lf.substring(end);
  return Patch(_restore(source, patched), changed: true);
}

const gitignoreEntries = {
  '/dist/': 'instaladores e manifesto gerados localmente',
  '/chave-assinatura*.txt': 'cópia local da chave privada (ship keygen)',
  '*.bak': 'cópias feitas pelo ship --force',
};

/// Garante as entradas de [gitignoreEntries].
Patch patchGitignore(String source) {
  final lines = _toLf(source).split('\n').map((l) => l.trim()).toSet();
  final missing = gitignoreEntries.entries.where((e) => !lines.contains(e.key));
  if (missing.isEmpty) return Patch(source);
  final buffer = StringBuffer(_toLf(source));
  if (buffer.isNotEmpty && !buffer.toString().endsWith('\n')) buffer.writeln();
  buffer.writeln('\n# flutter-ship-kit');
  for (final e in missing) {
    buffer
      ..writeln('# ${e.value}')
      ..writeln(e.key);
  }
  return Patch(_restore(source, buffer.toString()), changed: true);
}
