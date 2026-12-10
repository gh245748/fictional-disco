import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/certificates.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/projection.dart';

const _today = LocalDay(2026, 12, 5);

TimeEntry _e(int daysAgo, int seconds, {bool prior = false, String id = 's'}) {
  final d = _today.addDays(-daysAgo);
  final start = DateTime.utc(d.year, d.month, d.day, 12);
  return TimeEntry(
    id: 'e$daysAgo-$seconds-${prior ? 'p' : 'm'}',
    skillId: id,
    startedAt: start,
    endedAt: start.add(Duration(seconds: seconds)),
    offsetMinutes: 180,
    seconds: seconds,
    source: prior ? EntrySource.prior : EntrySource.manual,
    pomodoros: 0,
  );
}

const _p60x7 = Pace(minutesPerDay: 60, daysPerWeek: 7);

void main() {
  test('Pace.weeklySeconds', () {
    expect(const Pace(minutesPerDay: 30, daysPerWeek: 5).weeklySeconds, 9000);
  });

  group('daysToReach', () {
    test('whole days, rounded up', () {
      expect(daysToReach(3600, _p60x7), 1);
      expect(
        daysToReach(36000, const Pace(minutesPerDay: 30, daysPerWeek: 5)),
        28,
      );
    });
    test('nothing needed is 0 days', () {
      expect(daysToReach(0, _p60x7), 0);
    });
  });

  group('forwardMilestones', () {
    test('from zero', () {
      final ms = forwardMilestones(currentXp: 0, pace: _p60x7, today: _today);
      expect(ms.first.kind, MilestoneKind.level);
      expect(ms.first.level, 2);
      expect(ms.first.label, 'Sv. 2 · ${thresholdSeconds(2) ~/ 3600} saat');
      expect(ms.any((m) => m.certificate == CertificateKind.cirak), isTrue);
      expect(ms.any((m) => m.certificate == CertificateKind.kalfa), isTrue);
      final usta = ms.singleWhere((m) => m.certificate == CertificateKind.usta);
      expect(usta.label, 'İcazetname · 1000 saat');
      expect(usta.daysAway, 1000);
      expect(usta.date, _today.addDays(1000));
      expect(usta.tooFar, isFalse);
      expect(ms.where((m) => m.kind == MilestoneKind.hiddenTier), isEmpty);
      final days = [for (final m in ms) m.daysAway];
      expect(days, [...days]..sort());
    });

    test('earned certificates are skipped', () {
      final ms = forwardMilestones(
        currentXp: thresholdSeconds(30),
        pace: _p60x7,
        today: _today,
      );
      expect(ms.any((m) => m.certificate == CertificateKind.cirak), isFalse);
      expect(ms.first.level, 31);
    });

    test('next level that is a certificate level is shown once', () {
      final ms = forwardMilestones(
        currentXp: thresholdSeconds(24),
        pace: _p60x7,
        today: _today,
      );
      expect(ms.first.certificate, CertificateKind.cirak);
      expect(
        ms.where((m) => m.xpSeconds == thresholdSeconds(25)),
        hasLength(1),
      );
    });

    test('next level label is level and hours', () {
      final ms = forwardMilestones(
        currentXp: thresholdSeconds(32),
        pace: _p60x7,
        today: _today,
      );
      // Sv. 33 starts at 238461 s.
      expect(thresholdSeconds(33), 238461);
      expect(ms.first.label, 'Sv. 33 · 66 saat');
    });

    test('hidden tier only from 99', () {
      final at99 = forwardMilestones(
        currentXp: thresholdSeconds(99),
        pace: _p60x7,
        today: _today,
      );
      expect(at99, hasLength(1));
      expect(at99.single.kind, MilestoneKind.hiddenTier);
      expect(at99.single.tier, HiddenTier.cinar);
      expect(at99.single.label, '2.500 saat');
      final below = forwardMilestones(
        currentXp: thresholdSeconds(99) - 1,
        pace: _p60x7,
        today: _today,
      );
      expect(below.where((m) => m.kind == MilestoneKind.hiddenTier), isEmpty);
    });

    test('only the next hidden tier shows', () {
      final ms = forwardMilestones(
        currentXp: hiddenTierThresholdSeconds(HiddenTier.cinar),
        pace: _p60x7,
        today: _today,
      );
      expect(ms.single.tier, HiddenTier.zumruduanka);
    });

    test('everything earned leaves nothing after Efsane', () {
      final ms = forwardMilestones(
        currentXp: hiddenTierThresholdSeconds(HiddenTier.efsane),
        pace: _p60x7,
        today: _today,
      );
      expect(ms, isEmpty);
    });

    test('too far', () {
      final ms = forwardMilestones(
        currentXp: 0,
        pace: const Pace(minutesPerDay: 5, daysPerWeek: 1),
        today: _today,
      );
      final usta = ms.singleWhere((m) => m.certificate == CertificateKind.usta);
      expect(usta.date, isNull);
      expect(usta.tooFar, isTrue);
    });
  });

  group('startingPace', () {
    test('8 working days of 45 min in 28 days', () {
      final entries = [for (var i = 0; i < 8; i++) _e(27 - i * 3, 2700)];
      final p = startingPace('s', entries, _today, 0);
      expect(p.daysPerWeek, 2);
      expect(p.minutesPerDay, 45);
      expect(p.fromHistory, isTrue);
    });
    test('no entries: the default, not from history', () {
      final p = startingPace('s', const [], _today, 0);
      expect(p.minutesPerDay, 30);
      expect(p.daysPerWeek, 5);
      expect(p.fromHistory, isFalse);
    });
    test('older than 28 days is ignored', () {
      final p = startingPace('s', [_e(28, 3600), _e(40, 3600)], _today, 0);
      expect(p.minutesPerDay, 30);
      expect(p.daysPerWeek, 5);
      expect(p.fromHistory, isFalse);
      final inside = startingPace('s', [_e(27, 3600)], _today, 0);
      expect(inside.daysPerWeek, 1);
      expect(inside.minutesPerDay, 15);
      expect(inside.fromHistory, isTrue);
    });
    test('a dormant skill (older history only) is not from history', () {
      final p = startingPace(
        's',
        [for (var i = 30; i < 60; i++) _e(i, 3600)],
        _today,
        0,
      );
      expect(p.fromHistory, isFalse);
      expect(p.minutesPerDay, 30);
      expect(p.daysPerWeek, 5);
    });
    test('prior entries and other skills are ignored', () {
      final p = startingPace(
        's',
        [_e(1, 3600, prior: true), _e(2, 3600, id: 'other')],
        _today,
        0,
      );
      expect(p.minutesPerDay, 30);
      expect(p.daysPerWeek, 5);
      expect(p.fromHistory, isFalse);
    });
    test('a young skill: the window starts at its first tracked day', () {
      // 7 days old (6 days ago through today), 4 working days of 60 min:
      // 4 days a week, 60 min each.
      final entries = [_e(6, 3600), _e(4, 3600), _e(2, 3600), _e(0, 3600)];
      final p = startingPace('s', entries, _today, 0);
      expect(p.daysPerWeek, 4);
      expect(p.minutesPerDay, 60);
      // A prior entry before it does not stretch the window.
      final withPrior = startingPace(
        's',
        [...entries, _e(20, 36000, prior: true)],
        _today,
        0,
      );
      expect(withPrior.daysPerWeek, 4);
      expect(withPrior.minutesPerDay, 60);
    });
    test('a young skill with 14 days of history', () {
      // 14 days, 6 working days of 30 min: 3 days a week of 30 min.
      final entries = [for (var i = 0; i < 6; i++) _e(13 - i * 2, 1800)];
      final p = startingPace('s', entries, _today, 0);
      expect(p.daysPerWeek, 3);
      expect(p.minutesPerDay, 30);
    });
    test('over 240 min a day raises the days first', () {
      // 12 days old, 2 working days, 1626 min in all: 1 day a week would be
      // 949 min; 4 days a week is 237 -> 235 min.
      final p = startingPace('s', [_e(11, 96360), _e(0, 1200)], _today, 0);
      expect(p.daysPerWeek, 4);
      expect(p.minutesPerDay, 235);
      expect(p.weeklySeconds, closeTo(1626 * 60 * 7 / 12, 3600));
    });
    test('clamped to the slider ranges', () {
      final heavy = [for (var i = 0; i < 28; i++) _e(i, 6 * 3600)];
      final p = startingPace('s', heavy, _today, 0);
      expect(p.daysPerWeek, 7);
      expect(p.minutesPerDay, 240);
      final light = startingPace('s', [_e(27, 60)], _today, 0);
      expect(light.daysPerWeek, 1);
      expect(light.minutesPerDay, 5);
    });
  });

  group('paceComparison', () {
    const current = Pace(minutesPerDay: 30, daysPerWeek: 5);
    test('equal paces', () {
      expect(
        paceComparison(
          currentXp: 0,
          chosen: current,
          current: current,
          today: _today,
        ),
        'Bu, şu anki tempon.',
      );
    });
    test('within 5 percent counts as equal', () {
      expect(
        paceComparison(
          currentXp: 0,
          chosen: const Pace(minutesPerDay: 30, daysPerWeek: 5),
          current: const Pace(minutesPerDay: 31, daysPerWeek: 5),
          today: _today,
        ),
        'Bu, şu anki tempon.',
      );
    });
    test('double pace, months', () {
      // Çıraklık: 122343 s. At 30x5 = 9000 s/week -> 96 days; double -> 48.
      // Use a far target for a clean month count instead.
      final xp = thresholdSeconds(25) - 36000; // 36000 s to go
      // current 9000/wk -> 28 days; chosen 18000/wk -> 14 days; diff 14 days.
      expect(
        paceComparison(
          currentXp: xp,
          chosen: const Pace(minutesPerDay: 60, daysPerWeek: 5),
          current: current,
          today: _today,
        ),
        'Şu anki tempona göre 14 gün erken',
      );
    });
    test('months from 60 days', () {
      // 25 -> 99 target? Use xp so Çıraklık is 120 days away at the
      // current pace and 60 at double: diff 60 days = 2 months.
      final xp = thresholdSeconds(25) - 120 * 1800 * 5 ~/ 7;
      final cur = const Pace(minutesPerDay: 30, daysPerWeek: 5);
      final msg = paceComparison(
        currentXp: xp,
        chosen: const Pace(minutesPerDay: 60, daysPerWeek: 5),
        current: cur,
        today: _today,
      );
      expect(msg, 'Şu anki tempona göre 2 ay erken');
    });
    test('half pace is later', () {
      final xp = thresholdSeconds(25) - 36000;
      expect(
        paceComparison(
          currentXp: xp,
          chosen: const Pace(minutesPerDay: 15, daysPerWeek: 5),
          current: current,
          today: _today,
        ),
        'Şu anki tempona göre 28 gün geç',
      );
    });
    test('null at pace 0', () {
      expect(
        paceComparison(
          currentXp: 0,
          chosen: const Pace(minutesPerDay: 0, daysPerWeek: 5),
          current: current,
          today: _today,
        ),
        isNull,
      );
      expect(
        paceComparison(
          currentXp: 0,
          chosen: current,
          current: const Pace(minutesPerDay: 30, daysPerWeek: 0),
          today: _today,
        ),
        isNull,
      );
    });
    test('targets Sv. 99 once every earlier certificate is earned', () {
      final xp = thresholdSeconds(50);
      final msg = paceComparison(
        currentXp: xp,
        chosen: const Pace(minutesPerDay: 60, daysPerWeek: 7),
        current: const Pace(minutesPerDay: 30, daysPerWeek: 7),
        today: _today,
      );
      expect(msg, endsWith('ay erken'));
    });
  });

  test('panelsPerYear', () {
    expect(panelsPerYear(_p60x7), 7);
    expect(panelsPerYear(const Pace(minutesPerDay: 25, daysPerWeek: 1)), 0);
  });

  group('backwardNeed', () {
    final date = _today.addDays(99);
    test('7 days a week', () {
      final n = backwardNeed(
        currentXp: 0,
        targetXp: thresholdSeconds(25),
        today: _today,
        date: date,
        daysPerWeek: 7,
      );
      expect(n.dailySeconds, (thresholdSeconds(25) / 100 / 60).ceil() * 60);
      expect(n.daysPerWeek, 7);
      expect(n.weeklySeconds, n.dailySeconds * 7);
      expect(n.hard, isFalse);
      expect(n.alreadyReached, isFalse);
    });
    test('5 days a week', () {
      final n = backwardNeed(
        currentXp: 0,
        targetXp: thresholdSeconds(25),
        today: _today,
        date: date,
        daysPerWeek: 5,
      );
      expect(
        n.dailySeconds,
        (thresholdSeconds(25) * 7 / 5 / 100 / 60).ceil() * 60,
      );
      expect(n.weeklySeconds, n.dailySeconds * 5);
    });
    test('already reached', () {
      final n = backwardNeed(
        currentXp: thresholdSeconds(25),
        targetXp: thresholdSeconds(25),
        today: _today,
        date: date,
        daysPerWeek: 7,
      );
      expect(n.alreadyReached, isTrue);
      expect(n.hard, isFalse);
    });
    test('1000 h in 10 days is hard', () {
      final n = backwardNeed(
        currentXp: 0,
        targetXp: thresholdSeconds(99),
        today: _today,
        date: _today.addDays(9),
        daysPerWeek: 7,
      );
      expect(n.hard, isTrue);
    });
    test('a date today or in the past counts as one day', () {
      final n = backwardNeed(
        currentXp: 0,
        targetXp: 3600,
        today: _today,
        date: _today.addDays(-3),
        daysPerWeek: 7,
      );
      expect(n.dailySeconds, 3600);
    });
  });

  test('planWeekdaysFor spreads the days over the week (1 = Monday)', () {
    expect(planWeekdaysFor(1), {1});
    expect(planWeekdaysFor(2), {2, 4});
    expect(planWeekdaysFor(3), {1, 3, 5});
    expect(planWeekdaysFor(4), {1, 2, 4, 5});
    expect(planWeekdaysFor(5), {1, 2, 3, 4, 5});
    expect(planWeekdaysFor(6), {1, 2, 3, 4, 5, 6});
    // Every day is the empty set, as on the goal plan screen.
    expect(planWeekdaysFor(7), isEmpty);
  });

  group('trial', () {
    test('rows at 1 ay, 6 ay, 1 yıl, 5 yıl', () {
      final rows = trialRows(
        priorSeconds: 0,
        pace: const Pace(minutesPerDay: 30, daysPerWeek: 7),
      );
      expect(
        [for (final r in rows) r.horizon],
        ['1 ay', '6 ay', '1 yıl', '5 yıl'],
      );
      final year = rows[2];
      expect(year.totalSeconds, 365 * 1800);
      expect(year.level, levelForXp(365 * 1800));
      expect(rows[0].totalSeconds, 30 * 1800);
      expect(rows[3].totalSeconds, 1826 * 1800);
    });
    test('prior hours are the starting point', () {
      final rows = trialRows(priorSeconds: 3600000, pace: _p60x7);
      expect(rows.first.totalSeconds, 3600000 + 30 * 3600);
      expect(rows.first.level, 99);
    });
    test('first certificate date', () {
      final d = trialFirstCertificateDate(
        priorSeconds: 0,
        pace: _p60x7,
        today: _today,
      );
      expect(d, _today.addDays(daysToReach(thresholdSeconds(25), _p60x7)));
    });
    test('first certificate date skips earned ones, null when none left', () {
      expect(
        trialFirstCertificateDate(
          priorSeconds: thresholdSeconds(25),
          pace: _p60x7,
          today: _today,
        ),
        _today.addDays(
          daysToReach(thresholdSeconds(50) - thresholdSeconds(25), _p60x7),
        ),
      );
      expect(
        trialFirstCertificateDate(
          priorSeconds: thresholdSeconds(99),
          pace: _p60x7,
          today: _today,
        ),
        isNull,
      );
    });
    test('first certificate date is null when over 50 years away', () {
      expect(
        trialFirstCertificateDate(
          priorSeconds: thresholdSeconds(50),
          pace: const Pace(minutesPerDay: 5, daysPerWeek: 1),
          today: _today,
        ),
        isNull,
      );
    });
  });

  group('formatMilestoneDate', () {
    test('near: day and month', () {
      expect(formatMilestoneDate(_today.addDays(10), _today), '15 Aralık');
    });
    test('beyond two years: month and year', () {
      expect(
        formatMilestoneDate(const LocalDay(2029, 3, 10), _today),
        'Mart 2029',
      );
      expect(
        formatMilestoneDate(_today.addDays(730), _today),
        isNot(contains(RegExp(r'\d{4}'))),
      );
      expect(
        formatMilestoneDate(_today.addDays(731), _today),
        contains('2028'),
      );
    });
  });
}
