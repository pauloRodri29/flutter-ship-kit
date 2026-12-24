/// O `release.yml` do projeto chama o workflow do kit **preso ao commit** do
/// `ship` registrado no `pubspec.lock` (docs/14-biblioteca-e-geracao.md,
/// seção 4): o pipeline roda exatamente o kit que o projeto testou.
///
/// ```yaml
/// uses: dono/flutter-ship-kit/.github/workflows/windows-release.yml@<sha> # v0.3.0
/// ```
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'project.dart';

const releaseWorkflowPath = '.github/workflows/release.yml';

final _commitSha = RegExp(r'^[0-9a-f]{40}$');

/// [value] é um SHA de commit completo (40 caracteres hexadecimais).
bool isCommitSha(String? value) => value != null && _commitSha.hasMatch(value);

/// Como o `release.yml` chama o kit: `@<sha> # <ref>` ou, no formato antigo,
/// `@<tag>`.
class WorkflowPin {
  /// O que vem depois do `@` (SHA, tag ou branch).
  final String target;

  /// O comentário depois do `#` (a tag), se houver.
  final String? comment;

  const WorkflowPin(this.target, this.comment);

  bool get isCommit => isCommitSha(target);
}

/// Lê de [releaseYml] a chamada ao workflow do kit, ou `null` se não há.
WorkflowPin? workflowPinOf(String releaseYml) {
  final m =
      RegExp(r'(?:windows|app)-release\.yml@([\w./-]+)(?:[ \t]+#[ \t]*(\S+))?')
          .firstMatch(releaseYml);
  return m == null ? null : WorkflowPin(m[1]!, m[2]);
}

/// O `release.yml` de [root] já existente, se houver.
WorkflowPin? currentWorkflowPin(String root) {
  final file = File(p.join(root, releaseWorkflowPath));
  return file.existsSync() ? workflowPinOf(file.readAsStringSync()) : null;
}

enum PinLevel { ok, warning, error }

/// Resultado de conferir o `release.yml` contra o `pubspec.lock`.
class PinCheck {
  final PinLevel level;
  final String message;
  final String? fix;
  const PinCheck(this.level, this.message, [this.fix]);
}

const _addRelease = 'dart run ship:ship add release';

/// Confere se o `release.yml` de [root] chama o kit no commit do `ship` do
/// `pubspec.lock`. Usado pelo `doctor` e pelo `ci-check`.
PinCheck checkWorkflowPin(String root) {
  final file = File(p.join(root, releaseWorkflowPath));
  if (!file.existsSync()) {
    return const PinCheck(
        PinLevel.error, '$releaseWorkflowPath não existe', _addRelease);
  }
  final pin = workflowPinOf(file.readAsStringSync());
  if (pin == null) {
    return const PinCheck(PinLevel.error,
        '$releaseWorkflowPath não chama o workflow do kit', _addRelease);
  }
  final locked = lockedPackage(root, 'ship');
  if (locked == null) {
    return const PinCheck(
        PinLevel.error,
        'pubspec.lock sem o ship: não dá para saber em que commit o kit está',
        'flutter pub get e depois $_addRelease');
  }
  if (locked.source == 'path') {
    return const PinCheck(
        PinLevel.warning,
        'ship por path (dependency_overrides): o workflow continua no commit '
            'anterior do kit',
        'remova o override do kit antes da release, flutter pub get e '
            '$_addRelease');
  }
  if (locked.source != 'git' || !isCommitSha(locked.commit)) {
    return PinCheck(
        PinLevel.error,
        'o ship do pubspec.lock não vem do git do kit (source: '
            '${locked.source})',
        'ship add release (dev_dependency por git) e flutter pub get');
  }
  if (!pin.isCommit) {
    return PinCheck(
        PinLevel.error,
        '$releaseWorkflowPath chama o kit por "@${pin.target}" (formato '
        'antigo): o pipeline pode rodar outro kit que o do pubspec.lock',
        _addRelease);
  }
  if (pin.target != locked.commit) {
    return PinCheck(
        PinLevel.error,
        '$releaseWorkflowPath chama o kit no commit ${_short(pin.target)}, '
        'mas o pubspec.lock está em ${_short(locked.commit!)}'
        '${locked.ref == null ? '' : ' (${locked.ref})'}',
        _addRelease);
  }
  return PinCheck(
      PinLevel.ok,
      'workflow preso ao commit do kit do pubspec.lock '
      '(${_short(pin.target)}${pin.comment == null ? '' : ', ${pin.comment}'})');
}

String _short(String sha) => sha.length > 7 ? sha.substring(0, 7) : sha;
