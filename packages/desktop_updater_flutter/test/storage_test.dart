import 'dart:io';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(
      () async => dir = await Directory.systemTemp.createTemp('kit_storage_'));
  tearDown(() => dir.delete(recursive: true));

  test('grava, relê em outra instância e apaga', () async {
    final file = File('${dir.path}/sub/state.json');
    final a = FileUpdateStorage(file);
    await a.load();
    await a.write('whats_new', {
      'version': '1.1.0',
      'build': 9,
      'notes': ['x']
    });
    expect(File('${file.path}.tmp').existsSync(), isFalse);

    final b = FileUpdateStorage(file);
    await b.load();
    expect(b.read('whats_new'), {
      'version': '1.1.0',
      'build': 9,
      'notes': ['x']
    });
    await b.write('whats_new', null);

    final c = FileUpdateStorage(file);
    await c.load();
    expect(c.read('whats_new'), isNull);
  });

  test('arquivo corrompido: começa do zero', () async {
    final file = File('${dir.path}/state.json')..writeAsStringSync('{quebrado');
    final s = FileUpdateStorage(file);
    await s.load();
    expect(s.read('postpone'), isNull);
    await s.write('postpone', {'a': 1});
    expect(s.read('postpone'), {'a': 1});
  });

  test('WhatsNew.fromJson rejeita formato errado', () {
    expect(WhatsNew.fromJson(null), isNull);
    expect(WhatsNew.fromJson({'version': 1}), isNull);
    expect(
        WhatsNew.fromJson({
          'version': '1.0.0',
          'build': 2,
          'notes': ['a', 3]
        })!
            .notes,
        ['a']);
  });
}
