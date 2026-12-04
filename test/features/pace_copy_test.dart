import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/features/goals/pace_copy.dart';

const _h = 3600;

GoalWeekPlan _plan({
  WeekPace pace = WeekPace.onPace,
  int perDay = _h,
  int? suggestion = _h,
  bool todayIsPlanDay = true,
  int behind = 0,
  bool hard = false,
  bool hasDeadline = true,
  int streak = 0,
}) => GoalWeekPlan(
  days: const [],
  weekTargetSeconds: 7 * perDay,
  weekDoneSeconds: 0,
  requiredPerPlanDaySeconds: hasDeadline ? perDay : 0,
  plannedPerDaySeconds: perDay,
  todaySuggestionSeconds: suggestion,
  todayIsPlanDay: todayIsPlanDay,
  pace: pace,
  behindSeconds: behind,
  catchUpHard: hard,
  hasDeadline: hasDeadline,
  streakWeeks: streak,
  pastWeeks: const [],
  upcomingWeeks: const [],
);

void main() {
  group('behind', () {
    test('within one study day of the plan: easy to catch up', () {
      expect(
        paceLine(_plan(pace: WeekPace.behind, behind: _h)),
        'Biraz geridesin — toparlamak kolay.',
      );
    });

    test('more than a study day behind: never "kolay"', () {
      final line = paceLine(_plan(pace: WeekPace.behind, behind: _h + 60));
      expect(line, 'Biraz geridesin; adım adım toparlarsın.');
      expect(line, isNot(contains('kolay')));
    });
  });

  group('hard catch-up', () {
    final hard = _plan(
      pace: WeekPace.behind,
      behind: 40 * _h,
      suggestion: 20 * _h,
      hard: true,
    );

    test('says so calmly and suggests a later deadline', () {
      expect(
        paceLine(hard),
        'Bu hafta hedefe yetişmek zor; son tarihi uzatmayı düşünebilirsin.',
      );
      expect(suggestionLine(hard), isNull);
    });

    test('without a deadline it does not mention one', () {
      final line = paceLine(
        _plan(
          pace: WeekPace.behind,
          behind: 40 * _h,
          suggestion: 20 * _h,
          hard: true,
          hasDeadline: false,
        ),
      );
      expect(
        line,
        'Bu haftanın hedefi zor görünüyor; kendi temponda devam et.',
      );
    });

    test('even on pace a huge day is not "yeter"', () {
      final p = _plan(suggestion: 10 * _h, hard: true);
      expect(suggestionLine(p), isNull);
      expect(paceLine(p), isNot(contains('Tempodasın')));
    });
  });

  test('a plan that starts next week', () {
    final p = _plan(
      pace: WeekPace.startsNextWeek,
      suggestion: null,
      todayIsPlanDay: false,
    );
    expect(paceLine(p), 'Planın pazartesi başlıyor.');
    expect(suggestionLine(p), 'Bugün plan dışı; çalışırsan öne geçersin.');
  });

  group('streak', () {
    test('one week: last week\'s target was met', () {
      expect(streakLine(_plan(streak: 1)), 'Geçen haftanın hedefi tamamdı');
    });

    test('one week that is this week: the pace line says it already', () {
      expect(streakLine(_plan(streak: 1, pace: WeekPace.done)), isNull);
    });

    test('two weeks or more: in a row', () {
      expect(streakLine(_plan(streak: 2)), 'Üst üste 2 hafta hedef tamam');
    });

    test('none', () {
      expect(streakLine(_plan()), isNull);
    });
  });

  test('suggestion line keeps "yeter" for a normal day', () {
    expect(suggestionLine(_plan(suggestion: 5400)), 'Bugün 1 sa 30 dk yeter.');
  });
}
