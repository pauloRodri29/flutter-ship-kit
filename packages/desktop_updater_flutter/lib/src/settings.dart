import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Tudo o que o controlador precisa saber do build e do app.
///
/// Normalmente criado por [UpdateSettings.load], que lê os `--dart-define`
/// passados pelo pipeline (`UPDATE_DIST_REPO`, `UPDATE_CHANNEL`,
/// `UPDATE_RTDB_URL`, `UPDATE_RTDB_PATH`), as chaves públicas do asset e a
/// versão instalada.
class UpdateSettings {
  /// Igual ao `app.id` do `ship.yaml` (vai no manifesto).
  final String appId;

  /// Nome de pasta usado em `%LOCALAPPDATA%\<dataFolder>\updates`
  /// (Windows) ou `<suporte do app>/<dataFolder>/updates` (Android).
  final String dataFolder;

  /// `dono/repositorio` público das releases. Vazio = atualização desligada.
  final String distRepo;
  final String channel;
  final List<String> publicKeys;

  /// Versão instalada (`X.Y.Z`) e número do build.
  final String version;
  final int build;

  final Uri? hintUrl;
  final List<String> architectures;

  /// SÓ ENSAIO LOCAL: `http://127.0.0.1:<porta>` no lugar do GitHub.
  final String rehearsalUrl;

  /// Pasta-base do [dataDir]. `null` = a do sistema (`%LOCALAPPDATA%` no
  /// Windows). No Android, [load] usa `getApplicationSupportDirectory()`
  /// (privada do app, apagada ao desinstalar).
  final Directory? baseDir;

  const UpdateSettings({
    required this.appId,
    required this.dataFolder,
    required this.distRepo,
    required this.version,
    required this.build,
    this.channel = 'stable',
    this.publicKeys = const [],
    this.hintUrl,
    this.architectures = const ['x64'],
    this.rehearsalUrl = '',
    this.baseDir,
  });

  static const _distRepo = String.fromEnvironment('UPDATE_DIST_REPO');
  static const _channel =
      String.fromEnvironment('UPDATE_CHANNEL', defaultValue: 'stable');
  static const _rtdbUrl = String.fromEnvironment('UPDATE_RTDB_URL');
  static const _rtdbPath = String.fromEnvironment('UPDATE_RTDB_PATH');
  static const _rehearsalUrl = String.fromEnvironment('UPDATE_REHEARSAL_URL');
  static const _rehearsalVersion =
      String.fromEnvironment('UPDATE_REHEARSAL_VERSION');

  /// SÓ ENSAIO LOCAL: versão instalada fingida (`X.Y.Z+N`), para o ensaio
  /// pelo F5 (o `flutter run` não aceita `--build-name`). Vale só junto com
  /// um [rehearsalUrl] local; fora disso (ou inválida) devolve `null`.
  static ({String version, int build})? rehearsalVersionOf(
      String value, String rehearsalUrl) {
    if (value.isEmpty || !isLoopbackUrl(rehearsalUrl)) return null;
    final m = RegExp(r'^(\d+\.\d+\.\d+)\+(\d+)$').firstMatch(value.trim());
    return m == null ? null : (version: m[1]!, build: int.parse(m[2]!));
  }

  /// Lê o build (`--dart-define`), as chaves do asset [keysAsset] e a versão
  /// instalada (package_info_plus).
  static Future<UpdateSettings> load({
    required String appId,
    required String dataFolder,
    required String keysAsset,
    AssetBundle? bundle,
  }) async {
    String version = '';
    int build = 0;
    try {
      final info = await PackageInfo.fromPlatform();
      final parts = info.version.trim().split('+');
      version = parts.first;
      build = int.tryParse(info.buildNumber.trim()) ??
          (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
    } catch (e) {
      log('desktop_updater_flutter: versão instalada desconhecida: $e');
    }
    if (_rehearsalVersion.isNotEmpty) {
      final fake = rehearsalVersionOf(_rehearsalVersion, _rehearsalUrl);
      if (fake == null) {
        log('desktop_updater_flutter: UPDATE_REHEARSAL_VERSION ignorada (use '
            'X.Y.Z+N, junto com um UPDATE_REHEARSAL_URL local)');
      } else {
        version = fake.version;
        build = fake.build;
        log('desktop_updater_flutter: ENSAIO: versão instalada fingida '
            '$version+$build');
      }
    }
    Directory? baseDir;
    if (Platform.isAndroid) {
      try {
        baseDir = await getApplicationSupportDirectory();
      } catch (e) {
        log('desktop_updater_flutter: pasta do app indisponível: $e');
      }
    }
    return UpdateSettings(
      appId: appId,
      dataFolder: dataFolder,
      distRepo: _distRepo,
      channel: _channel,
      publicKeys: await loadPublicKeys(bundle ?? rootBundle, keysAsset),
      version: version,
      build: build,
      hintUrl: hintUrlFrom(_rtdbUrl, _rtdbPath),
      architectures:
          Platform.isAndroid ? const [androidArchitecture] : const ['x64'],
      rehearsalUrl: _rehearsalUrl,
      baseDir: baseDir,
    );
  }

  /// Motivo de a atualização estar desligada, ou `null` se está ligada.
  String? get disabledReason {
    if (!Platform.isWindows && !Platform.isAndroid) {
      return 'plataforma não suportada (só Windows e Android)';
    }
    if (Platform.isAndroid && baseDir == null) {
      return 'pasta do app indisponível';
    }
    if (rehearsalUrl.isNotEmpty) {
      if (!isLoopbackUrl(rehearsalUrl)) {
        return 'UPDATE_REHEARSAL_URL não é local';
      }
    } else if (!RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(distRepo)) {
      return 'build sem UPDATE_DIST_REPO';
    }
    if (publicKeys.isEmpty) return 'nenhuma chave pública válida';
    if (version.isEmpty) return 'versão instalada desconhecida';
    return null;
  }

  bool get enabled => disabledReason == null;

  /// Configuração do pacote base, ou `null` se desligada.
  UpdaterConfig? toConfig() {
    if (!enabled) return null;
    final rehearsal = rehearsalUrl.isNotEmpty;
    final releases = rehearsal
        ? _trimSlash(rehearsalUrl)
        : 'https://github.com/$distRepo/releases';
    return UpdaterConfig(
      appId: appId,
      channel: channel,
      // Um manifesto por plataforma: o Windows continua no version.json.
      manifestUrl: Uri.parse('$releases/latest/download/$manifestName'),
      publicKeys: publicKeys,
      allowedInstallerPrefixes: ['$releases/download/'],
      currentVersion: version,
      currentBuild: build,
      architectures: architectures,
      downloadDir: Directory(_join([dataDir.path, 'updates'])),
      allowHttpForTesting: rehearsal,
    );
  }

  /// Manifesto desta plataforma na release de distribuição.
  String get manifestName => architectures.contains(androidArchitecture)
      ? 'version-android.json'
      : 'version.json';

  /// Pasta do kit: downloads e estado (`%LOCALAPPDATA%\<dataFolder>` no
  /// Windows, `<suporte do app>/<dataFolder>` no Android). Fica fora da pasta
  /// do programa (o instalador troca a pasta inteira) e fora dos dados do app.
  Directory get dataDir {
    final base = baseDir?.path ??
        Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['HOME'] ??
        Directory.systemTemp.path;
    return Directory(_join([base, dataFolder]));
  }

  static bool isLoopbackUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  /// Chaves Ed25519 válidas (base64, 32 bytes) do JSON `{"keys": [...]}`.
  static Future<List<String>> loadPublicKeys(
      AssetBundle bundle, String asset) async {
    try {
      final json = jsonDecode(await bundle.loadString(asset));
      final keys = json is Map ? json['keys'] : null;
      if (keys is! List) return const [];
      return keys.whereType<String>().where(isEd25519Key).toList();
    } catch (e) {
      log('desktop_updater_flutter: não foi possível ler $asset: $e');
      return const [];
    }
  }

  static bool isEd25519Key(String key) {
    try {
      return base64.decode(key.trim()).length == 32;
    } on FormatException {
      return false;
    }
  }

  static Uri? hintUrlFrom(String rtdbUrl, String rtdbPath) {
    if (!rtdbUrl.startsWith('https://') || rtdbPath.isEmpty) return null;
    return Uri.tryParse('${_trimSlash(rtdbUrl)}/$rtdbPath.json');
  }

  static String _trimSlash(String s) =>
      s.endsWith('/') ? s.substring(0, s.length - 1) : s;

  static String _join(List<String> parts) => parts.join(Platform.pathSeparator);
}
