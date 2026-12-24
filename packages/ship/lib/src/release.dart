/// Lógica da release (sem I/O de linha de comando): notas, manifesto, chaves.
///
/// Formato do manifesto (schema 1) — o app valida exatamente estes campos:
/// ```json
/// {
///   "schema": 1,
///   "app_id": "com.example.app",
///   "channel": "stable",
///   "version": "1.0.1",
///   "build": 9,
///   "urgency": "normal",
///   "auto_open": false,
///   "min_supported_version": null,
///   "published_at": "2026-12-08T12:00:00.000Z",
///   "installers": {
///     "x64": { "url": "https://...", "size": 17045574, "sha256": "..." }
///   },
///   "notes": ["..."],
///   "warnings": [{ "level": "info", "text": "..." }],
///   "history": [
///     { "version": "1.0.0", "urgency": "normal", "notes": ["..."], "warnings": [] }
///   ]
/// }
/// ```
/// `history` (opcional, só exibição): versões anteriores do canal, da mais
/// nova para a mais antiga, vindas do release-notes/ (ver [buildHistory]).
/// A assinatura (version.json.sig) é Ed25519, em base64, sobre os BYTES
/// exatos do version.json. O app verifica antes de fazer o parse.
///
/// Um manifesto por plataforma ([manifestNames]): `version.json` (Windows,
/// `x64`/`arm64`) e `version-android.json` (`android`). Cada um tem a última
/// versão publicada para a sua plataforma e o histórico só dela.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:pub_semver/pub_semver.dart';

const int manifestSchema = 1;
const Set<String> urgencies = {'normal', 'urgent', 'critical'};
const Set<String> warningLevels = {'info', 'action_required', 'check'};
const Set<String> architectures = {'x64', 'arm64'};

/// Chave do `.apk` em `installers` (o app Android procura esta).
const String androidInstallerKey = 'android';

/// Chaves aceitas em `installers`: as arquiteturas Windows e o Android.
const Set<String> installerKeys = {...architectures, androidInstallerKey};

/// Plataformas de uma versão (`platforms` nas notas; sem o campo, todas).
const String windowsPlatform = 'windows';
const String androidPlatform = 'android';

/// Plataformas habilitadas no projeto: o Windows sempre; o Android com
/// `android.enabled` no ship.yaml.
List<String> enabledPlatforms({required bool android}) =>
    [windowsPlatform, if (android) androidPlatform];
const List<String> releasePlatforms = [windowsPlatform, androidPlatform];

/// Nome do manifesto de cada plataforma, na release de distribuição. O
/// Windows continua no `version.json` (os apps instalados leem esse nome).
const Map<String, String> manifestNames = {
  windowsPlatform: 'version.json',
  androidPlatform: 'version-android.json',
};

/// Plataformas das notas: o campo `platforms` ou, sem ele, todas.
List<String> notesPlatforms(Map<String, dynamic> notes) {
  final list = notes['platforms'];
  return list is List ? list.whereType<String>().toList() : releasePlatforms;
}

/// Aviso quando as notas deixam de fora uma plataforma habilitada no projeto
/// ([enabled]): ex. notas preparadas só com `["windows"]` e o Android ligado
/// depois. Pode ser de propósito (versão só para uma), então avisa, não
/// recusa. `null` quando a versão sai para todas as habilitadas.
String? platformsLeftOutWarning(
    Map<String, dynamic> notes, List<String> enabled) {
  final out = notesPlatforms(notes);
  final missing = enabled.where((e) => !out.contains(e)).toList();
  if (missing.isEmpty) return null;
  return '"platforms" sem ${missing.map((e) => '"$e"').join(' e ')}, que está '
      'habilitado no ship.yaml: esta versão não sai para '
      '${missing.join(' e ')}. Se não for de propósito, acrescente à lista';
}

/// Notas novas (o `prepare`) a partir do [model]: já vêm com
/// `"platforms": [...]` preenchido com as plataformas ligadas, logo depois do
/// `urgency`, para a pessoa ver para onde a versão sai e, com duas, só apagar
/// a que fica fora. Sem mudança se o modelo já tem o campo, se a lista está
/// vazia ou se o modelo não é um objeto JSON (o `check-notes` aponta o erro).
String notesFromModel(String model, List<String> platforms) {
  if (platforms.isEmpty) return model;
  final Object? decoded;
  try {
    decoded = jsonDecode(model);
  } on FormatException {
    return model;
  }
  if (decoded is! Map<String, dynamic> || decoded.containsKey('platforms')) {
    return model;
  }
  final out = <String, dynamic>{};
  var placed = false;
  for (final e in decoded.entries) {
    out[e.key] = e.value;
    if (e.key == 'urgency') {
      out['platforms'] = platforms;
      placed = true;
    }
  }
  final notes = placed ? out : {'platforms': platforms, ...out};
  final eol = model.contains('\r\n') ? '\r\n' : '\n';
  final text = '${const JsonEncoder.withIndent('  ').convert(notes)}\n';
  return eol == '\n' ? text : text.replaceAll('\n', eol);
}

class ReleaseException implements Exception {
  final String message;
  const ReleaseException(this.message);
  @override
  String toString() => message;
}

/// Valida o release-notes/X.Y.Z.json. Retorna a lista de erros (vazia = ok).
List<String> validateNotes(Map<String, dynamic> notes, Version version) {
  final errors = <String>[];

  final urgency = notes['urgency'];
  if (urgency is! String || !urgencies.contains(urgency)) {
    errors.add('"urgency" deve ser um de: ${urgencies.join(', ')}');
  }

  final autoOpen = notes['auto_open'];
  if (autoOpen != null && autoOpen is! bool) {
    errors.add('"auto_open" deve ser true ou false');
  }

  final list = notes['notes'];
  if (list is! List ||
      list.isEmpty ||
      list.any((e) => e is! String || e.trim().isEmpty)) {
    errors.add('"notes" deve ser uma lista não vazia de textos');
  }

  final warnings = notes['warnings'] ?? const [];
  if (warnings is! List) {
    errors.add('"warnings" deve ser uma lista');
  } else {
    for (final w in warnings) {
      if (w is! Map ||
          !warningLevels.contains(w['level']) ||
          w['text'] is! String ||
          (w['text'] as String).trim().isEmpty) {
        errors.add('aviso inválido: $w '
            '(level: ${warningLevels.join(' | ')}, text obrigatório)');
      }
    }
  }

  final min = notes['min_supported_version'];
  if (min != null) {
    try {
      if (min is! String) throw const FormatException();
      if (Version.parse(min) > version) {
        errors
            .add('"min_supported_version" ($min) maior que a versão $version');
      }
    } on FormatException {
      errors.add('"min_supported_version" inválido: $min (use X.Y.Z ou null)');
    }
  }

  final platforms = notes['platforms'];
  if (platforms != null &&
      (platforms is! List ||
          platforms.isEmpty ||
          platforms.any((e) => !releasePlatforms.contains(e)) ||
          platforms.toSet().length != platforms.length)) {
    errors.add('"platforms" deve ser uma lista sem repetição com '
        '${releasePlatforms.map((p) => '"$p"').join(' e/ou ')} (sem o campo: '
        'todas)');
  }

  const known = {
    'platforms',
    'urgency',
    'auto_open',
    'notes',
    'warnings',
    'min_supported_version',
  };
  for (final key in notes.keys) {
    if (!known.contains(key)) errors.add('campo desconhecido: "$key"');
  }
  return errors;
}

/// Quantas versões anteriores vão no `history` quando o ship.yaml não diz.
const int defaultNotesHistory = 10;

/// Teto do version.json com histórico. O app recusa acima de 256 KB
/// (`ManifestFetcher.maxBytes`); a folga cobre notas grandes da versão nova.
const int historyMaxManifestBytes = 192 * 1024;

/// Histórico montado para o manifesto e os avisos para mostrar no terminal.
class NotesHistory {
  /// Da versão mais nova para a mais antiga: `{version, urgency, notes,
  /// warnings}`.
  final List<Map<String, dynamic>> entries;
  final List<String> warnings;
  const NotesHistory(this.entries, this.warnings);
}

/// Monta o `history`: versões anteriores a [version], da mais nova para a
/// mais antiga, até [limit] entradas válidas.
///
/// [notes]: versão → conteúdo do release-notes/X.Y.Z.json (`null` quando o
/// JSON não pôde ser lido). [published]: versões que têm tag `vX.Y.Z` (só
/// elas foram lançadas); `null` quando não há tags e todas as notas contam.
/// [platform]: só as versões publicadas para ela (`platforms` das notas);
/// `null` = todas.
///
/// O histórico é só exibição: nota antiga inválida fica de fora com aviso e
/// nunca impede a release.
NotesHistory buildHistory({
  required Version version,
  required Map<Version, Object?> notes,
  Set<Version>? published,
  int limit = defaultNotesHistory,
  String notesDir = 'release-notes',
  String? platform,
}) {
  final entries = <Map<String, dynamic>>[];
  final warnings = <String>[];
  if (limit <= 0) return NotesHistory(entries, warnings);

  final previous = notes.keys
      .where((v) => v < version && (published?.contains(v) ?? true))
      .toList()
    ..sort((a, b) => b.compareTo(a));
  for (final v in previous) {
    if (entries.length >= limit) break;
    final file = '$notesDir/$v.json';
    final content = notes[v];
    final errors = content is Map<String, dynamic>
        ? validateNotes(content, v)
        : const ['JSON ilegível'];
    if (errors.isNotEmpty) {
      warnings.add('$file fora do histórico: ${errors.join('; ')}');
      continue;
    }
    final n = content as Map<String, dynamic>;
    if (platform != null && !notesPlatforms(n).contains(platform)) continue;
    entries.add({
      'version': '$v',
      'urgency': n['urgency'],
      'notes': n['notes'],
      'warnings': n['warnings'] ?? const [],
    });
  }
  return NotesHistory(entries, warnings);
}

/// Monta o manifesto. [installers]: arquitetura → {url, size, sha256}.
Map<String, dynamic> buildManifest({
  required String appId,
  required String channel,
  required Version version,
  required int build,
  required Map<String, dynamic> notes,
  required Map<String, Map<String, dynamic>> installers,
  DateTime? publishedAt,
  bool allowLoopbackHttp = false,
  List<Map<String, dynamic>> history = const [],
  void Function(String warning)? onWarning,
}) {
  final errors = validateNotes(notes, version);
  if (errors.isNotEmpty) throw ReleaseException(errors.join('\n'));
  if (installers.isEmpty) throw const ReleaseException('nenhum instalador');

  for (final MapEntry(key: arch, value: inst) in installers.entries) {
    if (!installerKeys.contains(arch)) {
      throw ReleaseException('arquitetura desconhecida: $arch');
    }
    final url = inst['url'];
    final ok = url is String &&
        (url.startsWith('https://') ||
            (allowLoopbackHttp && isLoopbackHttpUrl(url)));
    if (!ok) {
      throw ReleaseException(allowLoopbackHttp
          ? '$arch: url precisa ser https ou http local (127.0.0.1/localhost)'
          : '$arch: url precisa ser https');
    }
    if (inst['size'] is! int || (inst['size'] as int) <= 0) {
      throw ReleaseException('$arch: size inválido');
    }
    if (inst['sha256'] is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(inst['sha256'] as String)) {
      throw ReleaseException('$arch: sha256 inválido');
    }
  }

  final manifest = <String, dynamic>{
    'schema': manifestSchema,
    'app_id': appId,
    'channel': channel,
    'version': version.toString(),
    'build': build,
    'urgency': notes['urgency'],
    'auto_open': notes['auto_open'] ?? false,
    'min_supported_version': notes['min_supported_version'],
    'published_at': (publishedAt ?? DateTime.now()).toUtc().toIso8601String(),
    'installers': installers,
    'notes': notes['notes'],
    'warnings': notes['warnings'] ?? const [],
    // Campo opcional: sem histórico o manifesto fica igual ao da 0.4.0.
    if (history.isNotEmpty) 'history': [...history],
  };

  // O app recusa manifesto grande: corta as versões mais antigas.
  final kept = manifest['history'] as List<Map<String, dynamic>>?;
  var cut = 0;
  while (kept != null &&
      kept.isNotEmpty &&
      encodeManifest(manifest).length > historyMaxManifestBytes) {
    kept.removeLast();
    cut++;
  }
  if (kept != null && kept.isEmpty) manifest.remove('history');
  if (cut > 0) {
    onWarning?.call('histórico cortado em $cut versão(ões) mais antiga(s): o '
        'version.json passaria de ${historyMaxManifestBytes ~/ 1024} KB');
  }
  return manifest;
}

/// `http://127.0.0.1[:porta]/...` ou `http://localhost[:porta]/...`, a mesma
/// regra do app para o ensaio (`UPDATE_REHEARSAL_URL`).
bool isLoopbackHttpUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'http' &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment;
}

/// A chave privada (seed base64) de um arquivo: só a chave, ou o `.txt` do
/// `ship keygen` (a linha depois de "PRIVADA"). `null` se não achar.
String? privateKeyFromFile(String content) {
  final lines = content
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.length == 1) return lines.single;
  for (var i = 0; i < lines.length - 1; i++) {
    if (lines[i].startsWith('PRIVADA')) return lines[i + 1];
  }
  return null;
}

/// Bytes que vão para o version.json (e que são assinados).
Uint8List encodeManifest(Map<String, dynamic> manifest) => Uint8List.fromList(
    utf8.encode('${const JsonEncoder.withIndent('  ').convert(manifest)}\n'));

/// Gera um par Ed25519: (privada = seed de 32 bytes, pública), em base64.
Future<({String privateKey, String publicKey})> generateKeyPair() async {
  final pair = await Ed25519().newKeyPair();
  final seed = await pair.extractPrivateKeyBytes();
  final pub = await pair.extractPublicKey();
  return (privateKey: base64.encode(seed), publicKey: base64.encode(pub.bytes));
}

Future<String> publicKeyOf(String privateKeyB64) async {
  final pair = await Ed25519().newKeyPairFromSeed(_decodeKey(privateKeyB64));
  return base64.encode((await pair.extractPublicKey()).bytes);
}

/// Assina [bytes] com a chave privada (seed base64). Retorna a assinatura em
/// base64.
Future<String> sign(List<int> bytes, String privateKeyB64) async {
  final algo = Ed25519();
  final pair = await algo.newKeyPairFromSeed(_decodeKey(privateKeyB64));
  final signature = await algo.sign(bytes, keyPair: pair);
  return base64.encode(signature.bytes);
}

/// true se [signatureB64] confere com alguma das [publicKeysB64].
Future<bool> verify(
    List<int> bytes, String signatureB64, List<String> publicKeysB64) async {
  final List<int> sig;
  try {
    sig = base64.decode(signatureB64.trim());
  } on FormatException {
    return false;
  }
  if (sig.length != 64) return false;
  final algo = Ed25519();
  for (final key in publicKeysB64) {
    final ok = await algo.verify(
      bytes,
      signature: Signature(sig,
          publicKey:
              SimplePublicKey(_decodeKey(key), type: KeyPairType.ed25519)),
    );
    if (ok) return true;
  }
  return false;
}

List<int> _decodeKey(String b64) {
  final bytes = base64.decode(b64.trim());
  if (bytes.length != 32) {
    throw const ReleaseException('chave Ed25519 precisa ter 32 bytes');
  }
  return bytes;
}
