import 'dart:async';
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final payload = List<int>.generate(200 * 1024, (i) => (i * 31) % 256);
  late TestServer server;
  late Directory dir;
  late File target;

  setUp(() async {
    server = await TestServer.start();
    dir = await Directory.systemTemp.createTemp('du_download_');
    target = File('${dir.path}/App-Setup.exe');
  });

  tearDown(() async {
    await server.close();
    await dir.delete(recursive: true);
  });

  InstallerAsset asset(String path, {List<int>? bytes, int? size}) =>
      InstallerAsset(
        url: server.url(path),
        size: size ?? (bytes ?? payload).length,
        sha256: sha256Hex(bytes ?? payload),
      );

  InstallerDownloader downloader({int attempts = 6}) => InstallerDownloader(
        allowHttpForTesting: true,
        maxAttemptsWithoutProgress: attempts,
        delay: (_) async {},
        idleTimeout: const Duration(seconds: 5),
      );

  test('baixa, confere o hash e renomeia o .part', () async {
    server.routes['/a.exe'] = TestServer.file(payload);
    final progress = <double>[];
    final file = await downloader().download(asset('/a.exe'), target,
        onProgress: (p) => progress.add(p.fraction));
    expect(await file.readAsBytes(), payload);
    expect(File('${target.path}.part').existsSync(), isFalse);
    expect(progress.last, 1.0);
  });

  test('retoma de onde parou com Range', () async {
    server.routes['/a.exe'] = TestServer.file(payload);
    await File('${target.path}.part').writeAsBytes(payload.sublist(0, 50000));
    await downloader().download(asset('/a.exe'), target);
    expect(server.requests.single.range, 'bytes=50000-');
    expect(await target.readAsBytes(), payload);
  });

  test('servidor que ignora Range: recomeça do zero sem corromper', () async {
    server.routes['/a.exe'] = TestServer.file(payload, honorRange: false);
    await File('${target.path}.part').writeAsBytes(payload.sublist(0, 50000));
    await downloader().download(asset('/a.exe'), target);
    expect(await target.readAsBytes(), payload);
  });

  test('conexão cai no meio: retoma e completa', () async {
    var calls = 0;
    final full = TestServer.file(payload);
    server.routes['/a.exe'] = (request) async {
      if (++calls == 1) {
        request.response.headers.contentLength = payload.length;
        request.response.add(payload.sublist(0, 70000));
        await request.response.flush();
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      await full(request);
    };
    await downloader().download(asset('/a.exe'), target);
    expect(await target.readAsBytes(), payload);
    expect(server.requests.length, 2);
    expect(server.requests.last.range, startsWith('bytes='));
  });

  test('parcial corrompido: descarta e baixa de novo do zero', () async {
    server.routes['/a.exe'] = TestServer.file(payload);
    await File('${target.path}.part')
        .writeAsBytes(List<int>.filled(50000, 7)); // lixo
    await downloader().download(asset('/a.exe'), target);
    expect(await target.readAsBytes(), payload);
    expect(server.requests.map((r) => r.range), ['bytes=50000-', null]);
  });

  test('conteúdo errado mesmo do zero: erro de integridade', () async {
    final wrong = List<int>.filled(payload.length, 1);
    server.routes['/a.exe'] = TestServer.file(wrong);
    await expectLater(
      downloader().download(asset('/a.exe'), target),
      throwsA(isA<DownloadException>()
          .having((e) => e.failure, 'failure', DownloadFailure.integrity)),
    );
    expect(target.existsSync(), isFalse);
    expect(File('${target.path}.part').existsSync(), isFalse);
  });

  test('servidor manda mais bytes que o esperado: erro de integridade',
      () async {
    server.routes['/a.exe'] = TestServer.file(payload);
    await expectLater(
      downloader().download(asset('/a.exe', size: 1000), target),
      throwsA(isA<DownloadException>()
          .having((e) => e.failure, 'failure', DownloadFailure.integrity)),
    );
  });

  test('404 não fica tentando de novo', () async {
    await expectLater(
      downloader().download(asset('/nao-existe.exe'), target),
      throwsA(isA<DownloadException>()
          .having((e) => e.failure, 'failure', DownloadFailure.httpError)),
    );
    expect(server.requests.length, 1);
  });

  test('500 repetido esgota as tentativas como erro de rede', () async {
    server.routes['/a.exe'] = (r) async {
      r.response.statusCode = 500;
      await r.response.close();
    };
    await expectLater(
      downloader(attempts: 3).download(asset('/a.exe'), target),
      throwsA(isA<DownloadException>()
          .having((e) => e.failure, 'failure', DownloadFailure.network)),
    );
    expect(server.requests.length, 3);
  });

  test('segue redirecionamento mantendo o Range', () async {
    server.routes['/a.exe'] = (r) async {
      r.response.redirect(server.url('/cdn/a.exe'), status: 302);
    };
    server.routes['/cdn/a.exe'] = TestServer.file(payload);
    await File('${target.path}.part').writeAsBytes(payload.sublist(0, 1000));
    await downloader().download(asset('/a.exe'), target);
    expect(server.requests.last.path, '/cdn/a.exe');
    expect(server.requests.last.range, 'bytes=1000-');
    expect(await target.readAsBytes(), payload);
  });

  test('sem o modo de teste, URL http é recusada', () async {
    server.routes['/a.exe'] = TestServer.file(payload);
    await expectLater(
      InstallerDownloader(delay: (_) async {})
          .download(asset('/a.exe'), target),
      throwsA(isA<DownloadException>()
          .having((e) => e.failure, 'failure', DownloadFailure.redirect)),
    );
    expect(server.requests, isEmpty);
  });

  test('cancelar mantém o parcial para retomar', () async {
    final gate = Completer<void>();
    server.routes['/a.exe'] = (r) async {
      r.response.headers.contentLength = payload.length;
      r.response.add(payload.sublist(0, 60000));
      await r.response.flush();
      await gate.future; // segura o resto
    };
    final cancel = CancelToken();
    final future = downloader()
        .download(asset('/a.exe'), target, cancel: cancel, onProgress: (p) {
      if (p.received >= 60000) cancel.cancel();
    });
    await expectLater(future, throwsA(isA<DownloadCancelledException>()));
    gate.complete();
    expect(await File('${target.path}.part').length(), greaterThan(0));
  });

  test('instalador já baixado e íntegro: não baixa de novo', () async {
    await target.writeAsBytes(payload);
    await downloader().download(asset('/a.exe'), target);
    expect(server.requests, isEmpty);
  });
}
