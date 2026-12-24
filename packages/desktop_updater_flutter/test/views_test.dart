import 'dart:io';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_controller.dart';

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');
  late FakeController c;
  setUp(() => c = FakeController());

  UpdateModalView modal() => UpdateModalView.from(c, t);

  group('Android (instalação confirmada pelo usuário)', () {
    test('instalando: pede para confirmar; aviso de reabrir o app', () {
      c.installRequiresUserConfirmation = true;
      c.state = UpdateInstalling(fakeCandidate());
      final v = modal();
      expect(v.status, isA<UpdateStatusInstalling>());
      expect(v.status.text, t.confirmInstall);
      expect(v.restartNotice, t.reopenNotice);
      expect(v.primary, isNull);
    });

    test('sem permissão: Permitir; cancelada: Atualizar agora com aviso', () {
      c.installRequiresUserConfirmation = true;
      c.state = UpdateReady(fakeCandidate(), File('x.apk'), const [],
          lastAttempt: LaunchResult.permissionRequired);
      var v = modal();
      expect((v.status as UpdateStatusReady).attempt,
          LaunchResult.permissionRequired);
      expect(v.status.text, t.installPermissionNeeded);
      v.primary!.onTap!();
      expect(c.calls, ['allowInstall']);

      c.state = UpdateReady(fakeCandidate(), File('x.apk'), const [],
          lastAttempt: LaunchResult.canceled);
      v = modal();
      expect(v.status.text, t.installCanceled);
      expect(v.primary!.label, t.updateNow);
    });

    test('Windows: textos de sempre', () {
      c.state = UpdateInstalling(fakeCandidate());
      expect(modal().status.text, t.installing);
      expect(modal().restartNotice, t.restartNotice);
    });
  });

  group('modal: botão principal', () {
    test('disponível: Baixar', () {
      c.state = UpdateAvailable(fakeCandidate(), const []);
      final p = modal().primary!;
      expect(p.label, t.download);
      expect(p.enabled, isTrue);
      p.onTap!();
      expect(c.calls, ['download']);
    });

    for (final code in [
      BlockerCodes.meteredConnection,
      BlockerCodes.lowDiskSpace,
    ]) {
      test('Baixar desabilitado com $code bloqueando', () {
        c.state = UpdateAvailable(fakeCandidate(), [UpdateBlocker(code)]);
        expect(modal().primary!.onTap, isNull);
      });
    }

    test('outro bloqueio não impede baixar', () {
      c.state = UpdateAvailable(
          fakeCandidate(), const [UpdateBlocker(BlockerCodes.lowBattery)]);
      expect(modal().primary!.onTap, isNotNull);
    });

    test('pronto: Atualizar agora; bloqueado ou sem ciência = desabilitado',
        () {
      final cand = fakeCandidate();
      final file = File('x.exe');
      c.state = UpdateReady(cand, file, const []);
      final ok = modal().primary!;
      expect(ok.label, t.updateNow);
      ok.onTap!();
      expect(c.calls, ['install']);

      c.state = UpdateReady(cand, file, const [UpdateBlocker('x')]);
      expect(modal().primary!.onTap, isNull);

      c.state =
          UpdateReady(cand, file, const [UpdateBlocker('x', blocking: false)]);
      expect(modal().primary!.onTap, isNull);
      c.acknowledged = true;
      expect(modal().primary!.onTap, isNotNull);
    });

    test('erro do controlador ou do motor: Tentar de novo', () {
      c.state = UpdateAvailable(fakeCandidate(), const []);
      c.lastError = 'boom';
      expect(modal().primary!.label, t.retry);

      c.lastError = null;
      c.state = const UpdateFailed(UpdateErrorKind.network, 'x');
      final p = modal().primary!;
      expect(p.label, t.retry);
      p.onTap!();
      expect(c.calls, ['retry']);
    });

    test('ocupado instalando: nenhum botão', () {
      c.state = UpdateReady(fakeCandidate(), File('x'), const []);
      c.installing = true;
      expect(modal().primary, isNull);
      expect(modal().secondary, isNull);
    });

    test('verificando ou em dia: sem principal', () {
      expect(modal().primary, isNull);
      c.state = UpdateUpToDate(DateTime(2026));
      expect(modal().primary, isNull);
    });
  });

  group('modal: secundário e obrigatório', () {
    test('Atualizar depois; Fechar quando em dia', () {
      c.state = UpdateAvailable(fakeCandidate(), const []);
      final s = modal().secondary!;
      expect(s.label, t.updateLater);
      expect(s.primary, isFalse);
      s.onTap!();
      expect(c.calls, ['postpone']);

      c.state = UpdateUpToDate(DateTime(2026));
      expect(modal().secondary!.label, t.close);
    });

    test('obrigatório: sem secundário e subtítulo próprio', () {
      c.state = UpdateAvailable(fakeCandidate(), const []);
      c.canPostpone = false;
      final v = modal();
      expect(v.secondary, isNull);
      expect(v.required, isTrue);
      expect(v.subtitle, t.requiredSubtitle);

      // urgent que esgotou os adiamentos: "o prazo acabou", não "obrigatória".
      c.policy = const UrgencyPolicies().urgent;
      expect(modal().subtitle, t.postponeExpiredSubtitle);
      expect(modal().secondary, isNull);
      // critical continua "obrigatória".
      c.policy = const UrgencyPolicies().critical;
      expect(modal().subtitle, t.requiredSubtitle);
    });
  });

  group('modal: status', () {
    test('ordem: instalando > erro > estado', () {
      c.state =
          UpdateDownloading(fakeCandidate(), const DownloadProgress(1, 2));
      c.lastError = 'x';
      c.installing = true;
      expect(modal().status, isA<UpdateStatusInstalling>());

      c.installing = false;
      c.failedStep = 'backup';
      final e = modal().status as UpdateStatusError;
      expect(e.text, t.stepFailed('backup'));
      expect(e.failedStep, 'backup');
      expect(e.rejected, isFalse);

      c.failedStep = null;
      expect(modal().status.text, t.error);

      c.lastError = null;
      final d = modal().status as UpdateStatusDownloading;
      expect(d.percent, 50);
      expect(d.fraction, 0.5);
      expect(d.text, '${t.downloading} 50%');
    });

    test('cada estado do motor', () {
      expect(modal().status, isA<UpdateStatusChecking>());
      c.state = const UpdateChecking();
      expect(modal().status.text, t.checking);
      c.state = UpdateUpToDate(DateTime(2026));
      expect(modal().status, isA<UpdateStatusUpToDate>());
      c.state = UpdateReady(fakeCandidate(), File('x'), const []);
      expect(modal().status.text, t.downloaded);
      c.state = UpdateAvailable(fakeCandidate(), const []);
      expect(modal().status, isA<UpdateStatusNone>());
      c.state = UpdateInstalling(fakeCandidate());
      expect(modal().status, isA<UpdateStatusInstalling>());
      c.state = const UpdateFailed(UpdateErrorKind.rejected, 'x');
      final r = modal().status as UpdateStatusError;
      expect((r.rejected, r.text), (true, t.invalid));
    });
  });

  group('modal: versões, notas e contagem', () {
    test('sem candidato: sem versões nem notas', () {
      final v = modal();
      expect((v.current, v.next, v.releaseNotes), (null, null, null));
      expect(v.countdown, isNull);
    });

    test('com candidato', () {
      c.candidate = fakeCandidate(warnings: [
        {'level': 'info', 'text': 'i'},
        {'level': 'action_required', 'text': 'a'},
        {'level': 'check', 'text': 'c'},
      ]);
      c.state = UpdateAvailable(c.candidate!, const []);
      c.countdown = 30;
      final v = modal();
      expect(v.current!.value, '1.0.0+8');
      expect(v.next!.value, '1.1.0+9');
      expect(v.next!.label, t.newVersion);
      expect(v.releaseNotes!.notes, ['Nota 1']);
      expect(v.countdown, t.countdown(30));
      expect([
        for (final w in v.releaseNotes!.warnings) (w.text, w.tone, w.icon)
      ], [
        ('i', UpdateTone.info, UpdateIconKind.info),
        ('a', UpdateTone.warning, UpdateIconKind.warning),
        ('c', UpdateTone.warning, UpdateIconKind.check),
      ]);
      // Sem versões puladas: só a nova, sem bloco de anteriores.
      final notes = v.releaseNotes!;
      expect(notes.versions.single.isNew, isTrue);
      expect(notes.versions.single.title, t.versionNotesTitle('1.1.0'));
      expect(notes.previous, isEmpty);
      expect((notes.previousTitle, notes.changesSince, notes.urgencyNotice),
          (null, null, null));
    });

    test('versões puladas: histórico, urgência e check só leitura', () {
      c.candidate = fakeCandidate(history: [
        {
          'version': '1.0.5',
          'urgency': 'urgent',
          'notes': ['n105'],
          'warnings': [],
        },
        {
          'version': '1.0.2',
          'urgency': 'critical',
          'notes': ['n102'],
          'warnings': [
            {'level': 'check', 'text': 'confira'},
          ],
        },
      ]);
      c.state = UpdateAvailable(c.candidate!, const []);
      final notes = modal().releaseNotes!;
      expect([for (final v in notes.versions) (v.version, v.isNew)],
          [('1.1.0', true), ('1.0.5', false), ('1.0.2', false)]);
      expect(notes.previous.map((v) => v.notes.single), ['n105', 'n102']);
      expect(notes.previousTitle, t.previousVersionsTitle(2));
      expect(notes.changesSince, t.changesSince('1.0.0'));

      final old = notes.versions.last;
      expect((old.urgency, old.urgencyLabel, old.tone),
          (UpdateUrgency.critical, 'Crítica', UpdateTone.danger));
      expect(old.warnings.single.icon, UpdateIconKind.warning);
      expect(notes.versions.first.urgencyLabel, isNull);

      expect(notes.urgencyNotice!.text,
          t.urgencyRaisedBy(UpdateUrgency.critical, '1.0.2'));
      expect(notes.urgencyNotice!.tone, UpdateTone.danger);
      expect(c.candidate!.urgency, UpdateUrgency.critical);
    });

    test('textos do histórico em inglês e trocáveis', () {
      final en = UpdateTexts.en();
      expect(en.previousVersionsTitle(2), 'Previous versions (2)');
      expect(en.urgencyLabel(UpdateUrgency.urgent), 'Urgent');
      final own = t.copyWith(changesSince: (v) => 'Desde $v');
      expect(own.changesSince('1.0.0'), 'Desde 1.0.0');
      expect(own.versionNotesTitle('2.0.0'), t.versionNotesTitle('2.0.0'));
    });
  });

  group('modal: checklist', () {
    test('sem bloqueios: null', () {
      c.state = UpdateAvailable(fakeCandidate(), const []);
      expect(modal().checklist, isNull);
    });

    test('motor sem critérios; ciência quando algum não bloqueia', () {
      c.state = UpdateAvailable(fakeCandidate(), const [
        UpdateBlocker(KitBlockerCodes.criterion,
            data: {'id': 'x', 'label': 'X'}),
        UpdateBlocker(BlockerCodes.lowBattery,
            data: {'current': 10, 'required': 30}),
        UpdateBlocker(BlockerCodes.releaseWarningCheck, blocking: false),
      ]);
      final ch = modal().checklist!;
      expect(ch.title, t.beforeUpdate);
      expect([
        for (final l in ch.engine) (l.tone, l.icon)
      ], [
        (UpdateTone.danger, UpdateIconKind.blocked),
        (UpdateTone.warning, UpdateIconKind.info),
      ]);
      final ack = ch.acknowledge!;
      expect(ack.value, isFalse);
      ack.onChanged(true);
      expect(c.calls, ['ack:true']);
    });

    test('só bloqueantes: sem ciência', () {
      c.state = UpdateAvailable(
          fakeCandidate(), const [UpdateBlocker(BlockerCodes.lowBattery)]);
      expect(modal().checklist!.acknowledge, isNull);
    });

    test('critérios: texto, tom e correção só quando bloqueia', () {
      final fix = CriterionAction('Sincronizar', () async {});
      c.state = UpdateAvailable(
          fakeCandidate(), const [UpdateBlocker(KitBlockerCodes.criterion)]);
      c.criteriaStates = [
        CriterionState(fakeCriterion('ok', fix: fix), Criterion.pass()),
        CriterionState(
            fakeCriterion('ruim', fix: fix), Criterion.fail('3 envios')),
        CriterionState(
            fakeCriterion('ciente', fix: fix), Criterion.acknowledge('aviso')),
        CriterionState(fakeCriterion('sem_fix'), Criterion.fail('')),
      ];
      final [ok, ruim, ciente, semFix] = modal().checklist!.criteria;

      expect((ok.line.text, ok.line.tone, ok.line.icon, ok.fix),
          ('Rótulo ok', UpdateTone.success, UpdateIconKind.pass, null));
      expect((ruim.line.text, ruim.line.tone, ruim.line.icon),
          ('Rótulo ruim: 3 envios', UpdateTone.danger, UpdateIconKind.fail));
      expect(ruim.fix!.label, 'Sincronizar');
      ruim.fix!.onTap!();
      expect(c.calls, ['fix:ruim']);
      expect((ciente.line.text, ciente.line.tone, ciente.fix),
          ('Rótulo ciente: aviso', UpdateTone.warning, null));
      expect((semFix.line.text, semFix.fix), ('Rótulo sem_fix', null));
    });

    test('correção em andamento: rótulo "running" e carregando', () {
      c.state = UpdateAvailable(
          fakeCandidate(), const [UpdateBlocker(KitBlockerCodes.criterion)]);
      c.criteriaStates = [
        CriterionState(
            fakeCriterion('ruim', fix: CriterionAction('Sync', () async {})),
            Criterion.fail('x')),
      ];
      c.fixing.add('ruim');
      final fix = modal().checklist!.criteria.single.fix!;
      expect((fix.label, fix.loading, fix.onTap, fix.enabled),
          (t.running, true, null, false));
    });
  });

  group('rodapé', () {
    UpdateFooterView footer() => UpdateFooterView.from(c, t);

    test('desligado: só a versão', () {
      c.enabled = false;
      final f = footer();
      expect(f.versionText, t.versionLabel('1.0.0+8'));
      expect((f.version, f.build), ('1.0.0', 8));
      expect(f.action, isA<UpdateFooterHidden>());
    });

    test('versionFormat vale igual para modal e rodapé', () {
      final semBuild = t.copyWith(versionFormat: (v, _) => v);
      c.candidate = fakeCandidate();
      c.state = UpdateAvailable(c.candidate!, const []);
      final m = UpdateModalView.from(c, semBuild);
      expect((m.current!.value, m.next!.value), ('1.0.0', '1.1.0'));
      expect(UpdateFooterView.from(c, semBuild).versionText, 'Versão 1.0.0');
    });

    test('disponível: rótulo por estado e pulsa com o modal fechado', () {
      c.hasUpdate = true;
      c.state = UpdateAvailable(fakeCandidate(), const []);
      var a = footer().action as UpdateFooterAvailable;
      expect((a.label, a.pulsing, a.percent), (t.available, true, null));
      a.onTap();
      expect(c.calls, ['openModal']);

      c.modalOpen = true;
      c.state =
          UpdateDownloading(fakeCandidate(), const DownloadProgress(1, 4));
      a = footer().action as UpdateFooterAvailable;
      expect((a.label, a.pulsing, a.percent),
          (t.downloadingPercent(25), false, 25));

      c.state = UpdateReady(fakeCandidate(), File('x'), const []);
      expect(
          (footer().action as UpdateFooterAvailable).label, t.readyToInstall);
    });

    test('verificação manual: texto, tom e ação só em idle', () {
      final expected = {
        ManualCheck.idle: (t.checkUpdate, UpdateTone.neutral, true),
        ManualCheck.checking: (t.checkingShort, UpdateTone.neutral, false),
        ManualCheck.upToDate: (t.upToDateShort, UpdateTone.success, false),
        ManualCheck.failed: (t.checkFailed, UpdateTone.danger, false),
      };
      for (final MapEntry(:key, :value) in expected.entries) {
        c.manualCheck = key;
        final m = footer().action as UpdateFooterManualCheck;
        expect((m.text, m.tone, m.onCheck != null), value, reason: '$key');
      }
      c.manualCheck = ManualCheck.idle;
      (footer().action as UpdateFooterManualCheck).onCheck!();
      expect(c.calls, ['check']);
    });
  });

  test('novidades', () {
    var closed = 0;
    final v = WhatsNewView.from(
        const WhatsNew(version: '1.1.0', build: 9, notes: ['a', 'b']),
        t,
        () => closed++);
    expect(v.title, t.whatsNewTitle('1.1.0'));
    expect(v.subtitle, t.whatsNewSubtitle);
    expect(v.notes, ['a', 'b']);
    expect(v.close.label, t.gotIt);
    v.close.onTap!();
    expect(closed, 1);
    expect(v.versions.single.notes, ['a', 'b']);
    expect((v.previousTitle, v.changesSince), (null, null));
  });

  test('novidades com versões puladas e formato salvo antigo', () {
    const w = WhatsNew(
      version: '1.2.0',
      build: 12,
      notes: ['nova'],
      previousVersion: '1.0.0',
      history: [
        WhatsNewVersion(version: '1.1.0', notes: ['pulada']),
      ],
    );
    final back = WhatsNew.fromJson(w.toJson())!;
    expect(back.previousVersion, '1.0.0');
    expect(back.history.single.version, '1.1.0');

    final v = WhatsNewView.from(back, t, () {});
    expect(v.versions.map((e) => e.version), ['1.2.0', '1.1.0']);
    expect(v.previous.single.notes, ['pulada']);
    expect(v.previousTitle, t.previousVersionsTitle(1));
    expect(v.changesSince, t.changesSince('1.0.0'));

    final legacy = WhatsNew.fromJson({
      'version': '1.1.0',
      'build': 9,
      'notes': ['x'],
    })!;
    expect(legacy.previousVersion, isNull);
    expect(legacy.history, isEmpty);
  });
}
