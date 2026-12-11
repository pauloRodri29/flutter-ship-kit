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

  /// Versões publicadas entre a instalada e a nova (exclusive), da mais nova
  /// para a mais antiga, vindas do `history` do manifesto. Só exibição: o que
  /// se instala é sempre [manifest].
  final List<ReleaseHistoryEntry> skipped;

  const UpdateCandidate({
    required this.manifest,
    required this.architecture,
    required this.installer,
    required this.belowMinimum,
    this.skipped = const [],
  });

  Version get version => manifest.version;

  /// A maior urgência entre a versão nova e as puladas: quem está na 1.0.0 e
  /// pula uma 1.1.0 `critical` recebe a 1.2.0 como `critical`, mesmo que a
  /// 1.2.0 seja `normal`.
  ///
  /// Os avisos `check` NÃO acumulam: só os da versão nova pedem "Estou ciente"
  /// ([UpdateManifest.requiresAcknowledgement]).
  UpdateUrgency get urgency => urgencyRaisedBy?.urgency ?? manifest.urgency;

  /// A versão pulada que elevou a urgência acima da versão nova (a mais nova
  /// entre as de maior urgência), ou `null` quando vale a da versão nova. Use
  /// para explicar ao usuário: "Inclui correção crítica da 1.1.0".
  ReleaseHistoryEntry? get urgencyRaisedBy {
    ReleaseHistoryEntry? top;
    for (final e in skipped) {
      if (e.urgency.index > (top?.urgency ?? manifest.urgency).index) top = e;
    }
    return top;
  }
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
    skipped: skippedVersions(manifest, current),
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

/// Entradas do histórico entre [current] (exclusive) e a versão do manifesto
/// (exclusive), da mais nova para a mais antiga.
List<ReleaseHistoryEntry> skippedVersions(
        UpdateManifest manifest, Version current) =>
    List.unmodifiable(manifest.history
        .where((e) => e.version > current && e.version < manifest.version));
