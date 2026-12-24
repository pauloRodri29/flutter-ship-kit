import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

import '../mobile_build.dart';
import '../project.dart';
import '../terminal.dart';
import 'base.dart';

/// Variável de ambiente com a senha, quando não há terminal para digitar.
/// Mesmo nome do secret do GitHub.
const androidPasswordEnv = 'ANDROID_KEYSTORE_PASSWORD';

/// `ship android-keygen` — chave de release do Android (keystore `.jks`).
///
/// Roda no computador de quem cuida das releases, nunca no pipeline nem por
/// um agente:
/// - a senha é digitada sem aparecer (ou vem de ANDROID_KEYSTORE_PASSWORD,
///   sem terminal) e nunca é impressa nem passada como argumento: o keytool
///   a lê de uma variável de ambiente só dele;
/// - o `.jks` fica FORA do projeto e de qualquer repositório git, e nunca
///   sobrescreve um que já exista;
/// - grava `android/key.properties` (precisa estar no .gitignore; recusa se
///   já existir, porque a chave atual é a que os aparelhos aceitam);
/// - mostra a impressão SHA-256 (variável ANDROID_CERT_SHA256) e copia o
///   `.jks` em base64 para a área de transferência, para o secret
///   ANDROID_KEYSTORE_BASE64, e limpa depois.
class AndroidKeygenCommand extends ShipCommand {
  AndroidKeygenCommand() {
    argParser
      ..addOption('keystore',
          valueHelp: 'arquivo.jks',
          help: 'Onde criar a chave, fora do projeto (padrão: '
              'chaves-android/<projeto>-release.jks na pasta do usuário).')
      ..addOption('alias',
          defaultsTo: 'release', help: 'Nome da chave dentro do .jks.')
      ..addOption('dname',
          help: 'Dono do certificado (padrão: "CN=<app.name>"). Aparece para '
              'quem inspeciona o .apk.')
      ..addOption('keytool',
          help: 'Caminho do keytool (padrão: JAVA_HOME, PATH ou o Java do '
              'Android Studio).')
      ..addFlag('clipboard',
          defaultsTo: true,
          help: 'Copia o .jks em base64 para a área de transferência.');
  }

  @override
  final name = 'android-keygen';
  @override
  final description = 'Cria a chave de release do Android (.jks fora do '
      'projeto) e o android/key.properties; mostra o SHA-256 e o que '
      'cadastrar no GitHub.';

  static const _guide = 'docs/18-android.md';
  static const _validityDays = '10000';
  static const _passwordVar = 'SHIP_ANDROID_KEYSTORE_PASSWORD';

  @override
  Future<int> run() async {
    if (!Directory(path('android')).existsSync()) {
      fail('o projeto não tem a pasta android '
          '(flutter create --platforms=android .)');
    }
    final props = File(path('android/key.properties'));
    if (props.existsSync()) {
      fail('android/key.properties já existe: o projeto já tem uma chave. '
          'A chave atual é a que os aparelhos instalados aceitam; trocar '
          'obriga todos a desinstalar o app ($_guide, seção 7). Para trocar '
          'mesmo assim, guarde a chave atual e apague o key.properties à mão.');
    }
    _ensureIgnored('android/key.properties');

    final appName = _appName();
    final alias = (argResults!['alias'] as String).trim();
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,40}$').hasMatch(alias)) {
      fail('--alias inválido: $alias (letras, números, _ . -)');
    }
    final dname = (argResults!['dname'] as String?)?.trim() ??
        'CN=${appName.replaceAll(RegExp(r'([,+="<>;\\#])'), r'\$1')}';

    final keystore = File(p.normalize(
        p.absolute(argResults!['keystore'] as String? ?? _defaultKeystore())));
    _ensureOutsideGit(keystore);
    if (keystore.existsSync()) {
      fail('${keystore.path} já existe: nunca sobrescrevo uma chave. Use '
          'outro --keystore.');
    }
    final keytool = _findKeytool();

    out('Chave de release do Android para $appName');
    out('  arquivo: ${keystore.path}');
    out('  alias:   $alias');
    out('  dono:    $dname');
    out('');
    final password = _password();

    keystore.parent.createSync(recursive: true);
    final env = {_passwordVar: password};
    final gen = Process.runSync(
        keytool,
        [
          '-genkeypair',
          '-keystore',
          keystore.path,
          '-storetype',
          'PKCS12',
          '-alias',
          alias,
          '-keyalg',
          'RSA',
          '-keysize',
          '4096',
          '-validity',
          _validityDays,
          '-dname',
          dname,
          '-storepass:env',
          _passwordVar,
          '-keypass:env',
          _passwordVar,
          '-noprompt',
        ],
        environment: env);
    if (gen.exitCode != 0 || !keystore.existsSync()) {
      if (keystore.existsSync()) keystore.deleteSync();
      fail('o keytool falhou (${gen.exitCode}): '
          '${'${gen.stderr}${gen.stdout}'.trim()}');
    }

    final fingerprint = _fingerprint(keytool, keystore, alias, env);

    props.writeAsStringSync('''
# Chave de release do Android (ship android-keygen). NÃO vai para o git.
# Sem este arquivo (como no pipeline) o Gradle usa a chave de debug.
storeFile=${keystore.path.replaceAll(r'\', '/')}
storePassword=${_escape(password)}
keyAlias=$alias
keyPassword=${_escape(password)}
''');

    out('Chave criada: ${keystore.path}');
    out('android/key.properties gravado (fora do git).');
    out('Impressão SHA-256 do certificado:');
    out('  $fingerprint');

    final copied = (argResults!['clipboard'] as bool) && isInteractive()
        ? await copyToClipboard(base64Encode(keystore.readAsBytesSync()))
        : false;
    out('');
    if (copied) {
      out('O .jks em base64 está na área de transferência.');
      out('Cole em GitHub > Settings > Secrets and variables > Actions > '
          'ANDROID_KEYSTORE_BASE64 (crie ou "Update"). Não cole em outro '
          'lugar.');
      waitEnter('Tecle Enter depois de salvar o secret... ');
      await copyToClipboard('');
      out('Área de transferência limpa.');
    } else {
      out('Para o secret ANDROID_KEYSTORE_BASE64, copie o .jks em base64 '
          '(PowerShell):');
      out("  [Convert]::ToBase64String([IO.File]::ReadAllBytes('${keystore.path}')) | Set-Clipboard");
    }

    out('''

No GitHub (Settings > Secrets and variables > Actions):
  ANDROID_KEYSTORE_BASE64    secret    o .jks em base64 (acima)
  ANDROID_KEYSTORE_PASSWORD  secret    a senha que você digitou
  ANDROID_KEY_ALIAS          secret    $alias
  ANDROID_KEY_PASSWORD       secret    a mesma senha
  ANDROID_CERT_SHA256        variável  $fingerprint

Falta:
  1. Guarde o .jks e a senha fora do computador (cofre de senhas e uma cópia
     offline). Sem eles, nenhum aparelho atualiza mais sem desinstalar o app.
     Nunca mande a chave ou a senha por chat, e-mail ou para um agente.''');
    final gradle = _read('android/app/build.gradle.kts') ??
        _read('android/app/build.gradle');
    if (gradle == null || !hasReleaseKeyFallback(gradle)) {
      out('  2. O Gradle ainda não lê o key.properties: $_guide, seção 3.2.');
    } else {
      out('  2. O Gradle já lê o key.properties: flutter build apk --release '
          'sai com esta chave.');
    }
    out('  3. Confira: dart run ship:ship doctor');
    return 0;
  }

  String _appName() {
    if (File(path('ship.yaml')).existsSync()) return config.appName;
    try {
      return ProjectInfo.detect(root).displayNameGuess;
    } on ProjectException catch (e) {
      fail(e.message);
    }
  }

  String _defaultKeystore() {
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        fail('pasta do usuário não encontrada: use --keystore');
    final String base;
    try {
      base = ProjectInfo.detect(root).name;
    } on ProjectException catch (e) {
      fail(e.message);
    }
    return p.join(home, 'chaves-android', '$base-release.jks');
  }

  String? _read(String rel) {
    final f = File(path(rel));
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  /// O key.properties tem a senha em texto: precisa estar no .gitignore.
  void _ensureIgnored(String rel) {
    final ProcessResult r;
    try {
      r = Process.runSync('git', ['check-ignore', '-q', rel],
          workingDirectory: root);
    } on ProcessException {
      fail('git não encontrado: não consigo garantir que $rel fica fora do '
          'git.');
    }
    if (r.exitCode == 1) {
      fail('$rel NÃO está no .gitignore. Acrescente "key.properties" ao '
          'android/.gitignore e rode de novo.');
    }
    if (r.exitCode != 0) {
      fail('não consigo conferir o .gitignore (${r.exitCode}): o projeto '
          'está num repositório git? ${'${r.stderr}'.trim()}');
    }
  }

  /// O .jks não pode ficar dentro do projeto nem de outro repositório git.
  void _ensureOutsideGit(File keystore) {
    if (p.equals(root, keystore.path) || p.isWithin(root, keystore.path)) {
      fail('${keystore.path} está dentro do projeto. A chave fica fora: use '
          '--keystore com outra pasta.');
    }
    var dir = keystore.parent;
    while (!dir.existsSync() && dir.parent.path != dir.path) {
      dir = dir.parent;
    }
    try {
      final r = Process.runSync('git', ['rev-parse', '--show-toplevel'],
          workingDirectory: dir.path);
      if (r.exitCode == 0) {
        fail('${keystore.path} fica dentro do repositório git '
            '${'${r.stdout}'.trim()}. Use uma pasta fora de qualquer '
            'repositório.');
      }
    } on ProcessException {
      // sem git, não há repositório onde a chave possa entrar
    }
  }

  String _password() {
    final fromEnv = Platform.environment[androidPasswordEnv];
    if (fromEnv != null && fromEnv.isNotEmpty) {
      _checkPassword(fromEnv);
      out('Senha: da variável $androidPasswordEnv.');
      return fromEnv;
    }
    if (!isInteractive()) {
      fail('sem terminal para digitar a senha. Rode num terminal, ou defina '
          '$androidPasswordEnv só nesta sessão.');
    }
    out('Senha da chave (mínimo 8 caracteres; vale para o .jks e para a '
        'chave). Ela não aparece enquanto você digita.');
    for (var attempt = 0; attempt < 3; attempt++) {
      final first = readHidden('Senha: ') ?? '';
      final problem = _passwordProblem(first);
      if (problem != null) {
        out(problem);
        continue;
      }
      final second = readHidden('Repita a senha: ') ?? '';
      if (first != second) {
        out('As senhas não conferem.');
        continue;
      }
      return first;
    }
    fail('senha não definida');
  }

  void _checkPassword(String password) {
    final problem = _passwordProblem(password);
    if (problem != null) fail('$androidPasswordEnv: $problem');
  }

  /// O Gradle lê o key.properties em ISO-8859-1: só ASCII visível.
  static String? _passwordProblem(String password) {
    if (password.length < 8) return 'A senha precisa de 8 caracteres ou mais.';
    if (!RegExp(r'^[\x21-\x7E]+$').hasMatch(password)) {
      return 'Use só letras sem acento, números e símbolos, sem espaços.';
    }
    return null;
  }

  /// Barra invertida é escape no .properties.
  static String _escape(String value) => value.replaceAll(r'\', r'\\');

  /// SHA-256 do certificado (DER), no formato do keytool (AA:BB:...).
  String _fingerprint(
      String keytool, File keystore, String alias, Map<String, String> env) {
    final r = Process.runSync(
        keytool,
        [
          '-exportcert',
          '-rfc',
          '-keystore',
          keystore.path,
          '-alias',
          alias,
          '-storepass:env',
          _passwordVar,
        ],
        environment: env);
    final pem = RegExp(
            r'-----BEGIN CERTIFICATE-----([\s\S]+?)-----END CERTIFICATE-----')
        .firstMatch('${r.stdout}');
    if (r.exitCode != 0 || pem == null) {
      fail('chave criada, mas o keytool não exportou o certificado: '
          '${'${r.stderr}'.trim()}. Veja o SHA-256 com: keytool -list -v '
          '-keystore "${keystore.path}" -alias $alias');
    }
    final der = base64Decode(pem[1]!.replaceAll(RegExp(r'\s'), ''));
    return crypto.sha256
        .convert(der)
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(':');
  }

  String _findKeytool() {
    final exe = Platform.isWindows ? 'keytool.exe' : 'keytool';
    final explicit = argResults!['keytool'] as String?;
    if (explicit != null) {
      if (!File(explicit).existsSync()) fail('--keytool não existe: $explicit');
      return explicit;
    }
    final candidates = <String>[
      if (Platform.environment['JAVA_HOME'] case final home?)
        p.join(home, 'bin', exe),
      for (final dir in (Platform.environment['PATH'] ?? '')
          .split(Platform.isWindows ? ';' : ':'))
        if (dir.isNotEmpty) p.join(dir, exe),
      if (Platform.isWindows) ...[
        r'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe',
        if (Platform.environment['LOCALAPPDATA'] case final local?)
          p.join(local, 'Programs', 'Android Studio', 'jbr', 'bin', exe),
      ],
      if (Platform.isMacOS)
        '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool',
      if (Platform.isLinux) '/opt/android-studio/jbr/bin/keytool',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    fail('keytool não encontrado. Ele vem com o Java e com o Android Studio: '
        'defina JAVA_HOME ou use --keytool <caminho>.');
  }
}
