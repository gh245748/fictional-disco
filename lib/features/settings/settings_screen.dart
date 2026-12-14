import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/backup.dart';
import '../../data/exam_repos.dart';
import '../../data/kv_repo.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/timer_machine.dart';
import '../../services/notifications.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/pixel_switch.dart';
import '../celebrations/celebration_host.dart';
import '../focus/timer_controller.dart';
import '../habits/habits_controller.dart';
import '../sinav/review_reminders.dart';
import 'backup_actions.dart';
import 'kese_settings.dart';
import 'testflight_reminder.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// Shown in "Hakkında"; keep in step with `version:` in pubspec.yaml.
const String appVersion = '0.7.0';
const String appBuild = '7';

/// Largest bonus rate the slider offers, in percent.
const int maxBonusPercent = 25;

/// Latest hour the day can start at (the choices are 00:00 to 06:00).
const int maxDayStartHour = 6;

String _hour(int h) => '${h.toString().padLeft(2, '0')}:00';

/// "Son yedek: 3 gün önce" or "Henüz yedek yok".
String lastBackupLabel(DateTime? last, DateTime nowUtc) => last == null
    ? 'Henüz yedek yok'
    : 'Son yedek: ${nowUtc.difference(last).inDays} gün önce';

/// Ayarlar (§5.12): sets, rates, day start, sound, permission, Kese, backup,
/// about.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _guard(Future<void> Function() action, String failure) async {
    try {
      await action();
    } on Object {
      _snack(failure);
    }
  }

  Future<void> _update(AppSettings Function(AppSettings s) change) {
    final kv = KvRepo(ref.read(dbProvider));
    return _guard(() async {
      await kv.saveSettings(change(await kv.settings()));
    }, 'Kaydedilemedi, tekrar dene.');
  }

  /// Sound and vibration also apply to the habit reminders already planned.
  Future<void> _updateAlerts(AppSettings Function(AppSettings s) change) async {
    await _update(change);
    await ref.read(habitsControllerProvider).rescheduleReminders();
    await ref.read(reviewRemindersProvider).reschedule();
  }

  Future<void> _setDayStart(int hour) => _guard(() async {
    final kv = KvRepo(ref.read(dbProvider));
    await kv.saveSettings((await kv.settings()).copyWith(dayStartHour: hour));
    // Streaks, İrade and achievements follow the new day boundary.
    final habits = ref.read(habitsControllerProvider);
    await runAndCelebrate(ref, ref.read(pipelineProvider).afterHabitChange);
    await habits.rescheduleReminders();
    await ref.read(reviewRemindersProvider).reschedule();
  }, 'Kaydedilemedi, tekrar dene.');

  Future<void> _fixNotifications() => _guard(
    ref.read(notificationStatusProvider.notifier).fix,
    'Bildirim ayarı açılamadı.',
  );

  Future<void> _sendTest() => _guard(() async {
    final s = ref.read(settingsProvider).value;
    final ok = await ref
        .read(notificationsProvider)
        .scheduleTest(sound: s?.sound ?? true, vibration: s?.vibration ?? true);
    _snack(
      ok
          ? 'Deneme bildirimi 10 saniye içinde gelecek.'
          : 'Deneme bildirimi kurulamadı. Bildirimlerin açık olduğundan '
                'emin ol.',
    );
    // A failure is recorded by the service; show its row right away.
    await ref.read(notificationStatusProvider.notifier).refresh();
  }, 'Deneme bildirimi kurulamadı. Bildirimlerin açık olduğundan emin ol.');

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupActionsProvider).export();
    } on Object {
      _snack('Yedek alınamadı, tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final text = await _pick();
    if (text != null) await _restore(text, undo: false);
  }

  Future<String?> _pick() async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await ref.read(backupFilePickerProvider).pickBackupJson();
    } on BackupException catch (e) {
      await _showError(e.message);
    } on Object {
      _snack('Yedek geri yüklenemedi, tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return null;
  }

  /// Confirms with the backup's date and counts, then restores [text]. For
  /// [undo] the text is the safety copy itself.
  Future<void> _restore(String text, {required bool undo}) async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      final actions = ref.read(backupActionsProvider);
      final summary = actions.inspect(text);
      final sessionActive =
          ref.read(timerControllerProvider).status != TimerStatus.idle;
      final ok = await _confirmReplace(summary, sessionActive);
      if (!ok || !mounted) return;
      final outcome = await actions.restore(text, undo: undo);
      ref.invalidate(safetyCopyProvider);
      _snack(
        !outcome.derivedDataUpdated
            ? 'Yedek yüklendi ama bazı hesaplar güncellenemedi. Sorun '
                  'sürerse yedeği bir kez daha geri yükle.'
            : undo
            ? 'Önceki veriye dönüldü. Az önceki verilerinin kopyası '
                  'saklandı; istersen oraya geri dönebilirsin.'
            : 'Yedek geri yüklendi. Önceki verilerinin kopyası uygulama '
                  'klasörüne kaydedildi.',
      );
    } on BackupException catch (e) {
      await _showError(e.message);
    } on Object {
      _snack('Yedek geri yüklenemedi, tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// An empty safety copy (restore onto a fresh install) is not worth
  /// offering as an undo target. Kese and Sınav records, or either setup,
  /// count as data.
  static bool _hasData(BackupSummary b) =>
      b.skills > 0 ||
      b.entries > 0 ||
      b.habits > 0 ||
      b.keseRecords > 0 ||
      b.keseSetUp ||
      b.mockExams > 0 ||
      b.questionLogs > 0 ||
      b.mistakes > 0 ||
      b.examSetUp;

  /// What a restore of [b] does to Kese: a file without Kese (made before
  /// it) keeps it; any other replaces it with the file's records.
  static String _describeKese(BackupSummary b) => b.hasKese
      ? 'Kese: ${formatCount(b.keseRecords)} kayıt (mevcut Kese bununla '
            'değişir).'
      : 'Kese verilerin korunur.';

  /// The same for Sınav: a file made before it keeps it.
  static String _describeExam(BackupSummary b) => b.hasExam
      ? 'Sınav: ${formatCount(b.mockExams)} deneme, '
            '${formatCount(b.questionLogs)} soru kaydı'
            '${b.mistakes > 0 ? ', ${formatCount(b.mistakes)} yanlış' : ''} '
            '(mevcut Sınav bununla değişir).'
      : 'Sınav verilerin korunur.';

  /// "21 Kasım 2026 tarihli yedek: 12 yetenek, 1.240 kayıt, 5 alışkanlık."
  static String _describe(BackupSummary b) {
    final at = b.exportedAt;
    final counts =
        '${formatCount(b.skills)} yetenek, ${formatCount(b.entries)} kayıt, '
        '${formatCount(b.habits)} alışkanlık';
    return at == null
        ? 'Tarihi bilinmeyen yedek: $counts.'
        : '${formatDate(at.toLocal())} tarihli yedek: $counts.';
  }

  Future<bool> _confirmReplace(
    BackupSummary summary,
    bool sessionActive,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: MeskColors.surface,
        title: const Text('Yedekten geri yükle', style: MeskType.sectionTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(
              _describe(summary),
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              'Bütün mevcut veriler bu yedekteki verilerle değiştirilecek.',
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            ),
            Text(
              _describeKese(summary),
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            ),
            Text(
              _describeExam(summary),
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            ),
            if (sessionActive)
              Text(
                'Şu an çalışan zamanlayıcı oturumu da sona erecek.',
                style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
              ),
            const Text(
              'Geri yüklemeden önce şu anki verilerinin bir kopyası uygulama '
              'klasörüne kaydedilir.',
              style: MeskType.caption,
            ),
          ],
        ),
        actions: [
          MeskTextButton(
            'Vazgeç',
            onPressed: () => Navigator.pop(context, false),
          ),
          MeskTextButton(
            'Geri yükle',
            color: MeskColors.danger,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// On: the first time there are no settings yet, so the setup opens and
  /// its "Kaydet" enables the mode; later it only flips `enabled`. Off keeps
  /// every other field.
  Future<void> _setExamMode(bool on) async {
    final repo = ExamMetaRepo(ref.read(dbProvider));
    final current = await repo.settings();
    if (!mounted) return;
    if (current == null) {
      if (on) context.push('/sinav/kurulum', extra: true);
      return;
    }
    await repo.putSettings(current.copyWith(enabled: on));
  }

  /// Saves [change] on the exam settings, if they exist. The review
  /// reminders follow through the listener in the app shell.
  Future<void> _updateExam(ExamSettings Function(ExamSettings s) change) =>
      _guard(() async {
        final repo = ExamMetaRepo(ref.read(dbProvider));
        final current = await repo.settings();
        if (current != null) await repo.putSettings(change(current));
      }, 'Kaydedilemedi, tekrar dene.');

  /// Turning the reminder on asks for the notification permission when it
  /// is missing, as the status row's fix does.
  Future<void> _setReviewReminder(bool on) async {
    await _updateExam((s) => s.copyWith(reviewRemindersOn: on));
    if (!on) return;
    final status = ref.read(notificationStatusProvider);
    if (status.value?.notificationsEnabled == false) {
      await _guard(
        ref.read(notificationStatusProvider.notifier).fix,
        'Bildirim ayarı açılamadı.',
      );
    }
  }

  Future<void> _pickReviewTime(int minute) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (picked == null || !mounted) return;
    await _updateExam(
      (s) => s.copyWith(reviewReminderMinute: picked.hour * 60 + picked.minute),
    );
  }

  static String _clock(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}';

  Future<void> _showError(String message) {
    if (!mounted) return Future.value();
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: MeskColors.surface,
        content: Text(
          message,
          style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
        ),
        actions: [
          MeskTextButton('Tamam', onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }

  /// The review reminder rows; dimmed and inert while exam mode is off.
  Widget _reviewRows() {
    final exam = ref.watch(examSettingsProvider).value;
    final enabled = exam != null && exam.enabled;
    final minute = exam?.reviewReminderMinute ?? defaultReviewReminderMinute;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PixelSwitchTile(
              key: const ValueKey('switch-review-reminder'),
              title: const Text('Tekrar hatırlatması', style: MeskType.body15),
              value: exam?.reviewRemindersOn ?? true,
              onChanged: enabled ? _setReviewReminder : null,
            ),
          ),
          const Divider(),
          InkWell(
            key: const ValueKey('review-time'),
            onTap: enabled ? () => _pickReviewTime(minute) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Hatırlatma saati', style: MeskType.body15),
                    ),
                    Text(_clock(minute), style: MeskType.body15),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value;
    final now = ref.watch(clockProvider).nowUtc();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ayarlar', style: MeskType.sectionTitle),
      ),
      body: settings == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const TestflightReminder(bottomGap: 16),
                MeskCard(
                  padding: EdgeInsets.zero,
                  onTap: () => context.push('/ayarlar/setler'),
                  child: const _NavRow('Pomodoro setleri'),
                ),
                const _Gap(),
                const MeskLabel('Bağ bonusu'),
                const SizedBox(height: 8),
                MeskCard(
                  child: _BonusRate(
                    percent: settings.bonusRateBp ~/ 100,
                    onChanged: (p) =>
                        _update((s) => s.copyWith(bonusRateBp: p * 100)),
                  ),
                ),
                const _Gap(),
                const MeskLabel('Günün başlangıcı'),
                const SizedBox(height: 8),
                MeskCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (var h = 0; h <= maxDayStartHour; h++)
                            ChoiceChip(
                              key: ValueKey('daystart-$h'),
                              label: Text(_hour(h)),
                              selected: settings.dayStartHour == h,
                              side: settings.dayStartHour == h
                                  ? meskSelectedChipSide
                                  : null,
                              onSelected: (_) => _setDayStart(h),
                            ),
                        ],
                      ),
                      const Text(
                        'Gece geç saatte çalışanlar için: bu saatten önceki '
                        'kayıtlar bir önceki güne sayılır.',
                        style: MeskType.caption,
                      ),
                    ],
                  ),
                ),
                const _Gap(),
                const MeskLabel('Bildirimler'),
                const SizedBox(height: 8),
                MeskCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      _SwitchRow(
                        keyName: 'sound',
                        label: 'Ses',
                        value: settings.sound,
                        onChanged: (v) =>
                            _updateAlerts((s) => s.copyWith(sound: v)),
                      ),
                      const Divider(),
                      _SwitchRow(
                        keyName: 'vibration',
                        label: 'Titreşim',
                        value: settings.vibration,
                        onChanged: (v) =>
                            _updateAlerts((s) => s.copyWith(vibration: v)),
                      ),
                      const Divider(),
                      _NotificationHealth(
                        status: ref.watch(notificationStatusProvider).value,
                        onFix: _fixNotifications,
                        onTest: _sendTest,
                      ),
                    ],
                  ),
                ),
                const KeseSettingsSection(),
                const _Gap(),
                const MeskLabel('Yedekleme'),
                const SizedBox(height: 8),
                MeskCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Text(
                        lastBackupLabel(settings.lastBackupAt, now),
                        style: MeskType.body15,
                      ),
                      const Text(
                        'Yedek, bütün verilerini tek bir dosyada toplar. '
                        'Dosyayı Dosyalar, iCloud Drive ya da Google Drive\'a '
                        'kaydedebilirsin.',
                        style: MeskType.caption,
                      ),
                      MeskPrimaryButton(
                        label: 'Yedek al',
                        onPressed: _busy ? null : _export,
                      ),
                      MeskSecondaryButton(
                        label: 'Yedekten geri yükle',
                        onPressed: _busy ? null : _import,
                      ),
                      if (ref.watch(safetyCopyProvider).value case final copy?
                          when _hasData(copy.summary)) ...[
                        MeskSecondaryButton(
                          label: 'Geri yüklemeden önceki veriye dön',
                          onPressed: _busy
                              ? null
                              : () => _restore(copy.text, undo: true),
                        ),
                        Text(
                          copy.summary.exportedAt == null
                              ? 'Tarihi bilinmeyen kopya'
                              : '${formatDate(copy.summary.exportedAt!.toLocal())} '
                                    'tarihli kopya',
                          style: MeskType.caption,
                        ),
                      ],
                    ],
                  ),
                ),
                const _Gap(),
                const MeskLabel('Sınav'),
                const SizedBox(height: 8),
                MeskCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: PixelSwitchTile(
                          key: const ValueKey('switch-exam'),
                          title: const Text(
                            'Sınav modu',
                            style: MeskType.body15,
                          ),
                          value: ref.watch(examEnabledProvider),
                          onChanged: _setExamMode,
                        ),
                      ),
                      const Divider(),
                      InkWell(
                        key: const ValueKey('exam-setup'),
                        onTap: () => context.push('/sinav/kurulum'),
                        child: const _NavRow('Kurulum'),
                      ),
                      const Divider(),
                      _reviewRows(),
                    ],
                  ),
                ),
                const _Gap(),
                const MeskLabel('Hakkında'),
                const SizedBox(height: 8),
                MeskCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      const Text('Meşk', style: MeskType.sectionTitle),
                      const Text(
                        'Sürüm $appVersion ($appBuild)',
                        style: MeskType.body14,
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Verilerin bu cihazda durur; telefonunun kendi iCloud ya '
                          'da Google cihaz yedeği açıksa o yedeğe de dahil '
                          'olabilir.',
                          style: MeskType.caption,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: MeskTextButton(
                          'Lisanslar',
                          onPressed: () => showLicensePage(
                            context: context,
                            applicationName: 'Meşk',
                            applicationVersion: appVersion,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const SizedBox(height: 24);
}

/// A tappable row with a chevron, at least 56 px tall.
class _NavRow extends StatelessWidget {
  const _NavRow(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: MeskType.body15)),
          const PixelIcon(PixelGlyph.chevronRight, color: MeskColors.faint),
        ],
      ),
    ),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.keyName,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String keyName;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: MergeSemantics(
      child: Row(
        children: [
          Expanded(child: Text(label, style: MeskType.body15)),
          PixelSwitch(
            key: ValueKey('switch-$keyName'),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    ),
  );
}

/// Whether the OS lets timer notifications arrive on time, with the fixes.
class _NotificationHealth extends StatelessWidget {
  const _NotificationHealth({
    required this.status,
    required this.onFix,
    required this.onTest,
  });

  final NotificationStatus? status;
  final VoidCallback onFix;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null) return const SizedBox.shrink();
    if (!s.available) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Bildirimler bu cihazda kullanılamıyor.',
          style: MeskType.caption,
        ),
      );
    }
    // Exact alarms and the battery tip are Android matters.
    final android = defaultTargetPlatform != TargetPlatform.iOS;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusRow(
          text: s.notificationsEnabled
              ? 'Bildirimler açık'
              : 'Bildirimler kapalı',
          fixKey: s.notificationsEnabled
              ? null
              : const ValueKey('fix-notifications'),
          onFix: onFix,
        ),
        if (android) ...[
          const Divider(),
          _StatusRow(
            text: s.exactAlarmsAllowed
                ? 'Tam zamanlı bildirim açık'
                : 'Tam zamanlı bildirim kapalı, bildirimler gecikebilir',
            fixKey: s.exactAlarmsAllowed
                ? null
                : const ValueKey('fix-exact-alarms'),
            onFix: onFix,
          ),
        ],
        if (s.habitRemindersFailed) ...[
          const Divider(),
          _StatusRow(
            text: 'Alışkanlık hatırlatmaları kurulamadı',
            fixKey: const ValueKey('fix-habit-reminders'),
            onFix: onFix,
          ),
        ],
        if (s.schedulingFailed) ...[
          const Divider(),
          _StatusRow(
            text: 'Bildirim kurulamadı',
            fixKey: const ValueKey('fix-scheduling'),
            onFix: onFix,
          ),
        ],
        const Divider(),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: MeskSecondaryButton(
            key: const ValueKey('test-notification'),
            label: 'Deneme bildirimi (10 sn)',
            onPressed: onTest,
          ),
        ),
        if (android)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Samsung\'da bildirimler gecikirse: Ayarlar → Pil → Arka plan '
              'kullanım sınırları → Meşk\'i \'Asla uyutulmayan '
              'uygulamalar\'a ekle.',
              style: MeskType.caption,
            ),
          ),
      ],
    );
  }
}

/// A status sentence and, when something is off, an "Aç" action.
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.text, required this.fixKey, this.onFix});

  final String text;
  final Key? fixKey;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        Expanded(child: Text(text, style: MeskType.body15)),
        if (fixKey != null) ...[
          const SizedBox(width: 8),
          MeskTextButton('Aç', key: fixKey, onPressed: onFix),
        ],
      ],
    ),
  );
}

/// The bonus slider: %0 to %25 in 1 % steps. Saves when the thumb is
/// released.
class _BonusRate extends StatefulWidget {
  const _BonusRate({required this.percent, required this.onChanged});

  final int percent;
  final ValueChanged<int> onChanged;

  @override
  State<_BonusRate> createState() => _BonusRateState();
}

class _BonusRateState extends State<_BonusRate> {
  late int _value = widget.percent;

  @override
  void didUpdateWidget(_BonusRate old) {
    super.didUpdateWidget(old);
    if (old.percent != widget.percent) _value = widget.percent;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(child: Text('Bonus oranı', style: MeskType.body15)),
          Text(
            formatPercent(_value / 100),
            style: MeskType.sectionTitle.copyWith(color: MeskColors.accent),
          ),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: MeskColors.accent,
          inactiveTrackColor: MeskColors.track,
          thumbColor: MeskColors.accent,
          overlayColor: Colors.transparent,
          activeTickMarkColor: Colors.transparent,
          inactiveTickMarkColor: Colors.transparent,
        ),
        child: Semantics(
          label: 'Bonus oranı',
          child: Slider(
            min: 0,
            max: maxBonusPercent.toDouble(),
            divisions: maxBonusPercent,
            value: _value.toDouble(),
            label: formatPercent(_value / 100),
            onChanged: (v) => setState(() => _value = v.round()),
            onChangeEnd: (v) => widget.onChanged(v.round()),
          ),
        ),
      ),
      const Text('Yeni kayıtlardan itibaren geçerli.', style: MeskType.caption),
    ],
  );
}
