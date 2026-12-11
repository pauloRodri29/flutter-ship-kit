import 'dart:convert';

import 'package:pub_semver/pub_semver.dart';

/// Versão do formato do `version.json` que este pacote entende.
///
/// Mudar o schema faz TODOS os apps antigos recusarem o manifesto: só suba
/// quando um campo existente mudar de sentido. Campo novo não precisa.
const int supportedManifestSchema = 1;

enum UpdateUrgency { normal, urgent, critical }

enum WarningLevel {
  info('info'),
  actionRequired('action_required'),

  /// Exige confirmação do operador ("Estou ciente") antes de instalar.
  check('check');

  final String wire;
  const WarningLevel(this.wire);
}

class ReleaseWarning {
  final WarningLevel level;
  final String text;
  const ReleaseWarning(this.level, this.text);
}

/// Uma versão anterior publicada no canal (campo opcional `history` do
/// manifesto). Serve só para MOSTRAR o que mudou nas versões que o usuário
/// pulou: o que se baixa e instala é sempre a versão do manifesto.
class ReleaseHistoryEntry {
  final Version version;
  final UpdateUrgency urgency;
  final List<String> notes;
  final List<ReleaseWarning> warnings;

  const ReleaseHistoryEntry({
    required this.version,
    required this.urgency,
    required this.notes,
    this.warnings = const [],
  });
}

class InstallerAsset {
  final Uri url;
  final int size;

  /// SHA-256 em hexadecimal minúsculo.
  final String sha256;

  const InstallerAsset({
    required this.url,
    required this.size,
    required this.sha256,
  });
}

class ManifestFormatException implements Exception {
  final String message;
  const ManifestFormatException(this.message);
  @override
  String toString() => 'ManifestFormatException: $message';
}

/// O `version.json` publicado pelo pipeline (`ship manifest`).
///
/// Só faça o parse DEPOIS de verificar a assinatura sobre os bytes exatos.
/// Campos desconhecidos são ignorados (versões novas do pipeline podem
/// acrescentar campos sem quebrar apps antigos).
class UpdateManifest {
  final int schema;
  final String appId;
  final String channel;
  final Version version;
  final int build;
  final UpdateUrgency urgency;

  /// Release `normal`: abre o modal sozinho (no próximo momento seguro).
  /// Campo opcional (padrão false); `urgent`/`critical` já abrem sempre.
  final bool autoOpen;
  final Version? minSupportedVersion;
  final DateTime publishedAt;

  /// Arquitetura (`x64`, `arm64`) → instalador.
  final Map<String, InstallerAsset> installers;
  final List<String> notes;
  final List<ReleaseWarning> warnings;

  /// Versões anteriores do canal, da mais nova para a mais antiga (só
  /// exibição). Vazio em manifestos sem o campo `history`.
  final List<ReleaseHistoryEntry> history;

  const UpdateManifest({
    required this.schema,
    required this.appId,
    required this.channel,
    required this.version,
    required this.build,
    required this.urgency,
    this.autoOpen = false,
    required this.minSupportedVersion,
    required this.publishedAt,
    required this.installers,
    required this.notes,
    required this.warnings,
    this.history = const [],
  });

  bool get requiresAcknowledgement =>
      warnings.any((w) => w.level == WarningLevel.check);

  factory UpdateManifest.parse(List<int> bytes) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException catch (e) {
      throw ManifestFormatException('JSON inválido: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ManifestFormatException('a raiz precisa ser um objeto');
    }
    final m = decoded;

    final schema = _req<int>(m, 'schema');
    if (schema != supportedManifestSchema) {
      throw ManifestFormatException(
          'schema $schema não suportado (esperado $supportedManifestSchema)');
    }

    final urgencyName = _req<String>(m, 'urgency');
    final urgency =
        UpdateUrgency.values.where((u) => u.name == urgencyName).firstOrNull;
    if (urgency == null) {
      throw ManifestFormatException('urgency desconhecida: $urgencyName');
    }

    final autoOpen = m['auto_open'] ?? false;
    if (autoOpen is! bool) {
      throw const ManifestFormatException('auto_open inválido');
    }

    final build = _req<int>(m, 'build');
    if (build < 0) throw const ManifestFormatException('build negativo');

    final minRaw = m['min_supported_version'];
    if (minRaw != null && minRaw is! String) {
      throw const ManifestFormatException('min_supported_version inválido');
    }

    final publishedAt = DateTime.tryParse(_req<String>(m, 'published_at'));
    if (publishedAt == null) {
      throw const ManifestFormatException('published_at inválido');
    }

    final rawInstallers = _req<Map<String, dynamic>>(m, 'installers');
    if (rawInstallers.isEmpty) {
      throw const ManifestFormatException('nenhum instalador');
    }
    final installers = <String, InstallerAsset>{};
    for (final MapEntry(key: arch, value: raw) in rawInstallers.entries) {
      if (raw is! Map<String, dynamic>) {
        throw ManifestFormatException('instalador $arch inválido');
      }
      final url = Uri.tryParse(_req<String>(raw, 'url'));
      final size = _req<int>(raw, 'size');
      final sha = _req<String>(raw, 'sha256');
      if (url == null || !url.isAbsolute) {
        throw ManifestFormatException('$arch: url inválida');
      }
      if (size <= 0) throw ManifestFormatException('$arch: size inválido');
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
        throw ManifestFormatException('$arch: sha256 inválido');
      }
      installers[arch] = InstallerAsset(url: url, size: size, sha256: sha);
    }

    final notes = _req<List<dynamic>>(m, 'notes');
    if (notes.any((n) => n is! String)) {
      throw const ManifestFormatException('notes precisa ser lista de textos');
    }

    final warnings = _warnings(m['warnings'], strict: true)!;
    final history = _history(m['history']);

    return UpdateManifest(
      schema: schema,
      appId: _req<String>(m, 'app_id'),
      channel: _req<String>(m, 'channel'),
      version: _version(_req<String>(m, 'version'), 'version'),
      build: build,
      urgency: urgency,
      autoOpen: autoOpen,
      minSupportedVersion: minRaw == null
          ? null
          : _version(minRaw as String, 'min_supported_version'),
      publishedAt: publishedAt.toUtc(),
      installers: installers,
      notes: notes.cast<String>(),
      warnings: warnings,
      history: history,
    );
  }

  /// `strict`: aviso inválido recusa o manifesto. Sem `strict` (histórico),
  /// devolve `null` e a entrada é ignorada.
  static List<ReleaseWarning>? _warnings(Object? raw, {required bool strict}) {
    if (raw != null && raw is! List) {
      if (strict) throw const ManifestFormatException('warnings inválido');
      return null;
    }
    final out = <ReleaseWarning>[];
    for (final w in (raw as List<dynamic>?) ?? const []) {
      final level = w is Map
          ? WarningLevel.values.where((l) => l.wire == w['level']).firstOrNull
          : null;
      if (level == null || w['text'] is! String) {
        if (strict) throw ManifestFormatException('aviso inválido: $w');
        return null;
      }
      out.add(ReleaseWarning(level, w['text'] as String));
    }
    return out;
  }

  /// O histórico é só exibição: entrada inválida é ignorada em vez de
  /// recusar o manifesto (não deixa de atualizar por causa de uma nota).
  static List<ReleaseHistoryEntry> _history(Object? raw) {
    if (raw is! List) return const [];
    final out = <ReleaseHistoryEntry>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final version = _tryVersion(e['version']);
      final urgency =
          UpdateUrgency.values.where((u) => u.name == e['urgency']).firstOrNull;
      final notes = e['notes'];
      final warnings = _warnings(e['warnings'], strict: false);
      if (version == null ||
          urgency == null ||
          notes is! List ||
          notes.any((n) => n is! String) ||
          warnings == null) {
        continue;
      }
      out.add(ReleaseHistoryEntry(
        version: version,
        urgency: urgency,
        notes: notes.cast<String>(),
        warnings: warnings,
      ));
    }
    out.sort((a, b) => b.version.compareTo(a.version));
    return List.unmodifiable(out);
  }

  static T _req<T>(Map<String, dynamic> m, String key) {
    final value = m[key];
    if (value is! T) {
      throw ManifestFormatException('campo "$key" ausente ou com tipo errado');
    }
    return value;
  }

  static Version? _tryVersion(Object? raw) {
    if (raw is! String) return null;
    try {
      return Version.parse(raw);
    } on FormatException {
      return null;
    }
  }

  static Version _version(String raw, String field) {
    try {
      return Version.parse(raw);
    } on FormatException {
      throw ManifestFormatException('$field inválido: $raw');
    }
  }
}
