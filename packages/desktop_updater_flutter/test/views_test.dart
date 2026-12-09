import 'dart:convert';
import 'dart:io';

import 'package:desktop_updater_flutter/desktop_updater_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Controlador falso: só o que as visões leem. Sem widget, sem motor.
class _Fake implements UpdateController {
  @override
  UpdateState state = const UpdateIdle();
  @override
  UpdateCandidate? candidate;
  @override
  bool installing = false;
  @override
  String? lastError;
  @override
  String? failedStep;
  @override
  bool canPostpone = true;
  @override
  String installedVersion = '1.0.0';
  @override
  int installedBuild = 8;
  @override
  List<CriterionState> criteriaStates = const [];
  @override
  bool acknowledged = false;
  @override
  int? countdown;
  @override
  bool enabled = true;
  @override
  bool hasUpdate = false;
  @override
  bool modalOpen = false;
  @override
  ManualCheck manualCheck = ManualCheck.idle;
  final fixing = <String>{};

  final calls = <String>[];

  @override
  bool isFixing(String id) => fixing.contains(id);
  @override
  Future<void> runFix(String id) async => calls.add('fix:$id');
  @override
  void setAcknowledged(bool value) => calls.add('ack:$value');
  @override
  Future<void> download() async => calls.add('download');
  @override
  Future<void> install() async => calls.add('install');
  @override
  Future<void> retry() async => calls.add('retry');
  @override
  void postpone() => calls.add('postpone');
  @override
  void openModal() => calls.add('openModal');
  @override
  Future<void> checkForUpdates() async => calls.add('check');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UpdateCandidate _candidate(
    {List<String> notes = const ['Nota 1'],
    List<Map<String, String>> warnings = const []}) {
  final manifest = UpdateManifest.parse(utf8.encode(jsonEncode({
    'schema': 1,
    'app_id': 'com.example.demo',
    'channel': 'stable',
    'version': '1.1.0',
    'build': 9,
    'urgency': 'normal',
    'min_supported_version': null,
    'published_at': '2026-12-08T12:00:00.000Z',
    'installers': {
      'x64': {
        'url': 'https://github.com/dono/dist/releases/download/v1.1.0/A.exe',
        'size': 10,
        'sha256': '0' * 64,
      },
    },
    'notes': notes,
    'warnings': warnings,
  })));
  return UpdateCandidate(
    manifest: manifest,
    architecture: 'x64',
    installer: manifest.installers['x64']!,
    belowMinimum: false,
  );
}

UpdateCriterion _criterion(String id, {CriterionAction? fix}) =>
    UpdateCriterion(
        id: id, label: 'Rótulo $id', check: () async => Criterion.pass(), fix: fix);

void main() {
  final t = UpdateTexts.pt(appName: 'Demo');
  late _Fake c;
  setUp(() => c = _Fake());

  UpdateModalView modal() => UpdateModalView.from(c, t);

  group('modal: botão principal', () {
    test('disponível: Baixar', () {
      c.state = UpdateAvailable(_candidate(), const []);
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
        c.state = UpdateAvailable(_candidate(), [UpdateBlocker(code)]);
        expect(modal().primary!.onTap, isNull);
      });
    }

    test('outro bloqueio não impede baixar', () {
      c.state = UpdateAvailable(
          _candidate(), const [UpdateBlocker(BlockerCodes.lowBattery)]);
      expect(modal().primary!.onTap, isNotNull);
    });

    test('pronto: Atualizar agora; bloqueado ou sem ciência = desabilitado',
        () {
      final cand = _candidate();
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
      c.state = UpdateAvailable(_candidate(), const []);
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
      c.state = UpdateReady(_candidate(), File('x'), const []);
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
      c.state = UpdateAvailable(_candidate(), const []);
      final s = modal().secondary!;
      expect(s.label, t.updateLater);
      expect(s.primary, isFalse);
      s.onTap!();
      expect(c.calls, ['postpone']);

      c.state = UpdateUpToDate(DateTime(2026));
      expect(modal().secondary!.label, t.close);
    });

    test('obrigatório: sem secundário e subtítulo próprio', () {
      c.state = UpdateAvailable(_candidate(), const []);
      c.canPostpone = false;
      final v = modal();
      expect(v.secondary, isNull);
      expect(v.required, isTrue);
      expect(v.subtitle, t.requiredSubtitle);
    });
  });

  group('modal: status', () {
    test('ordem: instalando > erro > estado', () {
      c.state = UpdateDownloading(_candidate(), const DownloadProgress(1, 2));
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
      c.state = UpdateReady(_candidate(), File('x'), const []);
      expect(modal().status.text, t.downloaded);
      c.state = UpdateAvailable(_candidate(), const []);
      expect(modal().status, isA<UpdateStatusNone>());
      c.state = UpdateInstalling(_candidate());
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
      c.candidate = _candidate(warnings: [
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
    });
  });

  group('modal: checklist', () {
    test('sem bloqueios: null', () {
      c.state = UpdateAvailable(_candidate(), const []);
      expect(modal().checklist, isNull);
    });

    test('motor sem critérios; ciência quando algum não bloqueia', () {
      c.state = UpdateAvailable(_candidate(), const [
        UpdateBlocker(KitBlockerCodes.criterion,
            data: {'id': 'x', 'label': 'X'}),
        UpdateBlocker(BlockerCodes.lowBattery,
            data: {'current': 10, 'required': 30}),
        UpdateBlocker(BlockerCodes.releaseWarningCheck, blocking: false),
      ]);
      final ch = modal().checklist!;
      expect(ch.title, t.beforeUpdate);
      expect([for (final l in ch.engine) (l.tone, l.icon)], [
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
          _candidate(), const [UpdateBlocker(BlockerCodes.lowBattery)]);
      expect(modal().checklist!.acknowledge, isNull);
    });

    test('critérios: texto, tom e correção só quando bloqueia', () {
      final fix = CriterionAction('Sincronizar', () async {});
      c.state = UpdateAvailable(_candidate(),
          const [UpdateBlocker(KitBlockerCodes.criterion)]);
      c.criteriaStates = [
        CriterionState(_criterion('ok', fix: fix), Criterion.pass()),
        CriterionState(_criterion('ruim', fix: fix), Criterion.fail('3 envios')),
        CriterionState(
            _criterion('ciente', fix: fix), Criterion.acknowledge('aviso')),
        CriterionState(_criterion('sem_fix'), Criterion.fail('')),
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
      c.state = UpdateAvailable(_candidate(),
          const [UpdateBlocker(KitBlockerCodes.criterion)]);
      c.criteriaStates = [
        CriterionState(
            _criterion('ruim', fix: CriterionAction('Sync', () async {})),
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
      expect(f.versionText, t.versionLabel('1.0.0'));
      expect(f.action, isA<UpdateFooterHidden>());
    });

    test('disponível: rótulo por estado e pulsa com o modal fechado', () {
      c.hasUpdate = true;
      c.state = UpdateAvailable(_candidate(), const []);
      var a = footer().action as UpdateFooterAvailable;
      expect((a.label, a.pulsing, a.percent), (t.available, true, null));
      a.onTap();
      expect(c.calls, ['openModal']);

      c.modalOpen = true;
      c.state = UpdateDownloading(_candidate(), const DownloadProgress(1, 4));
      a = footer().action as UpdateFooterAvailable;
      expect((a.label, a.pulsing, a.percent),
          (t.downloadingPercent(25), false, 25));

      c.state = UpdateReady(_candidate(), File('x'), const []);
      expect((footer().action as UpdateFooterAvailable).label,
          t.readyToInstall);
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
  });
}
