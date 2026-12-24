/// `ship.yaml`: a configuração do projeto (fonte única para o CLI, os
/// arquivos gerados e o pipeline). Referência completa: docs/03-ship-yaml.md.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'version.dart';

/// Forma de uma versão publicada do kit em `kit.ref`.
final kitReleaseRef = RegExp(r'^v\d+\.\d+\.\d+$');

const configFileName = 'ship.yaml';
const configFormat = 1;

const stateManagers = {'mobx', 'getx', 'bloc', 'provider', 'none'};

/// Nível de personalização da interface (docs/13-interface-personalizada.md).
const updaterUiModes = {'default', 'components', 'custom'};

/// Idiomas do Inno Setup (arquivo `compiler:Languages\<x>.isl`; `english` é
/// o `Default.isl`).
const installerLanguages = {
  'brazilianportuguese',
  'english',
  'portuguese',
  'spanish',
};

class ShipConfigException implements Exception {
  final List<String> errors;
  const ShipConfigException(this.errors);
  @override
  String toString() =>
      '$configFileName inválido:\n${errors.map((e) => '  - $e').join('\n')}';
}

class ShipConfig {
  // app
  final String appName;
  final String appId;
  final String binary;
  final String publisher;
  final String dataFolder;
  // windows
  final String installerGuid;
  final String mutex;
  final String language;
  // release
  final String flutterVersion;
  final String channel;
  final List<String> architectures;
  final String notesDir;

  /// Quantas versões anteriores vão no `history` do manifesto (0 desliga).
  final int notesHistory;
  final String publicKeys;
  final List<String> dartPackages;
  final String firebaseRtdbPath;
  // android

  /// O `.apk` entra na release (mesma tag e mesmo manifesto do Windows) e o
  /// app Android se atualiza pelo app. Ver docs/18-android.md.
  final bool androidEnabled;
  // updater
  final String state;
  final String updaterDir;
  final String ui;
  // kit
  final String kitGit;
  final String kitRef;

  const ShipConfig({
    required this.appName,
    required this.appId,
    required this.binary,
    required this.publisher,
    required this.dataFolder,
    required this.installerGuid,
    required this.mutex,
    this.language = 'brazilianportuguese',
    required this.flutterVersion,
    this.channel = 'stable',
    this.architectures = const ['x64'],
    this.notesDir = 'release-notes',
    this.notesHistory = 10,
    this.publicKeys = 'assets/update/public_keys.json',
    this.dartPackages = const [],
    this.firebaseRtdbPath = '',
    this.androidEnabled = false,
    this.state = 'none',
    this.updaterDir = 'lib/app_update',
    this.ui = 'default',
    required this.kitGit,
    required this.kitRef,
  });

  /// `kit.ref` é uma versão publicada do kit (tag `vX.Y.Z`). Branch ou
  /// commit são aceitos só para testar (o `doctor` avisa).
  bool get kitRefIsRelease => kitReleaseRef.hasMatch(kitRef);

  /// Nome do instalador gerado para [version].
  String setupName(String version) =>
      '$appName-Setup-$version.exe'.replaceAll(' ', '');

  /// Nome do `.apk` publicado para [version] (com `android.enabled`).
  String apkName(String version) => '$appName-$version.apk'.replaceAll(' ', '');

  /// Lê `ship.yaml` de [root]. Lança [ShipConfigException] com TODOS os
  /// problemas de uma vez.
  static ShipConfig load(String root) {
    final file = File(p.join(root, configFileName));
    if (!file.existsSync()) {
      throw const ShipConfigException(
          ['$configFileName não encontrado: rode "dart run ship:ship init"']);
    }
    return parse(file.readAsStringSync());
  }

  static ShipConfig parse(String source) {
    final Object? doc;
    try {
      doc = loadYaml(source);
    } on YamlException catch (e) {
      throw ShipConfigException(['YAML inválido: ${e.message}']);
    }
    if (doc is! YamlMap) {
      throw const ShipConfigException(['o arquivo precisa ser um mapa YAML']);
    }
    final errors = <String>[];
    final r = _Reader(doc, errors);

    final format = doc['ship'];
    if (format != configFormat) {
      errors.add('"ship: $configFormat" ausente ou diferente (encontrado: '
          '$format). Atualize o kit ou o arquivo.');
    }

    final config = ShipConfig(
      appName: r.str('app.name', RegExp(r'^[^"<>|:*?\\/]{1,60}$'),
          'sem aspas nem < > | : * ? \\ /, até 60 caracteres'),
      appId: r.str('app.id', RegExp(r'^[a-z][a-z0-9_]*(\.[a-z0-9_]+)+$'),
          'formato com pontos, minúsculo (ex.: com.empresa.app)'),
      binary: r.str('app.binary', RegExp(r'^[\w.-]+$'),
          'igual ao BINARY_NAME do windows/CMakeLists.txt'),
      publisher: r.str('app.publisher', RegExp(r'^[^"]{1,80}$'), 'sem aspas'),
      dataFolder: r.str('app.data_folder', RegExp(r'^[\w. -]{1,80}$'),
          'só letras, números, ponto, hífen, espaço'),
      installerGuid: r.str(
          'windows.installer_guid',
          RegExp(
              r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$'),
          'GUID em MAIÚSCULAS, sem chaves'),
      mutex: r.str('windows.mutex', RegExp(r'^[\w.-]{3,80}$'),
          'só letras, números, ponto, hífen'),
      language: r.oneOf('windows.language', installerLanguages,
          fallback: 'brazilianportuguese'),
      flutterVersion: r.str('release.flutter_version',
          RegExp(r'^\d+\.\d+\.\d+$'), 'X.Y.Z (ex.: 3.41.4)'),
      channel: r.str('release.channel', RegExp(r'^[a-z0-9-]{1,30}$'),
          'minúsculo, sem espaço',
          fallback: 'stable'),
      architectures: r.list('release.architectures', {'x64', 'arm64'},
          fallback: const ['x64']),
      notesDir: r.path('release.notes_dir', fallback: 'release-notes'),
      notesHistory: r.integer('release.notes_history',
          min: 0,
          max: 50,
          hint: 'quantas versões anteriores mostrar (0 desliga)',
          fallback: 10),
      publicKeys: r.path('release.public_keys',
          fallback: 'assets/update/public_keys.json'),
      dartPackages: r.paths('release.dart_packages'),
      firebaseRtdbPath: r.str(
          'release.firebase_rtdb_path',
          RegExp(r'^(releases(/[\w-]+)+)?$'),
          'vazio ou começando com releases/ (só lá as regras do Firebase '
              'liberam leitura), ex.: releases/app/stable',
          fallback: ''),
      androidEnabled: r.boolean('android.enabled', fallback: false),
      state: r.oneOf('updater.state', stateManagers, fallback: 'none'),
      updaterDir: r.path('updater.dir', fallback: 'lib/app_update'),
      ui: r.oneOf('updater.ui', updaterUiModes, fallback: 'default'),
      kitGit: r.str('kit.git', RegExp(r'^https://\S+$'),
          'URL https do repositório do kit',
          fallback: kitDefaultGit.isEmpty ? null : kitDefaultGit),
      kitRef: r.str('kit.ref', RegExp(r'^[\w./-]+$'),
          'tag do kit, ex.: v$kitVersion; branch ou commit só para testar',
          fallback: 'v$kitVersion'),
    );
    if (config.architectures.contains('arm64')) {
      errors.add('release.architectures: arm64 ainda não é suportado pelo '
          'pipeline (use [x64]; roda por emulação em ARM)');
    }
    if (errors.isNotEmpty) throw ShipConfigException(errors);
    return config;
  }
}

class _Reader {
  final YamlMap doc;
  final List<String> errors;
  _Reader(this.doc, this.errors);

  Object? _get(String key) {
    Object? node = doc;
    for (final part in key.split('.')) {
      if (node is! YamlMap) return null;
      node = node[part];
    }
    return node;
  }

  String str(String key, RegExp pattern, String hint, {String? fallback}) {
    final v = _get(key);
    if (v == null && fallback != null) return fallback;
    final s = v?.toString() ?? '';
    if (!pattern.hasMatch(s)) {
      errors.add(v == null
          ? '$key: obrigatório ($hint)'
          : '$key: "$s" inválido ($hint)');
    }
    return s;
  }

  String oneOf(String key, Set<String> options, {required String fallback}) {
    final v = _get(key);
    if (v == null) return fallback;
    if (!options.contains('$v')) {
      errors.add('$key: "$v" inválido (use: ${options.join(' | ')})');
    }
    return '$v';
  }

  bool boolean(String key, {required bool fallback}) {
    final v = _get(key);
    if (v == null) return fallback;
    if (v is! bool) {
      errors.add('$key: "$v" inválido (use true ou false)');
      return fallback;
    }
    return v;
  }

  int integer(String key,
      {required int min,
      required int max,
      required String hint,
      required int fallback}) {
    final v = _get(key);
    if (v == null) return fallback;
    if (v is! int || v < min || v > max) {
      errors.add('$key: "$v" inválido (número de $min a $max: $hint)');
      return fallback;
    }
    return v;
  }

  List<String> list(String key, Set<String> options,
      {required List<String> fallback}) {
    final v = _get(key);
    if (v == null) return fallback;
    if (v is! YamlList || v.isEmpty || v.any((e) => !options.contains('$e'))) {
      errors.add('$key: lista com ${options.join(' | ')}');
      return fallback;
    }
    return v.map((e) => '$e').toList();
  }

  String path(String key, {required String fallback}) {
    final v = _get(key);
    if (v == null) return fallback;
    final s = '$v';
    if (!_isSafeRelative(s)) {
      errors.add('$key: "$s" precisa ser caminho relativo dentro do projeto '
          '(com /, sem .. e sem espaço)');
    }
    return s;
  }

  List<String> paths(String key) {
    final v = _get(key);
    if (v == null) return const [];
    if (v is! YamlList) {
      errors.add('$key: precisa ser uma lista');
      return const [];
    }
    final out = <String>[];
    for (final e in v) {
      if (!_isSafeRelative('$e')) {
        errors.add('$key: "$e" precisa ser caminho relativo dentro do projeto');
      }
      out.add('$e');
    }
    return out;
  }

  static bool _isSafeRelative(String s) =>
      RegExp(r'^[\w.-]+(/[\w.-]+)*$').hasMatch(s) &&
      !s.split('/').contains('..');
}
