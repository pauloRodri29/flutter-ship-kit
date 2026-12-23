/// Critérios de aceite e etapas da atualização: o contrato entre o kit e
/// cada projeto.
///
/// O kit não sabe o que é banco, fila ou tarefa. Cada projeto diz:
/// - **o que precisa estar certo** para instalar ([UpdateCriterion]);
/// - **o que fazer** antes de instalar e antes de fechar ([UpdateSteps]).
///
/// Sem nenhum critério, nada do projeto bloqueia. Guia:
/// docs/12-criterios-de-aceite.md do kit.
library;

/// Resultado de um critério.
enum CriterionStatus {
  /// Aceito: não impede a instalação.
  pass,

  /// Recusado: impede a instalação até mudar.
  fail,

  /// Não impede, mas exige marcar "Estou ciente" (algo que o usuário precisa
  /// saber, ex.: itens que continuam guardados depois de atualizar).
  acknowledge,
}

class CriterionResult {
  final CriterionStatus status;

  /// O que mostrar no modal (obrigatório em [fail] e [acknowledge]).
  final String? message;

  const CriterionResult._(this.status, this.message);

  bool get passed => status == CriterionStatus.pass;
  bool get blocks => status == CriterionStatus.fail;

  @override
  String toString() => '$status${message == null ? '' : ': $message'}';
}

/// Atalhos para devolver o resultado de um `check`.
///
/// ```dart
/// check: () async => fila.isEmpty
///     ? Criterion.pass()
///     : Criterion.fail('${fila.length} envios pendentes'),
/// ```
abstract final class Criterion {
  static CriterionResult pass() =>
      const CriterionResult._(CriterionStatus.pass, null);

  static CriterionResult fail(String message) =>
      CriterionResult._(CriterionStatus.fail, message);

  static CriterionResult acknowledge(String message) =>
      CriterionResult._(CriterionStatus.acknowledge, message);
}

/// Ação que resolve um critério recusado (botão no modal), ex.: "Sincronizar
/// agora".
class CriterionAction {
  final String Function() _label;
  final Future<void> Function() run;

  /// Também roda sozinha (no máximo a cada 2 min) enquanto o critério estiver
  /// recusado e houver versão nova esperando.
  final bool auto;

  CriterionAction(String label, this.run, {this.auto = false})
      : _label = (() => label);

  /// Texto lido na hora de mostrar (app que troca de idioma aberto):
  /// `CriterionAction.of(() => 'sync_now'.tr(), fila.enviar)`.
  CriterionAction.of(String Function() label, this.run, {this.auto = false})
      : _label = label;

  String get label => _label();
}

/// Uma condição que precisa ser verdadeira para instalar.
class UpdateCriterion {
  /// Identificador único (minúsculo, sem espaço), ex.: `fila_vazia`.
  final String id;

  final String? _fixedLabel;

  /// Texto lido na hora de mostrar (use no lugar de `label` em app que troca
  /// de idioma aberto): `labelOf: () => 'fila_vazia'.tr()`.
  final String Function()? labelOf;

  /// O que precisa estar certo, em linguagem do usuário. Aparece no
  /// checklist do modal ("Nenhum envio pendente").
  String get label => labelOf?.call() ?? _fixedLabel ?? id;

  /// Verifica agora. Deve ser rápido e sem efeito colateral. Lançou exceção
  /// ou passou de [timeout] = recusado (seguro por padrão).
  final Future<CriterionResult> Function() check;

  /// Botão para resolver quando recusado (opcional).
  final CriterionAction? fix;

  final Duration timeout;

  /// Informe [label] (texto fixo) OU [labelOf] (texto lido na hora).
  UpdateCriterion({
    required this.id,
    String? label,
    this.labelOf,
    required this.check,
    this.fix,
    this.timeout = const Duration(seconds: 5),
  })  : _fixedLabel = label,
        assert(RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(id),
            'id do critério: minúsculo, sem espaço (ex.: fila_vazia)'),
        assert(
            (label == null) != (labelOf == null), 'informe label OU labelOf');
}

/// Resultado de um critério na última avaliação (para o checklist).
class CriterionState {
  final UpdateCriterion criterion;
  final CriterionResult result;
  const CriterionState(this.criterion, this.result);
}

/// Um passo executado em volta da instalação.
class UpdateStep {
  final String Function() _label;
  final Future<void> Function() run;
  UpdateStep(String label, this.run) : _label = (() => label);

  /// Texto lido na hora de mostrar (app que troca de idioma aberto).
  UpdateStep.of(String Function() label, this.run) : _label = label;

  /// Aparece no erro se falhar ("Backup do banco").
  String get label => _label();
}

/// Etapas executadas em ordem.
class UpdateSteps {
  /// Depois que todos os critérios passaram, antes de abrir o instalador
  /// (ex.: backup). Se uma falhar, a instalação NÃO segue e o modal mostra o
  /// erro com "Tentar novamente".
  final List<UpdateStep> beforeInstall;

  /// Com o instalador já aberto, antes de o app fechar (ex.: fechar o
  /// banco). Todas juntas têm até 10 s; erro em uma não impede as outras.
  ///
  /// **Não roda no Android:** lá o app não fecha sozinho e o usuário pode
  /// cancelar a instalação, e o app segue aberto. Grave em disco o que for
  /// preciso em [beforeInstall], sem fechar nada.
  final List<UpdateStep> beforeExit;

  UpdateSteps({this.beforeInstall = const [], this.beforeExit = const []});
}

/// Etapa de [UpdateSteps.beforeInstall] que falhou.
class UpdateStepException implements Exception {
  final String step;
  final Object error;
  const UpdateStepException(this.step, this.error);
  @override
  String toString() => '$step: $error';
}

/// Informações do aparelho para os critérios do kit. Sem informar, o critério
/// correspondente não bloqueia (bom para desktops).
class UpdateDeviceInfo {
  /// Bateria (0–100) e se está carregando: abaixo do mínimo da urgência
  /// (30%, ou 15% na crítica) sem carregador, não instala.
  final Future<int?> Function()? batteryPercent;
  final Future<bool?> Function()? charging;

  /// Conexão limitada (4G): a urgência `normal` espera o Wi-Fi para baixar.
  final Future<bool?> Function()? metered;

  /// Espaço livre ≥ 3× o instalador (padrão: ligado).
  final bool checkDiskSpace;

  const UpdateDeviceInfo({
    this.batteryPercent,
    this.charging,
    this.metered,
    this.checkDiskSpace = true,
  });
}
