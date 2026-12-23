import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/services.dart';

/// Ponte com o código Android do pacote (canal
/// `desktop_updater_flutter/android`). Fora do Android não é usada.
class AndroidInstaller {
  const AndroidInstaller([this._channel = _default]);

  static const _default = MethodChannel('desktop_updater_flutter/android');
  final MethodChannel _channel;

  /// O app pode instalar pacotes ("Instalar apps desconhecidos"). Antes do
  /// Android 8 a permissão é global e responde `true`.
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  /// Abre a tela do sistema para o usuário permitir a instalação. Responde
  /// `false` se não conseguiu abrir.
  Future<bool> openInstallSettings() async =>
      await _channel.invokeMethod<bool>('openInstallSettings') ?? false;

  /// Abre a confirmação do Android para instalar [apk] por cima do app.
  /// Termina quando o usuário decide; em geral o sistema encerra o app ao
  /// instalar, e a resposta `installed` nem chega. Falha = exceção.
  Future<LaunchResult> install(File apk) async {
    final raw = await _channel
        .invokeMethod<String>('install', {'path': apk.absolute.path});
    return switch (raw) {
      'installed' => LaunchResult.installed,
      'canceled' => LaunchResult.canceled,
      'permissionRequired' => LaunchResult.permissionRequired,
      _ => throw StateError('resposta inesperada do Android: $raw'),
    };
  }

  /// Bytes livres no volume de [path]. `null` se não conseguiu ler.
  Future<int?> freeDiskBytes(String path) async {
    try {
      return await _channel.invokeMethod<int>('freeDiskBytes', {'path': path});
    } on PlatformException {
      return null;
    }
  }
}

/// Launcher do motor para o Android: entrega o `.apk` à sessão do
/// `PackageInstaller`. A instalação depende de o usuário tocar em
/// **Instalar**: o app não sai sozinho e a urgência crítica não tem contagem.
class AndroidInstallerLauncher extends InstallerLauncher {
  final AndroidInstaller installer;
  const AndroidInstallerLauncher([this.installer = const AndroidInstaller()]);

  @override
  bool get requiresUserConfirmation => true;

  @override
  Future<LaunchResult> run(File installer, List<String> arguments) =>
      this.installer.install(installer);
}
