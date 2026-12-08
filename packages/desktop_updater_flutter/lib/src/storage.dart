import 'dart:convert';
import 'dart:developer';
import 'dart:io';

/// Onde o controlador guarda o pouco que precisa entre aberturas do app:
/// adiamentos ("Lembrar mais tarde") e as notas para "Novidades".
///
/// O padrão é [FileUpdateStorage] (um JSON na pasta do kit). Troque se o app
/// preferir guardar no próprio banco (Hive, SharedPreferences...).
abstract class UpdateStorage {
  /// Carrega o que estiver gravado. Chamado uma vez no `start`.
  Future<void> load();

  Object? read(String key);

  /// Grava e garante que chegou ao disco (o app pode fechar logo depois).
  Future<void> write(String key, Object? value);
}

/// Em memória (testes, ou para não guardar nada).
class MemoryUpdateStorage implements UpdateStorage {
  final Map<String, Object?> values;
  MemoryUpdateStorage([Map<String, Object?>? initial]) : values = {...?initial};

  @override
  Future<void> load() async {}

  @override
  Object? read(String key) => values[key];

  @override
  Future<void> write(String key, Object? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

/// JSON em [file]. Arquivo corrompido é ignorado (começa do zero).
class FileUpdateStorage implements UpdateStorage {
  final File file;
  Map<String, Object?> _values = {};
  FileUpdateStorage(this.file);

  @override
  Future<void> load() async {
    try {
      if (!await file.exists()) return;
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, dynamic>) _values = json;
    } catch (e) {
      log('desktop_updater_flutter: estado ilegível em ${file.path}: $e');
      _values = {};
    }
  }

  @override
  Object? read(String key) => _values[key];

  @override
  Future<void> write(String key, Object? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    await file.parent.create(recursive: true);
    // Grava num temporário e troca: um desligamento no meio não corrompe.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(_values), flush: true);
    await tmp.rename(file.path);
  }
}
