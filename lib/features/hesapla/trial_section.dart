import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/certificates.dart';
import '../../domain/day.dart';
import '../../domain/format.dart';
import '../../domain/level_curve.dart';
import '../../domain/projection.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import 'pace_sliders.dart';

/// Most prior experience a trial takes, in hours.
const _maxPriorHours = 10000;

/// "Yeni bir şey": where a skill not yet started would stand after a month,
/// half a year, a year and five years, and a way to add it.
class TrialSection extends StatefulWidget {
  const TrialSection({super.key, required this.today});

  final LocalDay today;

  @override
  State<TrialSection> createState() => _TrialSectionState();
}

class _TrialSectionState extends State<TrialSection> {
  final _name = TextEditingController();
  final _prior = TextEditingController();
  Pace _pace = const Pace(minutesPerDay: 30, daysPerWeek: 5);

  @override
  void dispose() {
    _name.dispose();
    _prior.dispose();
    super.dispose();
  }

  int get _priorHours => int.tryParse(_prior.text.trim()) ?? 0;

  void _add() {
    final name = _name.text.trim();
    final query = {
      if (name.isNotEmpty) 'ad': name,
      if (_priorHours > 0) ...{'onceki': '1', 'saat': '$_priorHours'},
    };
    context.push(
      Uri(
        path: '/yetenekler/yeni',
        queryParameters: query.isEmpty ? null : query,
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prior = _priorHours * 3600;
    final rows = trialRows(priorSeconds: prior, pace: _pace);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('trial-name'),
          controller: _name,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          style: MeskType.body15,
          decoration: const InputDecoration(
            labelText: 'Yetenek adı (isteğe bağlı)',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('trial-prior'),
          controller: _prior,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            TextInputFormatter.withFunction(
              (old, next) =>
                  (int.tryParse(next.text) ?? 0) > _maxPriorHours ? old : next,
            ),
          ],
          style: MeskType.body15,
          decoration: const InputDecoration(
            labelText: 'Önceki deneyim, saat (isteğe bağlı)',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),
        PaceSliders(pace: _pace, onChanged: (p) => setState(() => _pace = p)),
        const SizedBox(height: 24),
        const MeskLabel('Bu tempoyla'),
        const SizedBox(height: 8),
        MeskCard(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: _TrialTable(rows),
        ),
        const SizedBox(height: 12),
        ?_firstCertificate(prior),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: MeskPrimaryButton(
            label: 'Bu yeteneği ekle',
            icon: Icons.add,
            onPressed: _add,
          ),
        ),
      ],
    );
  }

  /// "İlk belge: Çıraklık Belgesi · 12 Şubat · 3 ay sonra"; null when
  /// [prior] already covers every certificate.
  Widget? _firstCertificate(int prior) {
    final kind = CertificateKind.values
        .where((c) => thresholdSeconds(c.level) > prior)
        .firstOrNull;
    if (kind == null) return null;
    final date = trialFirstCertificateDate(
      priorSeconds: prior,
      pace: _pace,
      today: widget.today,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'İlk belge: ${kind.title} · ', style: MeskType.body14),
          TextSpan(
            text: date == null
                ? '50 yıldan uzun'
                : formatMilestoneDate(date, widget.today),
            style: MeskType.body14.copyWith(color: MeskColors.accent),
          ),
          // As on the forward timeline: the date alone has no year.
          if (date != null)
            TextSpan(
              text: ' · ${formatTimeAway(widget.today.daysUntil(date))} sonra',
              style: MeskType.caption,
            ),
        ],
      ),
    );
  }
}

/// Horizon, total hours, level and title, one row per horizon.
class _TrialTable extends StatelessWidget {
  const _TrialTable(this.rows);

  final List<TrialRow> rows;

  static const _cell = EdgeInsets.fromLTRB(0, 10, 12, 10);

  @override
  Widget build(BuildContext context) => Table(
    columnWidths: const {
      0: IntrinsicColumnWidth(),
      1: IntrinsicColumnWidth(),
      2: IntrinsicColumnWidth(),
      3: FlexColumnWidth(),
    },
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    border: const TableBorder(
      horizontalInside: BorderSide(color: MeskColors.divider),
    ),
    children: [
      const TableRow(
        children: [
          Padding(padding: _cell, child: MeskLabel('Süre')),
          Padding(padding: _cell, child: MeskLabel('Toplam')),
          Padding(padding: _cell, child: MeskLabel('Sv.')),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: MeskLabel('Unvan'),
          ),
        ],
      ),
      for (final r in rows)
        TableRow(
          children: [
            Padding(
              padding: _cell,
              child: Text(r.horizon, style: MeskType.body14),
            ),
            Padding(
              padding: _cell,
              child: Text(
                formatHours(r.totalSeconds),
                style: MeskType.body14.copyWith(color: MeskColors.muted),
              ),
            ),
            Padding(
              padding: _cell,
              child: Text(
                'Sv. ${r.level}',
                key: ValueKey('trial-level-${r.horizon}'),
                style: MeskType.body14.copyWith(color: MeskColors.accent),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(r.title, style: MeskType.titleItalic),
            ),
          ],
        ),
    ],
  );
}
