/// Lógica do `ship build` (build local de Android/iOS, sem publicar): versão,
/// histórico, nome dos arquivos e conferência da assinatura. Sem I/O, para
/// testar sem o Flutter. Guia: docs/17-build-mobile.md.
library;

/// Um formato do `flutter build` que o `ship build` sabe guardar.
class BuildFormat {
  /// Nome no `flutter build <name>`.
  final String name;

  /// `android` ou `ios`: prefixo da tag e pasta exigida no projeto.
  final String platform;

  /// Onde o Flutter grava o resultado (relativo à raiz do projeto).
  final String outputDir;
  final String extension;

  const BuildFormat(this.name, this.platform, this.outputDir, this.extension);
}

const buildFormats = {
  'apk': BuildFormat('apk', 'android', 'build/app/outputs/flutter-apk', 'apk'),
  'appbundle': BuildFormat(
      'appbundle', 'android', 'build/app/outputs/bundle/release', 'aab'),
  'ipa': BuildFormat('ipa', 'ios', 'build/ios/ipa', 'ipa'),
};

/// Tipos de versão, do maior impacto ao menor. `build` = mesma X.Y.Z, só
/// uma build nova (teste interno: o número que o usuário vê não muda).
const bumpTypes = ['major', 'minor', 'patch', 'build'];

const bumpHelp = 'major = muda o uso ou quebra compatibilidade · '
    'minor = função nova · patch = correção, cor, texto, ajuste · '
    'build = mesma versão, build de teste';

/// `X.Y.Z+N` do pubspec.
class AppVersion {
  final int major, minor, patch, build;
  const AppVersion(this.major, this.minor, this.patch, this.build);

  /// `X.Y.Z+N` ou `X.Y.Z` (build 0). `null` se não tiver esse formato.
  static AppVersion? parse(String raw) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$').firstMatch(raw);
    if (m == null) return null;
    return AppVersion(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!),
        int.parse(m[4] ?? '0'));
  }

  String get name => '$major.$minor.$patch';
  @override
  String toString() => '$name+$build';

  /// A próxima versão para [type]. O build sobe sempre (no Android é o
  /// versionCode: menor que o instalado, a instalação por cima é recusada).
  AppVersion bump(String type) => switch (type) {
        'major' => AppVersion(major + 1, 0, 0, build + 1),
        'minor' => AppVersion(major, minor + 1, 0, build + 1),
        'patch' => AppVersion(major, minor, patch + 1, build + 1),
        'build' => AppVersion(major, minor, patch, build + 1),
        _ => throw ArgumentError.value(type, 'type'),
      };

  /// A menor versão que o `ship prepare` aceita na próxima release Windows,
  /// que publica por X.Y.Z. Com [published] (a tag `vX.Y.Z` já existe),
  /// X.Y.Z já saiu para Windows e a próxima é o PATCH seguinte.
  String windowsPrepareFloor({required bool published}) =>
      published ? "$major.$minor.${patch + 1}" : name;

  /// Compara só X.Y.Z.
  int compareName(AppVersion other) {
    for (final (a, b) in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch)
    ]) {
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  /// O tipo de mudança de [this] para [to] (versão informada à mão).
  String typeTo(AppVersion to) => to.major != major
      ? 'major'
      : to.minor != minor
          ? 'minor'
          : to.patch != patch
              ? 'patch'
              : 'build';
}

// ---------- histórico ----------

const versionsHeading = '## Versões';

/// Linha do histórico com a versão atual (mesmo formato do
/// `tool/release.dart` do transfer: o histórico de lá serve aqui).
final currentVersionLine =
    RegExp(r'Versão atual do app: \*\*([^*]+)\*\* de \*\*([^*]+)\*\*');

/// A versão que o histórico registra como atual (`-` em histórico novo).
String? registeredVersion(String history) =>
    currentVersionLine.firstMatch(history)?.group(1);

/// Entrada de uma versão (sem fim de linha no final).
String historyEntry({
  required AppVersion from,
  required AppVersion next,
  required String type,
  required String format,
  required String date,
  required String reason,
  required List<String> changes,
}) =>
    [
      '### $next — $date',
      '',
      '**Motivo:** ${reason.trim()}',
      '',
      '**Alterações:**',
      for (final change in changes) '- ${change.trim()}',
      '',
      '**Números mantidos:**',
      for (final line in keptNumbers(type, from)) '- $line',
      '',
      '**Build:** $format, a partir de $from ($type).',
    ].join('\n');

/// Uma linha para cada parte de X.Y.Z que não subiu, e por quê.
List<String> keptNumbers(String type, AppVersion from) => switch (type) {
      'major' => ['MINOR 0 e PATCH 0: zerados porque o MAJOR subiu.'],
      'minor' => [
          'MAJOR ${from.major}: mantido; nada incompatível, atualiza por cima '
              'sem perder dados.',
          'PATCH 0: zerado porque o MINOR subiu.',
        ],
      'patch' => [
          'MAJOR ${from.major}: mantido; nada incompatível, atualiza por cima '
              'sem perder dados.',
          'MINOR ${from.minor}: mantido; sem função nova.',
        ],
      _ => [
          'MAJOR ${from.major}, MINOR ${from.minor} e PATCH ${from.patch}: '
              'mantidos; build de teste, o número que o usuário vê não muda '
              '(o BUILD sobe sempre).',
        ],
    };

/// Histórico novo, para projeto que ainda não tem um.
String historyTemplate(String projectName) => '''
# Histórico de versões do app

Versão atual do app: **-** de **-**

Cada build gerada de `$projectName` com `ship build` ganha uma entrada aqui:
por que saiu, o que mudou e por que os números que não subiram ficaram como
estavam. A versão fica em `version:` do pubspec.yaml.

## Como versionar

Formato `MAJOR.MINOR.PATCH+BUILD`. Suba só um entre MAJOR, MINOR e PATCH, o
de maior impacto; o BUILD sobe em toda build gerada. O tamanho da mudança não
importa: subir o PATCH diz que é outra entrega, e é por ele que se sabe o que
está instalado num aparelho.

| Sobe | Quando | Zera |
|---|---|---|
| MAJOR | Muda o jeito de usar ou quebra compatibilidade (dados locais, servidor) | MINOR e PATCH |
| MINOR | Função nova, compatível com o que existe | PATCH |
| PATCH | Toda entrega sem função nova: correção, cor, borda, texto, ajuste visual | — |
| BUILD | Toda build gerada. Só ele subindo = build de teste, não entregue a usuário. Nunca zera nem repete | — |

$versionsHeading
''';

/// [history] (ou um novo, se `null`) com [entry] no topo da seção de
/// versões e a linha da versão atual apontando para [next]. Mantém o fim de
/// linha do arquivo.
String insertHistoryEntry({
  required String? history,
  required String projectName,
  required String entry,
  required AppVersion next,
  required String date,
}) {
  final eol = (history ?? '').contains('\r\n') ? '\r\n' : '\n';
  final base =
      (history ?? historyTemplate(projectName)).replaceAll('\r\n', '\n');
  final at = base.indexOf(versionsHeading);
  if (at < 0) {
    throw const FormatException('seção "$versionsHeading" não encontrada');
  }
  final insertAt = at + versionsHeading.length;
  final rest = base.substring(insertAt).replaceFirst(RegExp(r'^\n+'), '');
  final text = '${base.substring(0, insertAt)}\n\n$entry\n\n$rest'.replaceFirst(
      currentVersionLine, 'Versão atual do app: **$next** de **$date**');
  final trimmed = '${text.trimRight()}\n';
  return eol == '\n' ? trimmed : trimmed.replaceAll('\n', eol);
}

// ---------- Android ----------

final _releaseBlock = RegExp(
    r'''(?:\brelease|getByName\(\s*["']release["']\s*\))\s*\{[^{}]*\}''');
final _debugSigning =
    RegExp(r'''signingConfigs\.(?:getByName\(\s*["']debug["']\s*\)|debug\b)''');

/// O build release do Android é assinado com a chave de debug (o padrão do
/// `flutter create`). Olha TODOS os blocos `release { }`: o
/// `signingConfigs { release { } }` vem antes do `buildTypes` e não pode
/// esconder o `buildTypes { release { ... debug } }`.
bool usesDebugSigning(String gradle) => _releaseBlock
    .allMatches(gradle)
    .any((m) => _debugSigning.hasMatch(m.group(0)!));

final _releaseSigning = RegExp(
    r'''signingConfigs\.(?:getByName\(\s*["']release["']\s*\)|release\b)''');

/// O release usa a chave de release quando há `android/key.properties` e cai
/// na de debug sem ele (o padrão recomendado: o build do pipeline roda sem a
/// chave e o kit reassina o `.apk` depois). Ex.:
/// `signingConfig = if (keystorePropertiesFile.exists())
/// signingConfigs.getByName("release") else signingConfigs.getByName("debug")`.
bool hasReleaseKeyFallback(String gradle) => _releaseBlock
    .allMatches(gradle)
    .map((m) => m.group(0)!)
    .any((b) => _releaseSigning.hasMatch(b) && _debugSigning.hasMatch(b));

/// `versionCode` fixo no Gradle (em vez de `flutter.versionCode`), ou `null`.
/// Fixo, o build do pubspec não chega ao Android e a atualização por cima
/// é recusada (versionCode igual ou menor).
int? hardcodedVersionCode(String gradle) {
  final m = RegExp(r'\bversionCode\s*(?:=\s*)?(\d+)\b').firstMatch(gradle);
  return m == null ? null : int.parse(m[1]!);
}

/// O manifesto libera HTTP sem TLS para tudo (`usesCleartextTraffic`).
bool allowsCleartext(String manifest) =>
    RegExp(r'''usesCleartextTraffic\s*=\s*["']true["']''').hasMatch(manifest);

/// Liga a configuração de rede do ensaio no manifesto de DEBUG
/// (`android/app/src/debug/AndroidManifest.xml`): HTTP só para o
/// `127.0.0.1`, e só no debug. `null` = já está ligada.
String? patchDebugManifest(String manifest) {
  const attr = 'android:networkSecurityConfig="@xml/network_security_config"';
  if (manifest.contains('networkSecurityConfig')) return null;
  final app = RegExp(r'<application\b').firstMatch(manifest);
  if (app != null) {
    return manifest.replaceRange(app.start, app.end, '<application $attr');
  }
  final end = manifest.lastIndexOf('</manifest>');
  if (end < 0) return null;
  return '${manifest.substring(0, end)}'
      '    <!-- Ensaio da atualização (flutter-ship-kit): HTTP só para o '
      '127.0.0.1, só no debug. -->\n'
      '    <application $attr />\n'
      '${manifest.substring(end)}';
}

// ---------- arquivos ----------

/// ABI de um APK do `--split-per-abi` (`app-arm64-v8a-release.apk` →
/// `arm64-v8a`). `null` no APK único.
String? abiOf(String fileName) =>
    RegExp(r'^app-(.+)-release\.apk$').firstMatch(fileName)?.group(1);

/// Por que [name] não serve como início do nome do arquivo (`null` = serve).
/// Aceita o nome de exibição com espaço e acento; recusa o que o Windows,
/// o Android ou um envio por link não aceitam.
String? artifactBaseError(String name) {
  final s = name.trim();
  if (s.isEmpty) return 'nome vazio';
  if (s.length > 80) return 'nome com mais de 80 caracteres';
  final bad = RegExp(r'[\\/:*?"<>|+#%&\x00-\x1F]').firstMatch(s);
  if (bad != null) {
    return 'o nome não pode ter "${bad[0]}" (proibidos: \\ / : * ? " < > | '
        '+ # % &)';
  }
  if (s.endsWith('.')) return 'o nome não pode terminar com ponto';
  return null;
}

/// `<nome>-<X.Y.Z+N>[-<abi>].<ext>`; o nome é o `name` do pubspec ou o
/// `--name`.
String artifactName(String project, AppVersion version, String extension,
        {String? abi}) =>
    '$project-$version${abi == null ? '' : '-$abi'}.$extension';

/// Tag da build: `android/1.2.1+12`. Nunca `v...`: o workflow Windows do kit
/// escuta `v*.*.*`, e uma tag mobile dispararia a release do Windows.
String buildTag(BuildFormat format, AppVersion version) =>
    '${format.platform}/$version';

/// [gitignore] com `/<dir>/`, ou `null` se a pasta já está ignorada.
String? ignoreOutputDir(String? gitignore, String dir) {
  final clean = dir.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
  final text = gitignore ?? '';
  final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim());
  if (lines.any((l) => {clean, '$clean/', '/$clean', '/$clean/'}.contains(l))) {
    return null;
  }
  final eol = text.contains('\r\n') ? '\r\n' : '\n';
  final lead = text.isEmpty
      ? ''
      : text.endsWith('\n')
          ? eol
          : '$eol$eol';
  return '$text$lead# Builds geradas pelo ship build (docs/17 do kit)$eol'
      '/$clean/$eol';
}

/// `sha256sum`: `<hash>  <arquivo>`.
String sha256Line(String hash, String fileName) => '$hash  $fileName\n';
