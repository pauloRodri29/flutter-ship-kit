/// O que dá para descobrir sozinho num projeto Flutter (para `init` e
/// `doctor`).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

class ProjectException implements Exception {
  final String message;
  const ProjectException(this.message);
  @override
  String toString() => message;
}

class ProjectInfo {
  final String root;
  final String name;
  final String? version;
  final int? build;
  final Set<String> dependencies;
  final Set<String> devDependencies;

  /// Todos os pacotes do pubspec.lock (diretos e transitivos).
  final Set<String> lockedPackages;
  final bool hasWindows;
  final String? binaryName;
  final String? gitOwner;
  final String? gitRepo;

  const ProjectInfo({
    required this.root,
    required this.name,
    this.version,
    this.build,
    this.dependencies = const {},
    this.devDependencies = const {},
    this.lockedPackages = const {},
    this.hasWindows = false,
    this.binaryName,
    this.gitOwner,
    this.gitRepo,
  });

  /// Também pega o webview_windows que entra por outro pacote (pubspec.lock).
  bool get usesWebviewWindows =>
      dependencies.contains('webview_windows') ||
      lockedPackages.contains('webview_windows');

  /// Gerência de estado em uso, pela dependência no pubspec. `null` se não
  /// achou nenhuma conhecida (ou achou mais de uma).
  String? get stateGuess {
    final found = <String>{
      if (dependencies.contains('mobx') ||
          dependencies.contains('flutter_mobx'))
        'mobx',
      if (dependencies.contains('get')) 'getx',
      if (dependencies.contains('flutter_bloc') ||
          dependencies.contains('bloc'))
        'bloc',
      if (dependencies.contains('provider')) 'provider',
    };
    return found.length == 1 ? found.single : null;
  }

  /// Nome amigável a partir do nome do pacote (`meu_app` → `MeuApp`).
  String get displayNameGuess => name
      .split('_')
      .where((s) => s.isNotEmpty)
      .map((s) => s[0].toUpperCase() + s.substring(1))
      .join();

  static ProjectInfo detect(String root) {
    final pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) {
      throw ProjectException('pubspec.yaml não encontrado em $root: rode na '
          'raiz do projeto Flutter');
    }
    final doc = loadYaml(pubspec.readAsStringSync());
    if (doc is! YamlMap || doc['name'] is! String) {
      throw const ProjectException('pubspec.yaml sem "name"');
    }
    final deps = doc['dependencies'];
    if (deps is! YamlMap || !deps.containsKey('flutter')) {
      throw const ProjectException('não é um projeto Flutter (falta a '
          'dependência flutter no pubspec.yaml)');
    }
    final devDeps = doc['dev_dependencies'];

    String? version;
    int? build;
    final rawVersion = doc['version'];
    if (rawVersion != null) {
      final m =
          RegExp(r'^(\d+\.\d+\.\d+)(?:\+(\d+))?$').firstMatch('$rawVersion');
      if (m != null) {
        version = m[1];
        build = m[2] == null ? null : int.parse(m[2]!);
      }
    }

    final cmake = File(p.join(root, 'windows', 'CMakeLists.txt'));
    String? binary;
    if (cmake.existsSync()) {
      binary = RegExp(r'set\(BINARY_NAME\s+"([^"]+)"\)')
          .firstMatch(cmake.readAsStringSync())?[1];
    }

    final locked = <String>{};
    final lock = File(p.join(root, 'pubspec.lock'));
    if (lock.existsSync()) {
      try {
        final packages = loadYaml(lock.readAsStringSync())['packages'];
        if (packages is YamlMap) locked.addAll(packages.keys.map((k) => '$k'));
      } on YamlException {
        // lock inválido: fica só com as dependências diretas
      }
    }

    final (owner, repo) = _gitRemote(root);
    return ProjectInfo(
      root: root,
      name: doc['name'] as String,
      version: version,
      build: build,
      dependencies: {...deps.keys.map((k) => '$k')},
      devDependencies: {
        if (devDeps is YamlMap) ...devDeps.keys.map((k) => '$k')
      },
      lockedPackages: locked,
      hasWindows: cmake.existsSync(),
      binaryName: binary,
      gitOwner: owner,
      gitRepo: repo,
    );
  }

  static (String?, String?) _gitRemote(String root) {
    try {
      final r = Process.runSync('git', ['remote', 'get-url', 'origin'],
          workingDirectory: root);
      if (r.exitCode != 0) return (null, null);
      return parseGitHubRemote('${r.stdout}'.trim());
    } on ProcessException {
      return (null, null);
    }
  }
}

/// `https://github.com/dono/repo(.git)` ou `git@github.com:dono/repo(.git)`.
(String?, String?) parseGitHubRemote(String url) {
  final m = RegExp(r'github\.com[:/]([\w.-]+)/([\w.-]+?)(?:\.git)?/?$')
      .firstMatch(url);
  return m == null ? (null, null) : (m[1], m[2]);
}

/// Um pacote como o `pubspec.lock` o registra.
class LockedPackage {
  /// `git`, `path`, `hosted`...
  final String source;

  /// Só para `git`: o `ref` pedido (ex.: `v0.3.0`) e o commit resolvido
  /// (`resolved-ref`, SHA de 40 caracteres).
  final String? ref;
  final String? commit;

  const LockedPackage({required this.source, this.ref, this.commit});
}

/// [name] no `pubspec.lock` de [root], ou `null` se não há lock, ele é
/// ilegível ou não tem o pacote.
LockedPackage? lockedPackage(String root, String name) {
  final lock = File(p.join(root, 'pubspec.lock'));
  if (!lock.existsSync()) return null;
  try {
    final entry = loadYaml(lock.readAsStringSync())['packages']?[name];
    if (entry is! YamlMap) return null;
    final description = entry['description'];
    String? field(String key) =>
        description is YamlMap ? description[key]?.toString() : null;
    return LockedPackage(
      source: '${entry['source']}',
      ref: field('ref'),
      commit: field('resolved-ref'),
    );
  } on YamlException {
    return null;
  }
}
