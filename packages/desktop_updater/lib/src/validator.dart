import 'package:pub_semver/pub_semver.dart';

import 'config.dart';
import 'manifest.dart';
import 'signature.dart';

enum RejectionReason {
  badSignature,
  badFormat,
  wrongApp,
  wrongChannel,
  noInstallerForArchitecture,
  urlNotAllowed,
}

/// Manifesto recusado: nada deve ser baixado nem executado.
class UpdateRejectedException implements Exception {
  final RejectionReason reason;
  final String detail;
  const UpdateRejectedException(this.reason, this.detail);
  @override
  String toString() => 'UpdateRejectedException(${reason.name}): $detail';
}

/// Versão nova, já validada, pronta para baixar.
class UpdateCandidate {
  final UpdateManifest manifest;
  final String architecture;
  final InstallerAsset installer;

  /// A versão instalada está abaixo de `min_supported_version`: o app deve
  /// ficar bloqueado até atualizar, qualquer que seja a urgência.
  final bool belowMinimum;

  const UpdateCandidate({
    required this.manifest,
    required this.architecture,
    required this.installer,
    required this.belowMinimum,
  });

  Version get version => manifest.version;
  UpdateUrgency get urgency => manifest.urgency;
}

/// Valida na ordem da seção 6 do plano. Qualquer falha lança
/// [UpdateRejectedException]. Retorna `null` quando não há versão mais nova
/// (inclui a tentativa de downgrade).
Future<UpdateCandidate?> validateManifest({
  required List<int> manifestBytes,
  required String signature,
  required UpdaterConfig config,
  SignatureVerifier? verifier,
}) async {
  // 1. Assinatura sobre os bytes exatos, antes de qualquer parse.
  verifier ??= SignatureVerifier(config.publicKeys);
  if (!await verifier.verify(manifestBytes, signature)) {
    throw const UpdateRejectedException(
        RejectionReason.badSignature, 'assinatura não confere');
  }

  final UpdateManifest manifest;
  try {
    manifest = UpdateManifest.parse(manifestBytes);
  } on ManifestFormatException catch (e) {
    throw UpdateRejectedException(RejectionReason.badFormat, e.message);
  }

  // 2. App e canal.
  if (manifest.appId != config.appId) {
    throw UpdateRejectedException(RejectionReason.wrongApp,
        'manifesto de ${manifest.appId}, app é ${config.appId}');
  }
  if (manifest.channel != config.channel) {
    throw UpdateRejectedException(RejectionReason.wrongChannel,
        'canal ${manifest.channel}, app usa ${config.channel}');
  }

  // 3. Só versão mais nova (bloqueia downgrade).
  final current = Version.parse(config.currentVersion);
  if (!isNewer(
      manifest.version, manifest.build, current, config.currentBuild)) {
    return null;
  }

  // 4. Instalador da arquitetura, de URL permitida.
  final arch =
      config.architectures.where(manifest.installers.containsKey).firstOrNull;
  if (arch == null) {
    throw UpdateRejectedException(RejectionReason.noInstallerForArchitecture,
        'sem instalador para ${config.architectures.join('/')}');
  }
  final installer = manifest.installers[arch]!;
  if (!isAllowedInstallerUrl(installer.url, config)) {
    throw UpdateRejectedException(RejectionReason.urlNotAllowed,
        'URL fora do permitido: ${installer.url}');
  }

  final min = manifest.minSupportedVersion;
  return UpdateCandidate(
    manifest: manifest,
    architecture: arch,
    installer: installer,
    belowMinimum: min != null && current < min,
  );
}

/// [version]+[build] é mais nova que [currentVersion]+[currentBuild]?
/// Compara X.Y.Z e, se iguais, o build.
bool isNewer(
    Version version, int build, Version currentVersion, int currentBuild) {
  final cmp = version.compareTo(currentVersion);
  return cmp > 0 || (cmp == 0 && build > currentBuild);
}

bool isAllowedInstallerUrl(Uri url, UpdaterConfig config) {
  if (!config.isAllowedScheme(url)) return false;
  if (url.userInfo.isNotEmpty || url.hasQuery || url.hasFragment) return false;
  final raw = url.toString();
  // Impede `.../download/../../outro-repo/...` e variações codificadas.
  final lower = raw.toLowerCase();
  if (lower.contains('/..') || lower.contains('%2e') || lower.contains('%2f')) {
    return false;
  }
  return config.allowedInstallerPrefixes.any(raw.startsWith);
}
