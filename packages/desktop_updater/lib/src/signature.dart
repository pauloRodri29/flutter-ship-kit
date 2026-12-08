import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Verifica a assinatura Ed25519 (base64) gerada por `ship sign`.
class SignatureVerifier {
  final List<SimplePublicKey> _keys;

  SignatureVerifier(List<String> publicKeysB64)
      : _keys = [
          for (final k in publicKeysB64)
            SimplePublicKey(_decode(k), type: KeyPairType.ed25519),
        ] {
    if (_keys.isEmpty) throw ArgumentError('nenhuma chave pública');
  }

  static List<int> _decode(String b64) {
    final bytes = base64.decode(b64.trim());
    if (bytes.length != 32) {
      throw ArgumentError('chave Ed25519 precisa ter 32 bytes');
    }
    return bytes;
  }

  /// true se [signature] (conteúdo do `.sig`) confere com alguma chave.
  Future<bool> verify(List<int> bytes, String signature) async {
    final List<int> sig;
    try {
      sig = base64.decode(signature.trim());
    } on FormatException {
      return false;
    }
    if (sig.length != 64) return false;
    final algo = Ed25519();
    for (final key in _keys) {
      if (await algo.verify(bytes, signature: Signature(sig, publicKey: key))) {
        return true;
      }
    }
    return false;
  }
}
