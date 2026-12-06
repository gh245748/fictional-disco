import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../certificates/certificate_providers.dart';
import '../certificates/certificate_view.dart';

/// The first day goal [g]'s balance reached its target, walking its records
/// in date order; null when it never did (or has no target).
LocalDay? goalReachedDay(MoneyGoal g, List<MoneyRecord> records) {
  final target = g.targetKurus;
  if (target == null || target <= 0) return null;
  final own =
      [
        for (final r in records)
          if (r.goalId == g.id) r,
      ]..sort((a, b) {
        final byDay = a.day.compareTo(b.day);
        return byDay != 0 ? byDay : a.createdAt.compareTo(b.createdAt);
      });
  var balance = 0;
  for (final r in own) {
    balance += switch (r.kind) {
      MoneyKind.toGoal || MoneyKind.goalOpening => r.amountKurus,
      MoneyKind.fromGoal || MoneyKind.expense => -r.amountKurus,
      MoneyKind.income => 0,
    };
    if (balance >= target) return r.day;
  }
  return null;
}

final TextStyle _kicker = MeskType.label.copyWith(
  color: MeskColors.accent,
  letterSpacing: 2.4,
);
final TextStyle _title = MeskType.screenTitle.copyWith(
  fontSize: 33,
  color: MeskColors.accentHover,
);
final TextStyle _dateLabel = MeskType.caption.copyWith(
  fontSize: 10,
  letterSpacing: 0.6,
);
final TextStyle _dateValue = MeskType.titleItalic.copyWith(fontSize: 15.5);

/// "Muradına erdin": a reached goal on the certificates' parchment, in the
/// same gold border, laid out on the fixed [CertificateView.canvas] and
/// scaled to the width it gets, so it reads, and shares, the same at any
/// text size.
class MuratCard extends StatelessWidget {
  const MuratCard({
    super.key,
    required this.goal,
    required this.startDate,
    required this.reachedDate,
  });

  final MoneyGoal goal;

  /// Already formatted ("14 Eylül 2026").
  final String startDate;
  final String reachedDate;

  @override
  Widget build(BuildContext context) {
    final icon = goal.icon;
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: CertificateView.canvas,
          child: MediaQuery.withNoTextScaling(
            child: CustomPaint(
              painter: const TezhipPainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(54, 58, 54, 50),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('KESE', textAlign: TextAlign.center, style: _kicker),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Muradına erdin', style: _title),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 120,
                        height: 1,
                        color: MeskColors.giltDeep,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 6,
                        children: [
                          if (icon != null)
                            Text(icon, style: const TextStyle(fontSize: 34)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              goal.name,
                              maxLines: 1,
                              style: MeskType.titleItalic.copyWith(
                                fontSize: 26,
                              ),
                            ),
                          ),
                          Text(
                            formatMoney(goal.targetKurus ?? 0),
                            style: MeskType.bigNumber.copyWith(
                              color: MeskColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 3,
                            children: [
                              _DateLine('Başlangıç', startDate),
                              _DateLine('Erişildi', reachedDate),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: CertificateSeal(letter: 'M', size: 54),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateLine extends StatelessWidget {
  const _DateLine(this.label, this.date);

  final String label;
  final String date;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: 4,
    children: [
      Text(label, style: _dateLabel),
      Text(date, style: _dateValue),
    ],
  );
}

/// `/kese/murat/:goalId`: a reached goal's card with "Paylaş", which shares
/// it as a PNG the way certificates are shared.
class MuratScreen extends ConsumerStatefulWidget {
  const MuratScreen({super.key, required this.goalId});

  final String goalId;

  @override
  ConsumerState<MuratScreen> createState() => _MuratScreenState();
}

class _MuratScreenState extends ConsumerState<MuratScreen> {
  final _boundary = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    final sharer = ref.read(certificateSharerProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sharing = true);
    try {
      final boundary =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      await sharer.sharePng(png!.buffer.asUint8List());
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Paylaşılamadı, tekrar dene.')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Widget _message(String text) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text(text, style: MeskType.caption)),
  );

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(moneyGoalsProvider).value;
    final records = ref.watch(moneyRecordsProvider).value;
    if (goals == null || records == null) return Scaffold(appBar: AppBar());
    final goal = goals.where((g) => g.id == widget.goalId).firstOrNull;
    if (goal == null) return _message('Hedef bulunamadı.');
    final reached = goalReachedDay(goal, records);
    if (reached == null) return _message('Bu hedefe henüz erişilmedi.');
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            RepaintBoundary(
              key: _boundary,
              child: MuratCard(
                goal: goal,
                startDate: formatDate(goal.createdDay.toDateTime()),
                reachedDate: formatDate(reached.toDateTime()),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: MeskPrimaryButton(
                key: const ValueKey('murat-share'),
                label: 'Paylaş',
                icon: Icons.ios_share,
                onPressed: _sharing ? null : _share,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
