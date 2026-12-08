/// Código dos motivos gerados pelo kit a partir dos critérios do projeto
/// (os do motor, como bateria e disco, estão em `BlockerCodes`).
abstract final class KitBlockerCodes {
  /// Critério de aceite não atendido.
  /// data: {'id': 'fila_vazia', 'label': '...', 'message': '...'}
  /// `blocking: false` = só pede "Estou ciente".
  static const criterion = 'criterion';
}
