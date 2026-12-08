// Confere o InstallerDownloader contra o CDN real do GitHub Releases:
// redirecionamento github.com → assets, Range (206) e hash depois de retomar.
//
//   dart run tool/github_cdn_check.dart [url-de-asset-público]
import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';

Future<void> main(List<String> args) async {
  final url = Uri.parse(args.isNotEmpty
      ? args.first
      : 'https://github.com/cli/cli/releases/download/v2.40.0/gh_2.40.0_checksums.txt');
  final dir = await Directory.systemTemp.createTemp('du_cdn_');
  try {
    // 1. Baixa inteiro só para descobrir tamanho e hash de referência.
    final client = HttpClient();
    final res = await (await client.getUrl(url)).close();
    final full = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    client.close();
    final ref = File('${dir.path}/ref')..writeAsBytesSync(full);
    final asset = InstallerAsset(
        url: url, size: full.length, sha256: await sha256OfFile(ref));
    stdout.writeln('referência: ${full.length} bytes, ${asset.sha256}');

    // 2. Simula queda: metade já baixada, retoma pelo downloader.
    final target = File('${dir.path}/asset.bin');
    File('${target.path}.part').writeAsBytesSync(full.sublist(0, full.length ~/ 2));
    var first = -1;
    await InstallerDownloader().download(asset, target, onProgress: (p) {
      if (first < 0) first = p.received;
    });
    final resumed = first == full.length ~/ 2;
    stdout.writeln('retomou de $first bytes (Range ${resumed ? 'respeitado' : 'ignorado, baixou do zero'})');
    stdout.writeln(await fileMatches(target, asset.size, asset.sha256)
        ? 'OK: hash confere'
        : 'FALHA: hash não confere');
  } finally {
    await dir.delete(recursive: true);
  }
}
