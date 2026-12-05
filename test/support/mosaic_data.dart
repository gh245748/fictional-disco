import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';

/// One skill per assignable stat.
const List<(String, String, Stat)> mosaicSkills = [
  ('okuma', 'Okuma', Stat.zihin),
  ('gitar', 'Gitar', Stat.yaraticilik),
  ('fitness', 'Fitness', Stat.beden),
  ('hitabet', 'Hitabet', Stat.karizma),
  ('meditasyon', 'Meditasyon', Stat.denge),
];

/// The skill and length (in tiles) of the i-th entry, cycled.
const List<(String, int)> _rhythm = [
  ('okuma', 2),
  ('gitar', 1),
  ('okuma', 3),
  ('fitness', 2),
  ('gitar', 1),
  ('okuma', 2),
  ('meditasyon', 1),
  ('hitabet', 1),
  ('fitness', 2),
  ('gitar', 3),
];

/// Onboarded, the [mosaicSkills], and exactly [tiles] tiles of work: one
/// entry a day from 1 February 2026 (09:00 in Istanbul), in a mixed rhythm.
Future<void> Function(MeskDb) seedMosaic(int tiles) => (db) async {
  await KvRepo(db).saveSettings(const AppSettings(onboarded: true));
  final skills = SkillsRepo(db);
  for (final (id, name, stat) in mosaicSkills) {
    await skills.put(
      Skill(
        id: id,
        name: name,
        primary: stat,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );
  }
  final entries = EntriesRepo(db);
  var left = tiles;
  for (var i = 0; left > 0; i++) {
    final (skillId, length) = _rhythm[i % _rhythm.length];
    final n = length < left ? length : left;
    left -= n;
    final start = DateTime.utc(2026, 2, 1, 6).add(Duration(days: i));
    await entries.put(
      TimeEntry(
        id: 'm${i.toString().padLeft(3, '0')}',
        skillId: skillId,
        startedAt: start,
        endedAt: start.add(Duration(seconds: n * 1500)),
        offsetMinutes: 180,
        seconds: n * 1500,
        source: EntrySource.manual,
        pomodoros: 0,
      ),
    );
  }
};
