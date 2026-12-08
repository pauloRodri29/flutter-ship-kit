/// Motivo que impede (ou exige confirmação para) baixar ou instalar.
///
/// O pacote não tem textos: o app traduz pelo [code] e usa [data] nos
/// parâmetros da mensagem.
class UpdateBlocker {
  final String code;

  /// `false` = não impede, mas o operador precisa confirmar ("Estou ciente").
  final bool blocking;
  final Map<String, Object?> data;

  const UpdateBlocker(this.code, {this.blocking = true, this.data = const {}});

  @override
  String toString() => 'UpdateBlocker($code, blocking: $blocking, $data)';
}

/// Códigos gerados pelo pacote. O app cria os seus (ex.: `pending_sync`,
/// `task_in_progress`).
abstract final class BlockerCodes {
  static const lowBattery = 'low_battery';
  static const meteredConnection = 'metered_connection';
  static const lowDiskSpace = 'low_disk_space';

  /// O manifesto tem aviso de nível `check`.
  static const releaseWarningCheck = 'release_warning_check';
}
