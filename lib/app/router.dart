import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/achievements/achievements_screen.dart';
import '../features/certificates/certificate_screen.dart';
import '../features/character/character_screen.dart';
import '../features/entries/entry_form_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/goals/goal_edit_screen.dart';
import '../features/goals/goal_plan_screen.dart';
import '../features/habits/habit_edit_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/hesapla/hesapla_screen.dart';
import '../features/kese/goal_edit_screen.dart';
import '../features/kese/goals_screen.dart';
import '../features/kese/karne_screen.dart';
import '../features/kese/kese_screen.dart';
import '../features/kese/murat_card.dart';
import '../features/kese/periods_screen.dart';
import '../features/kese/recurring_screen.dart';
import '../features/kese/terazi_screen.dart';
import '../features/mosaic/mosaic_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/settings/presets_screen.dart';
import '../features/settings/settings_screen.dart';
import '../domain/exam/exam_template.dart';
import '../domain/exam/mistakes.dart';
import '../features/sinav/deneme_detail_screen.dart';
import '../features/sinav/deneme_form_screen.dart';
import '../features/sinav/deneme_list_screen.dart';
import '../features/sinav/konu_detay_screen.dart';
import '../features/sinav/konular_screen.dart';
import '../features/sinav/question_form_screen.dart';
import '../features/sinav/setup_screen.dart';
import '../features/sinav/sinav_screen.dart';
import '../features/sinav/yanlis_form_screen.dart';
import '../features/sinav/yanlislar_screen.dart';
import '../features/skills/skill_detail_screen.dart';
import '../features/skills/skill_edit_screen.dart';
import '../features/skills/skills_screen.dart';
import '../features/skills/level_path_screen.dart';
import '../features/today/today_screen.dart';
import '../ui/theme.dart';
import 'providers.dart';
import 'shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = buildRouter(ref);
  ref.onDispose(router.dispose);
  return router;
});

/// The app's routes: five tabs in a [StatefulShellRoute] and full-screen
/// pages above them. Users who have not finished onboarding are sent to
/// `/baslangic`.
GoRouter buildRouter(Ref ref) {
  final refresh = ValueNotifier<bool?>(null);
  ref.onDispose(refresh.dispose);
  ref.listen(
    settingsProvider.select((s) => s.value?.onboarded),
    (_, onboarded) => refresh.value = onboarded,
    fireImmediately: true,
  );

  StatefulShellBranch tab(
    String path,
    String title, {
    Widget Function()? screen,
  }) => StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        builder: (_, _) =>
            screen?.call() ?? PlaceholderScreen(title, tab: true),
      ),
    ],
  );

  return GoRouter(
    initialLocation: '/bugun',
    refreshListenable: refresh,
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).value?.onboarded;
      if (onboarded == null) return null; // settings still loading
      final atOnboarding = state.matchedLocation == '/baslangic';
      if (!onboarded) return atOnboarding ? null : '/baslangic';
      return atOnboarding ? '/bugun' : null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/bugun'),
      // The graph lives inside Yetenekler now; old links still work.
      GoRoute(path: '/ag', redirect: (_, _) => '/yetenekler?gorunum=ag'),
      GoRoute(path: '/baslangic', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MeskShell(navigationShell: shell),
        branches: [
          tab('/bugun', 'Bugün', screen: TodayScreen.new),
          // Query parameter: `gorunum=ag` opens the Ağ view.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/yetenekler',
                builder: (_, state) =>
                    SkillsScreen(view: state.uri.queryParameters['gorunum']),
              ),
            ],
          ),
          // Query parameter: `skill` (skill id to preselect).
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/odak',
                builder: (_, state) =>
                    FocusScreen(skillId: state.uri.queryParameters['skill']),
              ),
            ],
          ),
          // Query parameter: `skill` (skill id to preselect).
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/hesapla',
                builder: (_, state) =>
                    HesaplaScreen(skillId: state.uri.queryParameters['skill']),
              ),
            ],
          ),
          tab('/kese', 'Kese', screen: KeseScreen.new),
        ],
      ),
      // Opened from Bugün's character chip; old `go('/karakter')` links land
      // here too, with a way back.
      GoRoute(path: '/karakter', builder: (_, _) => const CharacterScreen()),
      GoRoute(
        path: '/kese/duzenli',
        builder: (_, _) => const RecurringScreen(),
      ),
      GoRoute(path: '/kese/donemler', builder: (_, _) => const PeriodsScreen()),
      // `:start` is the closed period's first day, ISO (2026-10-15).
      GoRoute(
        path: '/kese/donem/:start',
        builder: (_, state) =>
            PeriodRecordsScreen(start: state.pathParameters['start']!),
      ),
      GoRoute(path: '/kese/terazi', builder: (_, _) => const TeraziScreen()),
      GoRoute(
        path: '/kese/hedefler',
        builder: (_, _) => const MoneyGoalsScreen(),
      ),
      GoRoute(
        path: '/kese/hedef/yeni',
        builder: (_, _) => const MoneyGoalEditScreen(),
      ),
      GoRoute(
        path: '/kese/hedef/:id',
        builder: (_, state) =>
            MoneyGoalEditScreen(goalId: state.pathParameters['id']),
      ),
      // `:start` is the period's first day, ISO (2026-11-14).
      GoRoute(
        path: '/kese/karne/:start',
        builder: (_, state) =>
            KarneScreen(start: state.pathParameters['start']!),
      ),
      GoRoute(
        path: '/kese/murat/:goalId',
        builder: (_, state) =>
            MuratScreen(goalId: state.pathParameters['goalId']!),
      ),
      // Query parameters: `ad` (name to start with), `onceki=1` (enter
      // prior experience right after creating) and `saat` (its hours).
      GoRoute(
        path: '/yetenekler/yeni',
        builder: (_, state) => SkillEditScreen(
          initialName: state.uri.queryParameters['ad'],
          thenPrior: state.uri.queryParameters['onceki'] == '1',
          priorHours: int.tryParse(state.uri.queryParameters['saat'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/yetenekler/:id',
        builder: (_, state) =>
            SkillDetailScreen(skillId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'duzenle',
            builder: (_, state) =>
                SkillEditScreen(skillId: state.pathParameters['id']),
          ),
          GoRoute(
            path: 'unvanlar',
            builder: (_, state) =>
                LevelPathScreen(skillId: state.pathParameters['id']!),
          ),
        ],
      ),
      // Query parameters: `skill` (skill id), `prior=1` (prior experience)
      // and `saat` (hours to start with).
      GoRoute(
        path: '/kayit/yeni',
        builder: (_, state) => EntryFormScreen(
          skillId: state.uri.queryParameters['skill'],
          prior: state.uri.queryParameters['prior'] == '1',
          initialHours: int.tryParse(state.uri.queryParameters['saat'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/kayit/:entryId',
        builder: (_, state) =>
            EntryFormScreen(entryId: state.pathParameters['entryId']),
      ),
      GoRoute(path: '/aliskanliklar', builder: (_, _) => const HabitsScreen()),
      GoRoute(
        path: '/aliskanlik/yeni',
        builder: (_, _) => const HabitEditScreen(),
      ),
      GoRoute(
        path: '/aliskanlik/:id',
        builder: (_, state) =>
            HabitEditScreen(habitId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/hedef/:skillId',
        builder: (_, state) =>
            GoalEditScreen(skillId: state.pathParameters['skillId']!),
      ),
      GoRoute(
        path: '/plan/:goalId',
        builder: (_, state) =>
            GoalPlanScreen(goalId: state.pathParameters['goalId']!),
      ),
      GoRoute(path: '/mozaik', builder: (_, _) => const MosaicScreen()),
      // `:kind` is a CertificateKind name: cirak, kalfa or usta.
      GoRoute(
        path: '/belge/:skillId/:kind',
        builder: (_, state) => CertificateScreen(
          skillId: state.pathParameters['skillId']!,
          kind: state.pathParameters['kind']!,
        ),
      ),
      GoRoute(
        path: '/basarimlar',
        builder: (_, _) => const AchievementsScreen(),
      ),
      GoRoute(path: '/sinav', builder: (_, _) => const SinavScreen()),
      GoRoute(
        path: '/sinav/soru/yeni',
        builder: (_, _) => const QuestionFormScreen(),
      ),
      // `extra: true` when opened by turning exam mode on: "Kaydet" then
      // enables it.
      GoRoute(
        path: '/sinav/kurulum',
        builder: (_, state) => SetupScreen(enableOnSave: state.extra == true),
      ),
      // `yeni` takes `?tur=tyt|ayt|brans` (tyt by default); `:id` is a
      // deneme id.
      GoRoute(
        path: '/sinav/deneme/yeni',
        builder: (_, state) => DenemeFormScreen(
          type: switch (state.uri.queryParameters['tur']) {
            'ayt' => ExamTestType.ayt,
            'brans' => ExamTestType.brans,
            _ => ExamTestType.tyt,
          },
        ),
      ),
      GoRoute(
        path: '/sinav/deneme/:id',
        builder: (_, state) =>
            DenemeDetailScreen(examId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/sinav/deneme/:id/duzenle',
        builder: (_, state) =>
            DenemeFormScreen(examId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/sinav/denemeler',
        builder: (_, _) => const DenemeListScreen(),
      ),
      // `:ders` is an `ExamCourse.name`.
      GoRoute(path: '/sinav/konular', builder: (_, _) => const KonularScreen()),
      GoRoute(
        path: '/sinav/konular/:ders',
        builder: (_, state) =>
            KonuDetayScreen(ders: state.pathParameters['ders']!),
      ),
      GoRoute(
        path: '/sinav/yanlislar',
        builder: (_, _) => const YanlislarScreen(),
      ),
      // `yeni` takes `?ders=<ExamCourse.name>` and `?kaynak=deneme|kitap`;
      // `:id` is a mistake id.
      GoRoute(
        path: '/sinav/yanlis/yeni',
        builder: (_, state) => YanlisFormScreen(
          course: ExamCourse.values
              .asNameMap()[state.uri.queryParameters['ders']],
          source: MistakeSource.values
              .asNameMap()[state.uri.queryParameters['kaynak']],
        ),
      ),
      GoRoute(
        path: '/sinav/yanlis/:id',
        builder: (_, state) =>
            YanlisFormScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/ayarlar',
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'setler',
            builder: (_, _) => const PresetsScreen(),
            routes: [
              // `:id` is a preset id, or `yeni` for a new set.
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    PresetEditScreen(presetId: state.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// Stand-in for screens later tasks build: the page name, centered.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen(this.title, {super.key, this.tab = false});

  final String title;

  /// Tab roots have no app bar; pages above the tabs get one with a back
  /// button.
  final bool tab;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: tab ? null : AppBar(),
    body: Center(child: Text(title, style: MeskType.sectionTitle)),
  );
}
