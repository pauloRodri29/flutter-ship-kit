import 'dart:io';

import 'blocker.dart';
import 'downloader.dart';
import 'updater.dart';
import 'validator.dart';

/// Estados para a interface (seção 8 do plano). Cada app monta o seu modal.
sealed class UpdateState {
  const UpdateState();
}

final class UpdateIdle extends UpdateState {
  const UpdateIdle();
}

final class UpdateChecking extends UpdateState {
  const UpdateChecking();
}

final class UpdateUpToDate extends UpdateState {
  final DateTime checkedAt;
  const UpdateUpToDate(this.checkedAt);
}

/// Mixin dos estados que têm motivos de bloqueio.
mixin HasBlockers on UpdateState {
  List<UpdateBlocker> get blockers;

  /// Algum motivo impede seguir.
  bool get isBlocked => blockers.any((b) => b.blocking);

  /// Há avisos que exigem "Estou ciente".
  bool get needsAcknowledgement => blockers.any((b) => !b.blocking);
}

/// Versão nova validada, ainda não baixada.
final class UpdateAvailable extends UpdateState with HasBlockers {
  final UpdateCandidate candidate;
  @override
  final List<UpdateBlocker> blockers;
  const UpdateAvailable(this.candidate, this.blockers);
}

final class UpdateDownloading extends UpdateState {
  final UpdateCandidate candidate;
  final DownloadProgress progress;
  const UpdateDownloading(this.candidate, this.progress);
}

/// Instalador baixado e conferido.
final class UpdateReady extends UpdateState with HasBlockers {
  final UpdateCandidate candidate;
  final File installer;
  @override
  final List<UpdateBlocker> blockers;

  /// Resultado da última tentativa de instalar desta versão, quando ela não
  /// terminou: `canceled` (o usuário cancelou a confirmação do sistema) ou
  /// `permissionRequired` (falta a permissão de instalar). `null`: ainda não
  /// tentou. Só acontece quando a instalação depende do usuário (Android).
  final LaunchResult? lastAttempt;

  const UpdateReady(this.candidate, this.installer, this.blockers,
      {this.lastAttempt});
}

/// O instalador foi entregue ao sistema. Windows: o app está saindo.
/// Android: a confirmação do sistema está aberta.
final class UpdateInstalling extends UpdateState {
  final UpdateCandidate candidate;
  const UpdateInstalling(this.candidate);
}

enum UpdateErrorKind {
  /// Não conseguiu buscar o manifesto (rede, servidor fora).
  network,

  /// Manifesto recusado pela validação de segurança. Nada foi baixado.
  rejected,

  /// O download falhou (o parcial fica para retomar).
  download,

  /// Falhou ao iniciar o instalador.
  install,
}

final class UpdateFailed extends UpdateState {
  final UpdateErrorKind kind;
  final String detail;

  /// Versão em questão, se já havia uma (permite tentar de novo).
  final UpdateCandidate? candidate;
  const UpdateFailed(this.kind, this.detail, {this.candidate});
}
