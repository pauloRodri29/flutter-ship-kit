import 'dart:io';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dataDir: baseDir (Android) no lugar da pasta do sistema', () {
    final base = Directory('${Directory.systemTemp.path}/app_support');
    final s = UpdateSettings(
        appId: 'a',
        dataFolder: 'Demo',
        distRepo: 'o/r',
        version: '1.0.0',
        build: 1,
        baseDir: base);
    expect(s.dataDir.path, '${base.path}${Platform.pathSeparator}Demo');
  });

  test('manifesto por plataforma: Windows version.json, Android o seu', () {
    UpdateSettings settings(List<String> architectures) => UpdateSettings(
        appId: 'a',
        dataFolder: 'Demo',
        distRepo: 'o/r',
        version: '1.0.0',
        build: 1,
        architectures: architectures,
        baseDir: Directory.systemTemp);
    expect(settings(['x64']).manifestName, 'version.json');
    expect(settings(['arm64', 'x64']).manifestName, 'version.json');
    expect(
        settings([androidArchitecture]).manifestName, 'version-android.json');
  });

  group('UPDATE_REHEARSAL_VERSION', () {
    const local = 'http://127.0.0.1:8787';

    test('com ensaio local: vale X.Y.Z+N', () {
      expect(UpdateSettings.rehearsalVersionOf('0.9.0+1', local),
          (version: '0.9.0', build: 1));
      expect(
          UpdateSettings.rehearsalVersionOf(
              ' 1.2.3+45 ', 'http://localhost:8080'),
          (version: '1.2.3', build: 45));
    });

    test('sem ensaio local: ignorada', () {
      expect(UpdateSettings.rehearsalVersionOf('0.9.0+1', ''), isNull);
      expect(
          UpdateSettings.rehearsalVersionOf(
              '0.9.0+1', 'https://github.com/x/y'),
          isNull);
      expect(UpdateSettings.rehearsalVersionOf('0.9.0+1', 'http://10.0.0.5:80'),
          isNull);
    });

    test('formato inválido: ignorada', () {
      for (final v in ['', '0.9.0', '0.9+1', 'v0.9.0+1', '0.9.0+x']) {
        expect(UpdateSettings.rehearsalVersionOf(v, local), isNull, reason: v);
      }
    });
  });
}
