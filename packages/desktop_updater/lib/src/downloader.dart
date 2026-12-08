import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'file_check.dart';
import 'manifest.dart';

class DownloadProgress {
  final int received;
  final int total;
  const DownloadProgress(this.received, this.total);
  double get fraction => total == 0 ? 0 : received / total;
}

enum DownloadFailure {
  /// O servidor respondeu com erro definitivo (ex.: 404).
  httpError,

  /// Tamanho ou SHA-256 não conferem, mesmo baixando do zero.
  integrity,

  /// Esgotou as tentativas por falha de rede.
  network,

  /// Redirecionamento inseguro ou em excesso.
  redirect,
}

class DownloadException implements Exception {
  final DownloadFailure failure;
  final String detail;
  const DownloadException(this.failure, this.detail);
  @override
  String toString() => 'DownloadException(${failure.name}): $detail';
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
}

class CancelToken {
  bool _cancelled = false;
  final _listeners = <void Function()>[];
  bool get isCancelled => _cancelled;
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  void _onCancel(void Function() l) => _listeners.add(l);
  void _remove(void Function() l) => _listeners.remove(l);
}

/// Baixa o instalador com retomada (HTTP Range) e confere tamanho e SHA-256.
///
/// O arquivo parcial fica em `<destino>.part` e sobrevive a queda de rede,
/// suspensão e reinício do app: o próximo download continua de onde parou.
/// Usa um `HttpClient` próprio, sem cabeçalhos nem `baseUrl` da API do app.
class InstallerDownloader {
  final HttpClient Function() _clientFactory;
  final Future<void> Function(Duration) _delay;
  final int maxAttemptsWithoutProgress;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final Duration idleTimeout;
  final bool allowHttpForTesting;

  InstallerDownloader({
    HttpClient Function()? clientFactory,
    Future<void> Function(Duration)? delay,
    this.maxAttemptsWithoutProgress = 6,
    this.initialBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(minutes: 1),
    this.idleTimeout = const Duration(seconds: 45),
    this.allowHttpForTesting = false,
  })  : _clientFactory = clientFactory ?? HttpClient.new,
        _delay = delay ?? Future.delayed;

  Future<File> download(
    InstallerAsset asset,
    File target, {
    void Function(DownloadProgress)? onProgress,
    CancelToken? cancel,
  }) async {
    if (await fileMatches(target, asset.size, asset.sha256)) return target;

    final part = File('${target.path}.part');
    await part.parent.create(recursive: true);
    var restartedFromZero = false;
    var failures = 0;

    while (true) {
      if (cancel?.isCancelled ?? false)
        throw const DownloadCancelledException();

      var offset = await part.exists() ? await part.length() : 0;
      if (offset > asset.size) {
        await part.delete();
        offset = 0;
      }

      if (offset < asset.size) {
        final before = offset;
        try {
          await _fetch(asset, part, offset, onProgress, cancel);
          failures = 0;
        } on DownloadCancelledException {
          rethrow;
        } on DownloadException {
          rethrow;
        } on Object catch (e) {
          // Rede: tenta de novo. Só conta falha se não avançou nada.
          final now = await part.exists() ? await part.length() : 0;
          failures = now > before ? 1 : failures + 1;
          if (failures >= maxAttemptsWithoutProgress) {
            throw DownloadException(DownloadFailure.network, '$e');
          }
          await _delay(_backoff(failures));
          continue;
        }
      }

      if (await fileMatches(part, asset.size, asset.sha256)) {
        if (await target.exists()) await target.delete();
        return part.rename(target.path);
      }

      // Conteúdo errado: descarta e baixa do zero uma única vez.
      await part.delete();
      if (restartedFromZero) {
        throw const DownloadException(
            DownloadFailure.integrity, 'tamanho ou SHA-256 não conferem');
      }
      restartedFromZero = true;
    }
  }

  Duration _backoff(int failures) {
    final ms = initialBackoff.inMilliseconds * pow(2, failures - 1);
    return Duration(milliseconds: min(ms.toInt(), maxBackoff.inMilliseconds));
  }

  Future<void> _fetch(
    InstallerAsset asset,
    File part,
    int offset,
    void Function(DownloadProgress)? onProgress,
    CancelToken? cancel,
  ) async {
    final client = _clientFactory()
      ..connectionTimeout = const Duration(seconds: 30)
      ..userAgent = 'desktop_updater';
    void abort() => client.close(force: true);
    cancel?._onCancel(abort);
    IOSink? sink;
    try {
      final response = await _openFollowingRedirects(client, asset.url, offset);

      final FileMode mode;
      switch (response.statusCode) {
        case HttpStatus.partialContent:
          final start = _contentRangeStart(response);
          if (start != offset) {
            await response.drain<void>();
            await part.delete();
            throw StateError('Content-Range inesperado (início $start)');
          }
          mode = FileMode.append;
        case HttpStatus.ok:
          // Servidor ignorou o Range: recomeça do zero.
          offset = 0;
          mode = FileMode.write;
        case HttpStatus.requestedRangeNotSatisfiable:
          await response.drain<void>();
          await part.delete();
          throw StateError('Range recusado, recomeçando');
        default:
          await response.drain<void>();
          final code = response.statusCode;
          if (code >= 400 && code < 500 && code != 408 && code != 429) {
            throw DownloadException(
                DownloadFailure.httpError, 'HTTP $code em ${asset.url}');
          }
          throw HttpException('HTTP $code');
      }

      final out = sink = part.openWrite(mode: mode);
      var received = offset;
      onProgress?.call(DownloadProgress(received, asset.size));
      await for (final chunk in response.timeout(idleTimeout)) {
        if (cancel?.isCancelled ?? false) {
          throw const DownloadCancelledException();
        }
        received += chunk.length;
        if (received > asset.size) {
          await out.close();
          sink = null;
          await part.delete();
          throw const DownloadException(
              DownloadFailure.integrity, 'arquivo maior que o esperado');
        }
        out.add(chunk);
        onProgress?.call(DownloadProgress(received, asset.size));
      }
      await out.flush();
    } on Object {
      if (cancel?.isCancelled ?? false)
        throw const DownloadCancelledException();
      rethrow;
    } finally {
      await sink?.close();
      cancel?._remove(abort);
      client.close(force: true);
    }
  }

  /// Segue até 5 redirecionamentos à mão, para manter o `Range` e exigir
  /// HTTPS em cada salto (GitHub redireciona para o CDN de assets).
  Future<HttpClientResponse> _openFollowingRedirects(
      HttpClient client, Uri url, int offset) async {
    var current = url;
    for (var hop = 0; hop <= 5; hop++) {
      if (!(current.scheme == 'https' ||
          (allowHttpForTesting && current.scheme == 'http'))) {
        throw DownloadException(
            DownloadFailure.redirect, 'URL não HTTPS: $current');
      }
      final request = await client.getUrl(current)
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final response = await request.close();
      if (!response.isRedirect) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>();
      if (location == null) break;
      current = current.resolve(location);
    }
    throw const DownloadException(
        DownloadFailure.redirect, 'redirecionamentos demais');
  }

  static int? _contentRangeStart(HttpClientResponse response) {
    final value = response.headers.value(HttpHeaders.contentRangeHeader);
    final match = RegExp(r'^bytes (\d+)-').firstMatch(value ?? '');
    return match == null ? null : int.parse(match.group(1)!);
  }
}
