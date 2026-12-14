/// The YKS exam template: fields, test types, courses and the SÖZ sections.
enum ExamField { soz }

enum ExamTestType { tyt, ayt, brans }

enum ExamCourse {
  turkce('Türkçe'),
  temelMatematik('Temel Matematik'),
  tarih('Tarih'),
  cografya('Coğrafya'),
  felsefe('Felsefe'),
  din('Din Kültürü'),
  fizik('Fizik'),
  kimya('Kimya'),
  biyoloji('Biyoloji'),
  edebiyat('Edebiyat');

  const ExamCourse(this.label);

  final String label;
}

class ExamSection {
  const ExamSection({
    required this.id,
    required this.test,
    required this.label,
    required this.courses,
  });

  final String id;
  final ExamTestType test;
  final String label;
  final Map<ExamCourse, int> courses;

  int get questions => courses.values.fold(0, (a, b) => a + b);
}

const _base = <(String, ExamTestType, String, Map<ExamCourse, int>)>[
  ('tyt-turkce', ExamTestType.tyt, 'Türkçe', {ExamCourse.turkce: 40}),
  (
    'tyt-sosyal',
    ExamTestType.tyt,
    'Sosyal Bilimler',
    {
      ExamCourse.tarih: 5,
      ExamCourse.cografya: 5,
      ExamCourse.felsefe: 5,
      ExamCourse.din: 5,
    },
  ),
  (
    'tyt-matematik',
    ExamTestType.tyt,
    'Temel Matematik',
    {ExamCourse.temelMatematik: 40},
  ),
  (
    'tyt-fen',
    ExamTestType.tyt,
    'Fen Bilimleri',
    {ExamCourse.fizik: 7, ExamCourse.kimya: 7, ExamCourse.biyoloji: 6},
  ),
  (
    'ayt-edeb-sos1',
    ExamTestType.ayt,
    'Edebiyat–Sosyal Bilimler-1',
    {ExamCourse.edebiyat: 24, ExamCourse.tarih: 10, ExamCourse.cografya: 6},
  ),
  (
    'ayt-sos2',
    ExamTestType.ayt,
    'Sosyal Bilimler-2',
    {
      ExamCourse.tarih: 11,
      ExamCourse.cografya: 11,
      ExamCourse.felsefe: 12,
      ExamCourse.din: 6,
    },
  ),
];

/// All SÖZ sections in template order. [overrides] are keyed
/// `'<sectionId>.<course.name>'` and replace a course's question count.
List<ExamSection> sozSections({Map<String, int> overrides = const {}}) => [
  for (final (id, test, label, courses) in _base)
    ExamSection(
      id: id,
      test: test,
      label: label,
      courses: {
        for (final e in courses.entries)
          e.key: overrides['$id.${e.key.name}'] ?? e.value,
      },
    ),
];

/// The sections of one test; branş tests have none.
List<ExamSection> sectionsFor(
  ExamTestType t, {
  Map<String, int> overrides = const {},
}) => [
  for (final s in sozSections(overrides: overrides))
    if (s.test == t) s,
];

int maxNetFor(ExamTestType t, {Map<String, int> overrides = const {}}) =>
    sectionsFor(t, overrides: overrides).fold(0, (a, s) => a + s.questions);
