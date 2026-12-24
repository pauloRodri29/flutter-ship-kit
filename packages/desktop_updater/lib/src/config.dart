import 'dart:io';

/// Chave do instalador Android (`.apk`) em `installers` do manifesto. No
/// app Android, [UpdaterConfig.architectures] é `[androidArchitecture]`.
const androidArchitecture = 'android';

/// Configuração de um app. É a única coisa que muda entre projetos.
class UpdaterConfig {
  /// Deve bater com o `app_id` do manifesto (ex.: `com.empresa.app`).
  final String appId;

  /// Deve bater com o `channel` do manifesto (ex.: `stable`).
  final String channel;

  /// URL do `version.json` (ex.: `https://github.com/<dono>/<dist>/releases/latest/download/version.json`).
  final Uri manifestUrl;

  /// URL da assinatura. Padrão: [manifestUrl] + `.sig`.
  final Uri signatureUrl;

  /// Chaves públicas Ed25519 em base64 (32 bytes). Mais de uma permite
  /// rotação: publique com as duas, depois remova a antiga.
  final List<String> publicKeys;

  /// O instalador só pode vir de URLs que começam por um destes prefixos
  /// (ex.: `https://github.com/<dono>/<dist>/releases/download/`).
  /// Cada prefixo precisa terminar em `/`.
  final List<String> allowedInstallerPrefixes;

  /// Versão instalada (X.Y.Z) e build, lidas do executável.
  final String currentVersion;
  final int currentBuild;

  /// Ordem de preferência das arquiteturas. Num Windows ARM use
  /// `['arm64', 'x64']`: o x64 roda por emulação se não houver build ARM.
  /// No Android: `['android']` ([androidArchitecture]).
  final List<String> architectures;

  /// Pasta dos instaladores baixados (fora da pasta de dados do app).
  final Directory downloadDir;

  /// Argumentos do instalador (Inno Setup em modo silencioso). Não usados
  /// no Android.
  final List<String> installerArguments;

  /// Só para testes com servidor local. Nunca ligue em produção.
  final bool allowHttpForTesting;

  UpdaterConfig({
    required this.appId,
    required this.channel,
    required this.manifestUrl,
    Uri? signatureUrl,
    required this.publicKeys,
    required this.allowedInstallerPrefixes,
    required this.currentVersion,
    required this.currentBuild,
    required this.downloadDir,
    this.architectures = const ['x64'],
    this.installerArguments = const [
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
    ],
    this.allowHttpForTesting = false,
  }) : signatureUrl = signatureUrl ?? Uri.parse('$manifestUrl.sig') {
    if (publicKeys.isEmpty) {
      throw ArgumentError.value(publicKeys, 'publicKeys', 'nenhuma chave');
    }
    if (allowedInstallerPrefixes.isEmpty ||
        allowedInstallerPrefixes.any((p) => !p.endsWith('/'))) {
      throw ArgumentError.value(allowedInstallerPrefixes,
          'allowedInstallerPrefixes', 'cada prefixo precisa terminar em /');
    }
    if (architectures.isEmpty) {
      throw ArgumentError.value(architectures, 'architectures', 'vazio');
    }
  }

  bool isAllowedScheme(Uri uri) =>
      uri.scheme == 'https' || (allowHttpForTesting && uri.scheme == 'http');
}
