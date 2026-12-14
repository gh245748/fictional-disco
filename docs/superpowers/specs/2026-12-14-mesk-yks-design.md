# Meşk — YKS (Sözel) preparation: design

Date: 2026-12-14. Releases: **v1.7 "Sınav"** (phase 1) and **v1.8 "Konu ve Tekrar"** (phase 2).

## Intent

The user is preparing for YKS (TYT + AYT) again, in the **Sözel (SÖZ)** field, and wants Meşk to carry that preparation. Meşk already tracks hours per skill, levels, goals, a Hesapla projection and a pomodoro timer. What it lacks is the exam's own currency: questions, nets, mock exams (deneme), topics and the mistakes to revisit.

The user asked for every useful feature. They picked **placement B**: a "Sınav" screen entered from a card at the top of Bugün. There is no new tab and the bottom nav is untouched. Everything else was delegated ("geri kalanı kendin ayarla").

Success: every day the user opens Bugün and sees the countdown, today's question count and the last net. Entering a deneme takes under a minute. The net chart shows honestly whether they are moving toward the target. Weak topics and old mistakes come back on time.

## Goals

1. **Exam setup.** Turned on from Ayarlar → "Sınav" or from the setup screen.
   - Field fixed to SÖZ for now; the data model allows other fields later.
   - Exam date entered by the user. No date is hard-coded; ÖSYM announces it.
   - A target net for TYT and for AYT.
   - Each course (ders) can be linked to one of the user's skills (yetenek), so study hours keep flowing into levels, certificates and the mosaic. The setup offers to create missing skills.
2. **Deneme takibi (phase 1).** Record TYT, AYT or single-course (branş) mock exams.
   - For each section, the user enters correct (D) and wrong (Y) answers; blank (B) is derived.
   - Net = D − Y/4.
   - Shows net per section and in total, a net-over-time chart, the average of the last 5, the best, and the gap to target.
3. **Soru sayacı (phase 1).**
   - When a focus session on a linked skill ends, the session summary offers two optional fields: "Çözülen soru" and "Doğru".
   - Questions can also be added by hand from the Sınav screen.
   - Shows today's and this week's questions per course, with accuracy.
4. **Geri sayım and target (phase 1).**
   - The Bugün card: "YKS'ye N gün", today's questions, last TYT/AYT net against target.
   - The Sınav screen projects the net at exam day from the deneme trend, shown as a range and only with at least 3 denemes of that type.
5. **Konu haritası (phase 2).**
   - A built-in, editable SÖZ topic list per course.
   - Each topic has a status: Çalışılmadı / Çalışıldı / Tekrar lazım / Oturdu.
   - A coverage bar per course and in total.
6. **Yanlış defteri + tekrar (phase 2).**
   - The user logs a missed question: course, optional topic, a short note, and its source (deneme or kitap).
   - It comes back for review 1, 3, 7 and 15 days later.
   - "Tekrar ettim" moves it to the next step. "Yine yapamadım" resets it to 1 day.
   - Done after the 15-day step.
   - At most one notification a day, and only when something is due.

## Non-goals

- **Score or ranking prediction (puan / sıralama).** Coefficients and rankings change every year, and a wrong estimate hurts morale.
- **Online content:** question banks, video, sync or any network use.
- **Photos of questions in the yanlış defteri.** That needs a new package, file storage and backups that are no longer plain JSON. Text notes only for now.
- **XP for questions.** Hours already earn XP; questions are a separate measure.
- **Other fields (SAY, EA, DİL) in the UI.** The model keeps a `field` value so adding them later is data work.

## Anti-goals

These would make the work a failure even if it works:

- Data entry that feels like a form. A deneme must be fast: number fields per section with sensible focus order, and B is computed.
- Nagging: more than one exam notification a day, or guilt copy.
- Polluting Bugün when exam mode is off. With it off, nothing of this feature is visible except the Ayarlar row.
- Breaking existing data or backups.

## Exam template (SÖZ)

This is today's ÖSYM format. Question counts are stored as data and can be edited in the setup screen, so a format change does not need an update.

| Test | Section | Questions |
|---|---|---|
| TYT | Türkçe | 40 |
| TYT | Sosyal Bilimler | 20 (Tarih 5, Coğrafya 5, Felsefe 5, Din Kültürü 5) |
| TYT | Temel Matematik | 40 |
| TYT | Fen Bilimleri | 20 (Fizik 7, Kimya 7, Biyoloji 6) |
| AYT | Türk Dili ve Edebiyatı–Sosyal Bilimler-1 | 40 (Edebiyat 24, Tarih-1 10, Coğrafya-1 6) |
| AYT | Sosyal Bilimler-2 | 40 (Tarih-2 11, Coğrafya-2 11, Felsefe Grubu 12, Din Kültürü 6) |

**Deneme entry.** A deneme is entered per **section** (the bold rows), with an optional per-course split.

**Courses (dersler).** These are the units for linking skills, questions, topics and mistakes:

| Course | Tests it appears in |
|---|---|
| Türkçe | TYT |
| Temel Matematik | TYT |
| Tarih | TYT and AYT |
| Coğrafya | TYT and AYT |
| Felsefe | TYT Felsefe and AYT Felsefe Grubu |
| Din Kültürü | TYT and AYT |
| Fizik | TYT |
| Kimya | TYT |
| Biyoloji | TYT |
| Edebiyat | AYT |

**Net.** `net = D − Y / 4`.
- Shown with two decimals and a comma ("72,25").
- D + Y ≤ question count, otherwise the entry is rejected with a message.
- A negative net is allowed and shown.

## Placement and screens (8-bit design language, existing components)

### Bugün card

When exam mode is on, a `MeskCard` sits at the very top of Bugün, above everything else:

```
┌──────────────────────────────────┐
│ YKS'YE 187 GÜN                  ▶│
│ Bugün 85 soru · %78              │
│ Son TYT 72,25 net · hedef 90     │
│ Son AYT 48,50 net · hedef 60     │
└──────────────────────────────────┘
```

- Lines with no data are left out.
- With no date set, the first line reads "Sınav tarihini gir".
- Phase 2 adds "3 tekrar bekliyor" when reviews are due.
- After the exam date the first line reads "Sınav bitti", and the card offers "Sınav modunu kapat".
- Tapping the card opens `/sinav`.

### `/sinav` — Sınav screen

From top to bottom:
1. Countdown and targets.
2. **Denemeler**: the last denemes and a net chart with a TYT/AYT toggle, plus "Deneme ekle".
3. **Sorular**: today and this week per course, plus "Soru ekle".
4. Phase 2: **Konular** with coverage per course, and **Tekrar** with the list due today.

### Sub-screens

| Route | Screen | What it does |
|---|---|---|
| `/sinav/kurulum` | Setup | Exam date, targets, course ↔ skill links, editable question counts. |
| `/sinav/deneme/yeni` | New deneme | Type (TYT / AYT / Branş), date (default today), optional name ("Yayın #4"), D and Y per section. |
| `/sinav/deneme/:id` | Deneme detail | Shows the deneme with edit and delete. |
| `/sinav/denemeler` | Deneme list | Every deneme. |
| `/sinav/soru/yeni` | Add questions | Course, solved, correct. |
| `/sinav/konular`, `/sinav/konular/:ders` | Topics | Phase 2. |
| `/sinav/yanlislar` | Yanlış defteri | Phase 2: due first, then the rest. |
| `/sinav/yanlis/yeni` | New mistake | Phase 2. |

### Charts

The net chart uses the same pixel chart language as the progress chart (PixelCanvas, ChartColors):
- the net line in `xp`;
- the target as a white dotted line;
- the projection range as a dithered `info` fan.

### Odak

`session_summary_sheet` shows two optional number fields ("Çözülen soru", "Doğru") when:
- exam mode is on; and
- the session's skill is linked to a course.

Leaving them empty records nothing.

### Ayarlar

A "Sınav" section with:
- the exam mode switch;
- "Kurulum";
- phase 2: the review reminder time.

## Data

All new data is added; nothing existing changes shape.

**New sembast stores:**

| Store | Holds | Phase |
|---|---|---|
| `examMeta` | One `settings` record: enabled, field, examDate, targets, course→skillId links, question-count overrides | 1 |
| `mockExams` | Denemes | 1 |
| `questionLogs` | Question records | 1 |
| `topicStates` | Topic statuses | 2 |
| `mistakes` | Yanlış defteri entries | 2 |

**Backups.**
- The new stores go into the backup with validators.
- A backup without them (made before v1.7) keeps the current exam data on restore. This mirrors how Kese is handled.
- `backupVersion` stays 1.
- `MeskDb.schemaVersion` stays 1, because the stores are new and need no migration.

**Days.** Days follow the app's existing "day start" setting (`LocalDay`). Questions and reviews count toward the same day the rest of the app uses.

## Phase 2 topic list

- Each course gets a built-in list of topic names, using the common TYT/AYT topic breakdown.
- The user can rename, hide and add topics, so mistakes in the starter list are cheap to fix.
- Hidden topics leave coverage.
- A topic's status changes when tapped (cycle) or from a menu.
- Logging a mistake on a topic marked "Oturdu" moves it back to "Tekrar lazım".

## Approaches considered

- **Placement.**
  - A) A sixth tab: cramped at 390 px with the pixel font.
  - **B) A Bugün card leading to the Sınav screen (picked by the user).**
  - C) A Settings "exam mode" that swaps out the Hesapla tab: hides Hesapla.
- **Courses as skills.**
  - Make every course a new skill automatically: this could duplicate skills the user already has (for example İngilizce or Tarih).
  - **Link a course to an existing or a new skill (picked).**
  - Keep courses separate from skills: hours would not feed levels.
- **Delivery.** One big release or two. **Two (picked):** phase 1 gives daily data immediately. Phase 2's main cost is curating topic content.

## Constraints

- These must not change: existing copy and behaviour, storage of existing stores, `backupVersion`, signing key and applicationId.
- Releases: v1.7 is `0.7.0+7`; v1.8 is `0.8.0+8`. Each ships as an update APK that keeps user data.
- **8-bit rules hold:**
  - the sweep test passes: no BorderRadius, no Material icons, no round shapes;
  - no VT323 below 16 px;
  - 44 px targets;
  - text scale 1.3 with no overflow;
  - tokens only.
- Turkish copy:
  - numbers with a decimal comma;
  - casing through `trUpper` where labels are uppercased.
- No new package in phase 1. Phase 2 reuses the existing local notifications service.

## Left to the builder

- Exact widget layout inside the 8-bit language.
- Chart details.
- The topic names: a reasonable starter list, editable by the user.
- File and class names, following existing patterns: `lib/features/sinav/`, `lib/domain/exam/`, `lib/data/exam_repos.dart`.

## Decisions settled after the builder check (designer's calls)

1. **Course ↔ skill links are one-to-one.**
   - A course links to at most one skill, and a skill to at most one course.
   - The summary sheet's question fields follow the live skill picker. The course credited is the one linked to the skill selected at save.
   - A question log is `{id, day (LocalDay), course, solved, correct?, entryId?}`.
   - Deleting a time entry deletes the question logs with its `entryId`.
   - Editing an entry leaves its question logs as they are.
   - A link to an archived or missing skill shows as "bağlı değil" and can be relinked.
   - Setup-created skills are named after the course, with primary stat Zihin. When a skill with the same name already exists, setup offers to link it instead.
2. **Deneme storage.**
   - Each TYT or AYT deneme stores D and Y per section, plus a snapshot of each section's question count, so later edits to the counts never invalidate old denemes.
   - Sections with sub-courses (Sosyal Bilimler, Fen Bilimleri, and both AYT tests) may carry an optional per-course split. When the split is filled, the section's D and Y are the sums of the split (the section fields become read-only).
   - The chart plots total net per test type.
   - The detail screen shows net per section, and net per course when a split exists.
3. **A Branş deneme is one course.**
   - The user enters the question count, D and Y.
   - It is excluded from the TYT/AYT chart, average, best and projection.
   - It is listed with its own course net. It has no target.
4. **Projection.**
   - Least-squares line of net over date, fitted to the denemes of that type in the last 90 days.
   - Needs at least 3 denemes on at least 2 distinct days.
   - The point estimate at exam day is clamped to [0, the type's question total].
   - Range = ± max(1.5 × the residual standard deviation, 3 nets), also clamped.
   - Hidden when the exam date is unset or past.
   - Labelled "tahmin aralığı".
5. **Backup validation** checks the shape and D + Y ≤ the snapshot count.
6. **Turning exam mode off hides; it never deletes.**
   - The Bugün card, the Odak fields and (phase 2) the review notification go away.
   - Turning it back on restores everything.
7. **Reviews (phase 2).**
   - Steps are [1, 3, 7, 15] days, counted from the day the user acts, not from the original due day.
   - "Tekrar ettim" at step i sets the due day to today + interval[i+1]. After the 15-day step the mistake is done.
   - "Yine yapamadım" sets step 0, due tomorrow.
   - Notification: one local notification a day at the chosen time, with fixed ids. It is scheduled ahead (14 days) only on days where something is already due, because due days are known in advance. It is rebuilt on app open and on every mistake change, using the existing local notifications service.
8. **Bugün card.**
   - "Bugün" is the current `LocalDay`.
   - Accuracy = Σcorrect / Σsolved over today's logs that have a correct count.
   - "Son TYT/AYT" = the latest by deneme date, then by creation time.
9. **Compatibility between v1.7 and v1.8.** A v1.8 backup restored on v1.7 silently ignores the phase 2 stores (existing behaviour for unknown stores). This is accepted, and `backupVersion` stays 1.
