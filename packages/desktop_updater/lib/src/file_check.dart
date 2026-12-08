import 'dart:io';

import 'package:crypto/crypto.dart';

/// true se [file] existe, tem [size] bytes e SHA-256 igual a [sha256Hex].
Future<bool> fileMatches(File file, int size, String sha256Hex) async {
  if (!await file.exists()) return false;
  if (await file.length() != size) return false;
  return await sha256OfFile(file) == sha256Hex.toLowerCase();
}

Future<String> sha256OfFile(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();
