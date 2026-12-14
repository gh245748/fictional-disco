import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../data/entries_repo.dart';
import '../data/exam_repos.dart';
import '../data/events_repo.dart';
import '../data/goals_repo.dart';
import '../data/habits_repo.dart';
import '../data/kv_repo.dart';
import '../data/log_pipeline.dart';
import '../data/money_repos.dart';
import '../data/presets_repo.dart';
import '../data/skills_repo.dart';
import '../domain/day.dart';
import '../domain/exam/exam_models.dart';
import '../domain/exam/mistakes.dart';
import '../domain/exam/topic_models.dart';
import '../domain/finance/money.dart';
import '../domain/habits.dart';
import '../domain/level_events.dart';
import '../domain/models.dart';
import '../domain/progress_chart.dart';
import '../services/notifications.dart';
import 'views.dart';

// ---------------------------------------------------------------------------
// Base providers, overridden in `main` and in tests.

final dbProvider = Provider<MeskDb>(
  (ref) => throw UnimplementedError('dbProvider must be overridden'),
);

final clockProvider = Provider<Clock>((ref) => SystemClock());

final notificationsProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('notificationsProvider must be overridden'),
);

/// What the OS allows for notifications right now. Re-read with [refresh]
/// when the app resumes (the user may have changed it in system settings).
class NotificationStatusController extends AsyncNotifier<NotificationStatus> {
  @override
  Future<NotificationStatus> build() async {
    // The sound and vibration settings pick the timer channel that is checked.
    final alerts = await ref.watch(
      settingsProvider.selectAsync((s) => (s.sound, s.vibration)),
    );
    return ref
        .watch(notificationsProvider)
        .status(sound: alerts.$1, vibration: alerts.$2);
  }

  Future<NotificationStatus> _read() async {
    final s = ref.read(settingsProvider).value;
    return ref
        .read(notificationsProvider)
        .status(sound: s?.sound ?? true, vibration: s?.vibration ?? true);
  }

  Future<void> refresh() async {
    state = AsyncData(await _read());
  }

  /// Fixes what the status complains about: asks for the notification
  /// permission, and when that does not turn notifications on (the system
  /// dialog no longer shows, or a channel is muted) opens the app's
  /// notification settings; opens the exact-alarm settings when only that is
  /// missing. The page the user is sent to may still show the old state here;
  /// the refresh on app resume picks up the change.
  Future<void> fix() async {
    final service = ref.read(notificationsProvider);
    final status = state.value ?? await _read();
    if (!status.notificationsEnabled) {
      final granted = await service.requestPermission();
      await refresh();
      if (!granted || state.value?.notificationsEnabled == false) {
        await service.openNotificationSettings();
      }
      return;
    }
    if (!status.exactAlarmsAllowed) {
      await service.openExactAlarmSettings();
    } else if (status.schedulingFailed || status.habitRemindersFailed) {
      await service.openNotificationSettings();
    }
    await refresh();
  }
}

final notificationStatusProvider =
    AsyncNotifierProvider<NotificationStatusController, NotificationStatus>(
      NotificationStatusController.new,
    );

final pipelineProvider = Provider<LogPipeline>(
  (ref) => LogPipeline(ref.watch(dbProvider), ref.watch(clockProvider)),
);

// ---------------------------------------------------------------------------
// One stream per store.

final skillsProvider = StreamProvider<List<Skill>>(
  (ref) => SkillsRepo(ref.watch(dbProvider)).watchAll(),
);

final linksProvider = StreamProvider<List<SkillLink>>(
  (ref) => LinksRepo(ref.watch(dbProvider)).watchAll(),
);

final entriesProvider = StreamProvider<List<TimeEntry>>(
  (ref) => EntriesRepo(ref.watch(dbProvider)).watchAll(),
);

final awardsProvider = StreamProvider<List<XpAward>>(
  (ref) => AwardsRepo(ref.watch(dbProvider)).watchAll(),
);

final levelReachedProvider = StreamProvider<List<LevelReached>>(
  (ref) => LevelReachedRepo(ref.watch(dbProvider)).watchAll(),
);

final tierReachedProvider = StreamProvider<List<TierReached>>(
  (ref) => TierReachedRepo(ref.watch(dbProvider)).watchAll(),
);

final achievementsProvider = StreamProvider<List<AchievementUnlock>>(
  (ref) => AchievementsRepo(ref.watch(dbProvider)).watchAll(),
);

final habitsProvider = StreamProvider<List<Habit>>(
  (ref) => HabitsRepo(ref.watch(dbProvider)).watchAll(),
);

final habitChecksProvider = StreamProvider<List<HabitCheck>>(
  (ref) => HabitsRepo(ref.watch(dbProvider)).watchChecks(),
);

final goalsProvider = StreamProvider<List<Goal>>(
  (ref) => GoalsRepo(ref.watch(dbProvider)).watchAll(),
);

final presetsProvider = StreamProvider<List<TimerPreset>>(
  (ref) => PresetsRepo(ref.watch(dbProvider)).watchAll(),
);

final settingsProvider = StreamProvider<AppSettings>(
  (ref) => KvRepo(ref.watch(dbProvider)).watchSettings(),
);

final characterProvider = StreamProvider<Character?>(
  (ref) => KvRepo(ref.watch(dbProvider)).watchCharacter(),
);

// Kese.

final moneyRecordsProvider = StreamProvider<List<MoneyRecord>>(
  (ref) => MoneyRecordsRepo(ref.watch(dbProvider)).watchAll(),
);

final recurringProvider = StreamProvider<List<RecurringPayment>>(
  (ref) => RecurringRepo(ref.watch(dbProvider)).watchAll(),
);

final moneyGoalsProvider = StreamProvider<List<MoneyGoal>>(
  (ref) => MoneyGoalsRepo(ref.watch(dbProvider)).watchAll(),
);

final teraziItemsProvider = StreamProvider<List<TeraziItem>>(
  (ref) => TeraziRepo(ref.watch(dbProvider)).watchAll(),
);

/// Null until the Kese setup is done.
final keseSettingsProvider = StreamProvider<KeseSettings?>(
  (ref) => MoneyMetaRepo(ref.watch(dbProvider)).watchSettings(),
);

final keseMetaProvider = StreamProvider<KeseMeta>(
  (ref) => MoneyMetaRepo(ref.watch(dbProvider)).watchMeta(),
);

// Sınav.

/// Null until the exam setup is saved.
final examSettingsProvider = StreamProvider<ExamSettings?>(
  (ref) => ExamMetaRepo(ref.watch(dbProvider)).watchSettings(),
);

final mockExamsProvider = StreamProvider<List<MockExam>>(
  (ref) => MockExamsRepo(ref.watch(dbProvider)).watchAll(),
);

/// Where question logs are written and deleted; tests swap it for one
/// that fails.
final questionLogsRepoProvider = Provider<QuestionLogsRepo>(
  (ref) => QuestionLogsRepo(ref.watch(dbProvider)),
);

final questionLogsProvider = StreamProvider<List<QuestionLog>>(
  (ref) => ref.watch(questionLogsRepoProvider).watchAll(),
);

/// Edited and custom topics, keyed by id.
final topicStatesProvider = StreamProvider<Map<String, TopicState>>(
  (ref) =>
      TopicStatesRepo(ref.watch(dbProvider))
          .watchAll()
          .map((l) => {for (final s in l) s.id: s}),
);

final mistakesProvider = StreamProvider<List<Mistake>>(
  (ref) => MistakesRepo(ref.watch(dbProvider)).watchAll(),
);

/// The mistakes due today (overdue included); empty while loading.
final dueMistakesProvider = Provider<List<Mistake>>((ref) {
  final all = ref.watch(mistakesProvider).value;
  final today = ref.watch(todayProvider).value;
  if (all == null || today == null) return const [];
  return dueOn(all, today);
});

/// True only when exam settings exist and are enabled; false while loading.
final examEnabledProvider = Provider<bool>(
  (ref) => ref.watch(examSettingsProvider).value?.enabled ?? false,
);

// ---------------------------------------------------------------------------
// Derived values.

/// The user's current day (honouring `dayStartHour`), re-read every minute.
final todayProvider = StreamProvider<LocalDay>((ref) async* {
  final clock = ref.watch(clockProvider);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  LocalDay read() => todayOf(clock, dayStartHour);
  yield read();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => read()).distinct();
});

final habitDayDataProvider = FutureProvider<HabitDayData>((ref) async {
  final entries = await ref.watch(entriesProvider.future);
  final checks = await ref.watch(habitChecksProvider.future);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  return buildHabitDayData(entries, checks, dayStartHour);
});

/// Views of every skill, archived ones included, in store order.
final skillViewsProvider = FutureProvider<List<SkillView>>((ref) async {
  final skills = await ref.watch(skillsProvider.future);
  final entries = await ref.watch(entriesProvider.future);
  final awards = await ref.watch(awardsProvider.future);
  final goals = await ref.watch(goalsProvider.future);
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  return buildSkillViews(
    skills: skills,
    entries: entries,
    awards: awards,
    goals: goals,
    dayData: dayData,
    today: today,
  );
});

/// The view of one skill, or null when it does not exist.
final skillViewProvider = FutureProvider.family<SkillView?, String>((
  ref,
  id,
) async {
  final views = await ref.watch(skillViewsProvider.future);
  for (final v in views) {
    if (v.skill.id == id) return v;
  }
  return null;
});

final characterViewProvider = FutureProvider<CharacterView>((ref) async {
  final views = await ref.watch(skillViewsProvider.future);
  final character = await ref.watch(characterProvider.future);
  final habits = await ref.watch(habitsProvider.future);
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  return buildCharacterView(
    skills: views,
    character: character,
    // Archived habits keep the points they earned (nothing decays).
    iradePoints: iradePoints(habits, today, dayData),
  );
});

/// Today's due habits (not archived), in creation order.
final todayHabitsProvider = FutureProvider<List<TodayHabit>>((ref) async {
  final habits = await ref.watch(habitsProvider.future);
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  final active = habitsInOrder(habits.where((h) => h.archivedAt == null));
  return todayHabits(active, today, dayData);
});

/// Tracked seconds and pomodoros of today; prior experience excluded.
final todayFocusProvider = FutureProvider<(int seconds, int pomodoros)>((
  ref,
) async {
  final entries = await ref.watch(entriesProvider.future);
  final today = await ref.watch(todayProvider.future);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  var seconds = 0;
  var pomodoros = 0;
  for (final e in entries) {
    if (e.isPrior) continue;
    if (dayOfInstant(e.startedAt, e.offsetMinutes, dayStartHour) != today) {
      continue;
    }
    seconds += e.seconds;
    pomodoros += e.pomodoros;
  }
  return (seconds, pomodoros);
});

// ---------------------------------------------------------------------------
// Celebrations waiting to be shown.

class CelebrationQueue extends Notifier<List<Celebration>> {
  @override
  List<Celebration> build() => const [];

  void push(List<Celebration> cards) {
    if (cards.isEmpty) return;
    state = [...state, ...cards];
  }

  /// Removes and returns the first card, or null when the queue is empty.
  Celebration? pop() {
    if (state.isEmpty) return null;
    final first = state.first;
    state = state.sublist(1);
    return first;
  }
}

final celebrationQueueProvider =
    NotifierProvider<CelebrationQueue, List<Celebration>>(CelebrationQueue.new);

// ---------------------------------------------------------------------------
// Progress chart of the skill page.

/// The progress chart of the skill [id]: only its own entries and awards
/// count, as on the goal card. Null when the skill has no entries yet.
final progressChartProvider =
    Provider.family<AsyncValue<ProgressChartData?>, String>((ref, id) {
      final entries = ref.watch(entriesProvider);
      final awards = ref.watch(awardsProvider);
      final goals = ref.watch(goalsProvider);
      final today = ref.watch(todayProvider);
      final settings = ref.watch(settingsProvider);
      final clock = ref.watch(clockProvider);
      for (final a in [entries, awards, goals, today, settings]) {
        if (a.hasError) return AsyncError(a.error!, a.stackTrace!);
      }
      if (!entries.hasValue ||
          !awards.hasValue ||
          !goals.hasValue ||
          !today.hasValue ||
          !settings.hasValue) {
        return const AsyncLoading();
      }
      final all = entries.requireValue;
      Goal? active;
      for (final g in goals.requireValue) {
        if (g.skillId != id || !g.active) continue;
        if (active == null || g.createdAt.isAfter(active.createdAt)) active = g;
      }
      return AsyncData(
        progressChart(
          entries: [
            for (final e in all)
              if (e.skillId == id) e,
          ],
          awards: [
            for (final a in awards.requireValue)
              if (a.skillId == id) a,
          ],
          entriesById: {for (final e in all) e.id: e},
          activeGoal: active,
          clock: clock,
          today: today.requireValue,
          dayStartHour: settings.requireValue.dayStartHour,
        ),
      );
    });
