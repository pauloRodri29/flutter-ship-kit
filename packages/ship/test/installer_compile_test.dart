// O setup.iss gerado compila no Inno Setup (ISCC) com o setup.extra.iss
// incluído: o modelo vazio e um com seções preenchidas. Os acentos do
// setup.extra.iss (UTF-8 com BOM) chegam certos ao instalador.
//
// Precisa do Inno Setup 6 (pulado sem ele). No CI, o ci.yml o instala.
@Tags(['iscc'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:ship/ship.dart';
import 'package:ship/src/commands/setup_commands.dart' show installerValues;
import 'package:ship/src/templates/render.dart';
import 'package:ship/src/templates/windows.dart';
import 'package:test/test.dart';

import 'unit_test.dart' show validYaml;

String? _iscc() {
  final env = Platform.environment;
  for (final base in [
    env['ProgramFiles(x86)'],
    env['ProgramFiles'],
    if (env['LOCALAPPDATA'] case final l?) p.join(l, 'Programs'),
  ]) {
    if (base == null) continue;
    final exe = p.join(base, 'Inno Setup 6', 'ISCC.exe');
    if (File(exe).existsSync()) return exe;
  }
  return null;
}

/// Ícone .ico mínimo (1x1, 32 bits), para o SetupIconFile.
Uint8List _tinyIco() {
  final b = BytesData(70);
  // ICONDIR
  b.u16(0).u16(1).u16(1);
  // ICONDIRENTRY: 1x1, 32 bpp, 48 bytes a partir do byte 22
  b.u8(1).u8(1).u8(0).u8(0).u16(1).u16(32).u32(48).u32(22);
  // BITMAPINFOHEADER (altura dobrada: cor + máscara)
  b.u32(40).u32(1).u32(2).u16(1).u16(32).u32(0).u32(8);
  b.u32(0).u32(0).u32(0).u32(0);
  // pixel BGRA + máscara AND (linha com 4 bytes)
  b.u32(0xFF0000FF).u32(0);
  return b.bytes;
}

class BytesData {
  final ByteData _d;
  int _o = 0;
  BytesData(int size) : _d = ByteData(size);
  BytesData u8(int v) => this.._d.setUint8(_o++, v);
  BytesData u16(int v) {
    _d.setUint16(_o, v, Endian.little);
    _o += 2;
    return this;
  }

  BytesData u32(int v) {
    _d.setUint32(_o, v, Endian.little);
    _o += 4;
    return this;
  }

  Uint8List get bytes => _d.buffer.asUint8List(0, _o);
}

void main() {
  final iscc = _iscc();
  final skip = iscc == null ? 'Inno Setup 6 (ISCC.exe) não encontrado' : false;

  Future<ProcessResult> compile(String extra, {bool expectOk = true}) async {
    final dir = await Directory.systemTemp.createTemp('ship_iss_');
    addTearDown(() => dir.delete(recursive: true));
    final c = ShipConfig.parse(validYaml);
    final values = installerValues(c);
    void write(String rel, List<int> bytes) => File(p.join(dir.path, rel))
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    List<int> bom(String s) => [0xEF, 0xBB, 0xBF, ...utf8.encode(crlf(s))];

    write('installer/setup.iss', bom(render(issTemplate, values)));
    write('installer/$issExtraFile', bom(extra));
    write('windows/runner/resources/app_icon.ico', _tinyIco());
    write('build/windows/x64/runner/Release/${c.binary}.exe', [0x4D, 0x5A]);
    write('docs/manual.pdf', utf8.encode('%PDF-1.4 manual'));

    final r = await Process.run(iscc!, [
      '/Q',
      '/DAppVersion=1.2.3',
      '/DAppBuild=4',
      p.join(dir.path, 'installer', 'setup.iss'),
    ]);
    if (!expectOk) return r;
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    final setups = Directory(p.join(dir.path, 'dist'))
        .listSync()
        .where((f) => f.path.endsWith('-Setup-1.2.3.exe'));
    expect(setups, hasLength(1));
    return r;
  }

  test('erro no setup.extra.iss aparece no ISCC (o arquivo é incluído)',
      () async {
    final r = await compile('[Icons]\nIsto não é uma linha válida\n',
        expectOk: false);
    expect(r.exitCode, isNot(0));
    expect('${r.stdout}${r.stderr}', contains('setup.extra.iss'));
  }, skip: skip);

  test('setup.iss compila com o setup.extra.iss do modelo', () async {
    final c = ShipConfig.parse(validYaml);
    await compile(render(issExtraTemplate, installerValues(c)));
  }, skip: skip);

  test('setup.iss compila com extras preenchidos (acentos, seções repetidas)',
      () async {
    final c = ShipConfig.parse(validYaml);
    await compile('''
${render(issExtraTemplate, installerValues(c))}
[Files]
Source: "..\\docs\\manual.pdf"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\\{#AppName} (manual de instalação)"; Filename: "{app}\\manual.pdf"

[Registry]
Root: HKCU; Subkey: "Software\\Exemplo\\Configuração"; ValueType: string; \\
  ValueName: "Versão"; ValueData: "{#AppVersion}"; Flags: uninsdeletekey
''');
  }, skip: skip);
}
