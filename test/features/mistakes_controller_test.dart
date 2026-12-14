import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/domain/exam/topic_models.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/features/sinav/mistakes_controller.dart';

void main() {
  late MeskDb db;
  late FixedClock clock;
  late MistakesController c;

  setUp(() async {
    db = await MeskDb.openMemory();
    // 12:00 in Istanbul on 2026-12-20.
    clock = FixedClock(DateTime.utc(2026, 12, 20, 9));
    c = MistakesController(db, clock);
  });
  tearDown(() => db.close());

  Future<TopicState?> topic(String id) => TopicStatesRepo(db).get(id);

  Future<Mistake> add({String? topicId}) => c.add(
    course: ExamCourse.tarih,
    topicId: topicId,
    note: 'Not',
    source: MistakeSource.kitap,
  );

  test('add on an oturdu topic sets tekrar lazım', () async {
    await c.setTopicStatus('tarih.7', ExamCourse.tarih, TopicStatus.oturdu);
    final m = await add(topicId: 'tarih.7');
    expect((await topic('tarih.7'))!.status, TopicStatus.tekrarLazim);
    expect(m.createdDay, const LocalDay(2026, 12, 20));
    expect(m.dueDay, const LocalDay(2026, 12, 21));
    expect((await MistakesRepo(db).get(m.id))!.id, m.id);
  });

  test('add leaves other topics alone', () async {
    await add(topicId: 'tarih.3');
    expect(await topic('tarih.3'), isNull);
    await c.setTopicStatus('tarih.4', ExamCourse.tarih, TopicStatus.calisildi);
    await add(topicId: 'tarih.4');
    expect((await topic('tarih.4'))!.status, TopicStatus.calisildi);
    await add();
    expect(await MistakesRepo(db).all(), hasLength(3));
  });

  test(
    'update to an oturdu topic applies the rule; else keeps status',
    () async {
      await c.setTopicStatus('tarih.7', ExamCourse.tarih, TopicStatus.oturdu);
      final m = await add(topicId: 'tarih.2');
      await c.update(m.copyWith(topicId: 'tarih.7', note: 'Yeni'));
      expect((await topic('tarih.7'))!.status, TopicStatus.tekrarLazim);
      expect((await MistakesRepo(db).get(m.id))!.note, 'Yeni');
      // Same topic, edited note: an oturdu topic set again stays as set.
      await c.setTopicStatus('tarih.7', ExamCourse.tarih, TopicStatus.oturdu);
      final stored = (await MistakesRepo(db).get(m.id))!;
      await c.update(stored.copyWith(note: 'Yine'));
      expect((await topic('tarih.7'))!.status, TopicStatus.oturdu);
    },
  );

  test('notes are trimmed on add and update', () async {
    final m = await c.add(
      course: ExamCourse.tarih,
      note: '  not  ',
      source: MistakeSource.kitap,
    );
    expect((await MistakesRepo(db).get(m.id))!.note, 'not');
    await c.update(m.copyWith(note: '  yeni \n'));
    expect((await MistakesRepo(db).get(m.id))!.note, 'yeni');
  });

  test('delete removes the mistake', () async {
    final m = await add();
    await c.delete(m.id);
    expect(await MistakesRepo(db).all(), isEmpty);
  });

  test('reviewed and failed use today with dayStartHour', () async {
    await KvRepo(db).saveSettings(const AppSettings(dayStartHour: 4));
    // 02:30 Istanbul on 2026-12-20 is still LocalDay 2026-12-19.
    clock.utc = DateTime.utc(2026, 12, 19, 23, 30);
    final m = await add();
    expect(m.createdDay, const LocalDay(2026, 12, 19));
    clock.utc = DateTime.utc(2026, 12, 19, 23, 30);
    final r = await c.reviewed(m.id);
    expect(r.step, 1);
    expect(r.dueDay, const LocalDay(2026, 12, 22));
    expect((await MistakesRepo(db).get(m.id))!.dueDay, r.dueDay);
    final f = await c.failed(m.id);
    expect(f.step, 0);
    expect(f.dueDay, const LocalDay(2026, 12, 20));
  });

  test('topic edits: rename, hide, custom', () async {
    await expectLater(
      c.renameTopic('tarih.1', ExamCourse.tarih, '   '),
      throwsFormatException,
    );
    await c.renameTopic('tarih.1', ExamCourse.tarih, '  Yeni ad ');
    expect((await topic('tarih.1'))!.name, 'Yeni ad');
    await c.setTopicHidden('tarih.1', ExamCourse.tarih, true);
    final t = (await topic('tarih.1'))!;
    expect(t.hidden, isTrue);
    expect(t.name, 'Yeni ad');

    final custom = await c.addCustomTopic(ExamCourse.tarih, ' Özel ');
    expect(custom.custom, isTrue);
    expect(custom.name, 'Özel');
    expect(custom.id, 'tarih.c${custom.createdAt.microsecondsSinceEpoch}');
    await expectLater(
      c.addCustomTopic(ExamCourse.tarih, ' '),
      throwsFormatException,
    );
    await c.renameTopic(custom.id, ExamCourse.tarih, 'Başka');
    expect((await topic(custom.id))!.name, 'Başka');
  });

  test('providers: due mistakes follow today', () async {
    final container = ProviderContainer(
      overrides: [
        dbProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(dueMistakesProvider, (_, _) {});
    expect(sub.read(), isEmpty);
    final m = await container
        .read(mistakesControllerProvider)
        .add(
          course: ExamCourse.tarih,
          note: 'Not',
          source: MistakeSource.deneme,
        );
    await container.read(mistakesProvider.future);
    await container.read(todayProvider.future);
    await pumpEventQueue();
    expect(sub.read(), isEmpty); // due tomorrow
    clock.utc = clock.utc.add(const Duration(days: 1));
    await MistakesRepo(db).put(m); // trigger a snapshot
    await pumpEventQueue();
    container.invalidate(todayProvider);
    await container.read(todayProvider.future);
    await pumpEventQueue();
    expect(sub.read().map((x) => x.id), [m.id]);
    container.listen(topicStatesProvider, (_, _) {});
    expect(await container.read(topicStatesProvider.future), isEmpty);
  });
}
