import 'package:ship/src/mobile_build.dart';
import 'package:test/test.dart';

void main() {
  group('AppVersion', () {
    final v = AppVersion.parse('1.0.0+8')!;

    test('cada tipo sobe um número e o build sempre', () {
      expect('${v.bump('patch')}', '1.0.1+9');
      expect('${v.bump('minor')}', '1.1.0+9');
      expect('${v.bump('major')}', '2.0.0+9');
      expect('${v.bump('build')}', '1.0.0+9');
      expect('${AppVersion.parse('1.2.3+4')!.bump('minor')}', '1.3.0+5');
    });

    test('sem +N o build é 0; formato errado é null', () {
      expect('${AppVersion.parse('1.2.3')}', '1.2.3+0');
      expect(AppVersion.parse('v1.2.3'), isNull);
      expect(AppVersion.parse('1.2'), isNull);
    });

    test('typeTo e compareName', () {
      expect(v.typeTo(AppVersion.parse('1.0.3')!), 'patch');
      expect(v.typeTo(AppVersion.parse('1.4.0')!), 'minor');
      expect(v.typeTo(AppVersion.parse('3.0.0')!), 'major');
      expect(v.typeTo(AppVersion.parse('1.0.0')!), 'build');
      expect(v.compareName(AppVersion.parse('0.9.9+99')!), greaterThan(0));
      expect(v.compareName(AppVersion.parse('1.0.0+1')!), 0);
    });

    test('próxima release Windows: o PATCH seguinte se X.Y.Z já saiu', () {
      // Build de teste 0.0.3+4 com a v0.0.3 já publicada para Windows.
      final built = AppVersion.parse('0.0.3+4')!;
      expect(built.windowsPrepareFloor(published: true), '0.0.4');
      expect(built.windowsPrepareFloor(published: false), '0.0.3');
    });
  });

  group('assinatura do Android', () {
    test('padrão do flutter create (kts) é debug', () {
      expect(usesDebugSigning('''
android {
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}'''), isTrue);
    });

    test('groovy com debug é debug', () {
      expect(usesDebugSigning('''
buildTypes {
    release {
        signingConfig signingConfigs.debug
    }
}'''), isTrue);
    });

    test('signingConfigs.release antes não esconde o buildTypes com debug', () {
      // O tool/release.dart do transfer olhava só o PRIMEIRO "release {".
      expect(usesDebugSigning('''
signingConfigs {
    release {
        keyAlias keystoreProperties['keyAlias']
    }
}
buildTypes {
    release {
        signingConfig signingConfigs.debug
    }
}'''), isTrue);
    });

    test('keystore de release não é debug', () {
      expect(usesDebugSigning('''
signingConfigs {
    create("release") {
        keyAlias = keystoreProperties["keyAlias"] as String
    }
}
buildTypes {
    getByName("release") {
        signingConfig = signingConfigs.getByName("release")
    }
}'''), isFalse);
    });
  });

  group('histórico', () {
    final from = AppVersion.parse('1.0.0+8')!;
    final next = from.bump('patch');
    final entry = historyEntry(
        from: from,
        next: next,
        type: 'patch',
        format: 'apk',
        date: '09/12/2026',
        reason: 'Cores novas',
        changes: ['Tema', 'Bordas']);

    test('entrada com motivo, alterações, números mantidos e build', () {
      expect(entry, startsWith('### 1.0.1+9 — 09/12/2026\n'));
      expect(entry, contains('**Motivo:** Cores novas'));
      expect(entry, contains('- Tema\n- Bordas'));
      expect(entry, contains('MINOR 0: mantido'));
      expect(entry, endsWith('**Build:** apk, a partir de 1.0.0+8 (patch).'));
    });

    test('cria o histórico e marca a versão atual', () {
      final text = insertHistoryEntry(
          history: null,
          projectName: 'demo',
          entry: entry,
          next: next,
          date: '09/12/2026');
      expect(registeredVersion(text), '1.0.1+9');
      expect(text, contains('$versionsHeading\n\n### 1.0.1+9'));
      expect(text, endsWith('(patch).\n'));
    });

    test('a mais nova fica no topo; CRLF é mantido', () {
      final first = insertHistoryEntry(
              history: null,
              projectName: 'demo',
              entry: entry,
              next: next,
              date: '09/12/2026')
          .replaceAll('\n', '\r\n');
      final newer = next.bump('minor');
      final text = insertHistoryEntry(
          history: first,
          projectName: 'demo',
          entry: '### $newer — 10/12/2026\n\nnova',
          next: newer,
          date: '10/12/2026');
      expect(text, isNot(contains(RegExp(r'[^\r]\n'))));
      expect(
          text.indexOf('### 1.1.0+10'), lessThan(text.indexOf('### 1.0.1+9')));
      expect(registeredVersion(text), '1.1.0+10');
    });

    test('histórico do transfer (mesmo formato) é aceito', () {
      const transfer = '# Histórico\n\n'
          'Versão atual do app: **1.1.1+3** de **01/12/2026**\n\n'
          '## Versões\n\n### 1.1.1+3 — 01/12/2026\n\nantiga\n';
      expect(registeredVersion(transfer), '1.1.1+3');
      final text = insertHistoryEntry(
          history: transfer,
          projectName: 'transfer',
          entry: '### 1.1.2+4 — 09/12/2026',
          next: AppVersion.parse('1.1.2+4')!,
          date: '09/12/2026');
      expect(text, contains('### 1.1.2+4 — 09/12/2026\n\n### 1.1.1+3'));
    });
  });

  test('nome do arquivo: aceita exibição, recusa o que quebra', () {
    expect(artifactBaseError('Amorim PCP'), isNull);
    expect(artifactBaseError('Transferência_2'), isNull);
    expect(artifactBaseError('  '), 'nome vazio');
    expect(artifactBaseError('a/b'), contains('"/"'));
    expect(artifactBaseError('app+x'), contains('"+"'));
    expect(artifactBaseError('app.'), contains('ponto'));
    expect(artifactBaseError('x' * 81), contains('80'));
  });

  group('arquivos', () {
    final v = AppVersion.parse('1.0.1+9')!;

    test('nome com projeto e versão; abi no split', () {
      expect(artifactName('demo', v, 'apk'), 'demo-1.0.1+9.apk');
      expect(abiOf('app-arm64-v8a-release.apk'), 'arm64-v8a');
      expect(abiOf('app-release.apk'), isNull);
      expect(artifactName('demo', v, 'apk', abi: 'arm64-v8a'),
          'demo-1.0.1+9-arm64-v8a.apk');
    });

    test('tag não casa com o v*.*.* do workflow Windows', () {
      final tag = buildTag(buildFormats['apk']!, v);
      expect(tag, 'android/1.0.1+9');
      expect(tag, isNot(startsWith('v')));
      expect(buildTag(buildFormats['ipa']!, v), 'ios/1.0.1+9');
    });

    test('.gitignore: acrescenta uma vez, mantém CRLF', () {
      expect(ignoreOutputDir(null, 'release-project'),
          startsWith('# Builds geradas'));
      final added = ignoreOutputDir('build/\r\n', 'release-project')!;
      expect(
          added,
          'build/\r\n\r\n# Builds geradas pelo ship build '
          '(docs/17 do kit)\r\n/release-project/\r\n');
      expect(ignoreOutputDir(added, 'release-project'), isNull);
      expect(ignoreOutputDir('release-project/\n', 'release-project'), isNull);
    });
  });
}
