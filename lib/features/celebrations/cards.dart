import 'package:material_ui/material_ui.dart';

import '../../domain/achievements.dart';
import '../../domain/certificates.dart';
import '../../domain/format.dart';
import '../../domain/level_curve.dart';
import '../../domain/level_events.dart';
import '../../domain/mosaic.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../mosaic/mosaic_painter.dart';

/// The highest certificate whose level lies in `(from, to]`, or null.
CertificateKind? certificateKindIn(int? from, int to) => [
  for (final k in CertificateKind.values)
    if (k.level > (from ?? 0) && k.level <= to) k,
].lastOrNull;

/// "Sv. 5 → 8" for a jump of several levels, "Sv. 8" for one.
String levelChangeText(int? from, int to) =>
    from == null || to - from <= 1 ? 'Sv. $to' : 'Sv. $from → $to';

/// One queued [Celebration], drawn above the app. Cards are dismissed by a
/// tap anywhere or "Devam"; the achievement toast also leaves by itself.
class CelebrationOverlay extends StatelessWidget {
  const CelebrationOverlay({
    super.key,
    required this.celebration,
    required this.onDismiss,
    this.skillName = '',
    this.goalTargetSeconds,
    this.mosaicPanel,
    this.onShowCertificate,
    this.onShareGoal,
  });

  final Celebration celebration;
  final VoidCallback onDismiss;
  final String skillName;

  /// Target of the completed goal, for [CelebrationKind.goalCompleted].
  final int? goalTargetSeconds;

  /// The finished panel, for [CelebrationKind.panelComplete].
  final MosaicPanel? mosaicPanel;

  /// Opens the certificate of [Celebration.skillId] of this kind; when set,
  /// a level card that reaches Sv. 25, 50 or 99 offers "Belgeyi gör".
  final ValueChanged<CertificateKind>? onShowCertificate;

  /// Opens the shareable "Muradına erdin" card of a goal id; when set, a
  /// [CelebrationKind.moneyGoal] card offers "Paylaş".
  final ValueChanged<String>? onShareGoal;

  @override
  Widget build(BuildContext context) {
    final c = celebration;
    final to = c.toLevel ?? 1;
    final open = onShowCertificate;
    final kind = open == null || c.skillId == null
        ? null
        : certificateKindIn(c.fromLevel, to);
    final showCertificate = kind == null ? null : () => open!(kind);
    return Material(
      type: MaterialType.transparency,
      child: switch (c.kind) {
        CelebrationKind.levelUp => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel:
              '$skillName ${levelChangeText(c.fromLevel, to)}, '
              '${levelHoursLabel(to)}',
          action: showCertificate == null
              ? null
              : _CertificateButton(showCertificate),
          child: _LevelUpBody(
            skillName: skillName,
            fromLevel: c.fromLevel,
            toLevel: to,
            viaBonus: c.viaBonus,
          ),
        ),
        CelebrationKind.milestone => _MilestoneScreen(
          skillName: skillName,
          fromLevel: c.fromLevel,
          toLevel: to,
          viaBonus: c.viaBonus,
          onDismiss: onDismiss,
          onShowCertificate: showCertificate,
        ),
        CelebrationKind.hiddenTier => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel: '$skillName: ${hiddenTierLabel(c.tier!)}',
          child: _HiddenTierBody(skillName: skillName, tier: c.tier!),
        ),
        CelebrationKind.goalCompleted => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel: 'Hedefe ulaştın',
          child: _GoalBody(
            skillName: skillName,
            targetSeconds: goalTargetSeconds ?? 0,
          ),
        ),
        CelebrationKind.panelComplete => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel: 'Pano tamamlandı, ${c.panel ?? 1}. pano',
          child: _PanelBody(number: c.panel ?? 1, panel: mosaicPanel),
        ),
        CelebrationKind.yastikMertebe => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel: '${c.title ?? ''}, ${c.detail ?? ''}',
          child: _MoneyBody(title: c.title ?? '', detail: c.detail ?? ''),
        ),
        CelebrationKind.moneyGoal => _ModalCard(
          onDismiss: onDismiss,
          semanticsLabel: '${c.title ?? ''}, ${c.detail ?? ''}',
          action: switch ((onShareGoal, c.goalId)) {
            (final share?, final id?) => MeskPrimaryButton(
              label: 'Paylaş',
              icon: PixelGlyph.iosShare,
              onPressed: () => share(id),
            ),
            _ => null,
          },
          child: _MoneyBody(title: c.title ?? '', detail: c.detail ?? ''),
        ),
        CelebrationKind.achievement => _AchievementToast(
          def: generalAchievements
              .where((d) => d.key == c.achievementKey)
              .firstOrNull,
          onDismiss: onDismiss,
        ),
      },
    );
  }
}

/// A centered pixel dialog on a black scrim; a tap anywhere dismisses it.
class _ModalCard extends StatelessWidget {
  const _ModalCard({
    required this.onDismiss,
    required this.semanticsLabel,
    required this.child,
    this.action,
  });

  final VoidCallback onDismiss;
  final String semanticsLabel;
  final Widget child;

  /// A button above "Devam".
  final Widget? action;

  @override
  Widget build(BuildContext context) => BlockSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss,
      child: ColoredBox(
        color: MeskColors.scrim,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: semanticsLabel,
                  child: DecoratedBox(
                    decoration: const ShapeDecoration(
                      color: MeskColors.surface,
                      shape: PixelBorder(color: MeskColors.accent),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          child,
                          const SizedBox(height: 12),
                          if (action case final action?) ...[
                            action,
                            const SizedBox(height: 4),
                          ],
                          _ContinueButton(onDismiss),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The headline of a card. It appears with a three-step blink, on, off, on in
/// 80 ms steps (240 ms of the 250 ms entrance, no fades), and pixel stars
/// appear around it in two frames. With reduced motion it is shown whole at
/// once and no ticker runs.
class _Headline extends StatefulWidget {
  const _Headline({required this.child});

  final Widget child;

  @override
  State<_Headline> createState() => _HeadlineState();
}

class _HeadlineState extends State<_Headline>
    with SingleTickerProviderStateMixin {
  static const _step = 80;

  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller == null && !MediaQuery.disableAnimationsOf(context)) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 250),
      )..forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _frame({required bool on, required bool secondStars}) => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
        child: Opacity(
          key: const ValueKey('celebration-headline'),
          opacity: on ? 1 : 0,
          alwaysIncludeSemantics: true,
          child: widget.child,
        ),
      ),
      const Positioned.fill(
        child: CustomPaint(
          key: ValueKey('star-frame-1'),
          painter: _StarsPainter(second: false),
        ),
      ),
      if (secondStars)
        const Positioned.fill(
          child: CustomPaint(
            key: ValueKey('star-frame-2'),
            painter: _StarsPainter(second: true),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || MediaQuery.disableAnimationsOf(context)) {
      return _frame(on: true, secondStars: true);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final ms =
            (controller.lastElapsedDuration ?? Duration.zero).inMilliseconds;
        return _frame(on: ms ~/ _step != 1, secondStars: ms >= 2 * _step);
      },
    );
  }
}

const _bigStar = [
  '...#...',
  '...#...',
  '..###..',
  '#######',
  '..###..',
  '...#...',
  '...#...',
];
const _smallStar = ['..#..', '..#..', '#####', '..#..', '..#..'];

/// The two frames of stars round a headline: the first has a big star at the
/// top left and bottom right, the second a small one at the other two
/// corners.
class _StarsPainter extends CustomPainter {
  const _StarsPainter({required this.second});

  final bool second;

  static const double _cell = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final w = (size.width / _cell).floor();
    final h = (size.height / _cell).floor();
    final px = PixelCanvas(canvas, cell: _cell);
    if (second) {
      px
        ..bitmap(_smallStar, w - 5, 0, MeskColors.accent)
        ..bitmap(_smallStar, 0, h - 5, MeskColors.accent);
    } else {
      px
        ..bitmap(_bigStar, 0, 0, MeskColors.accent)
        ..bitmap(_bigStar, w - 7, h - 7, MeskColors.accent);
    }
    px.flush();
  }

  @override
  bool shouldRepaint(_StarsPainter old) => old.second != second;
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton(this.onPressed);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      MeskTextButton('Devam', onPressed: onPressed);
}

/// "Belgeyi gör": opens the certificate this level earned.
class _CertificateButton extends StatelessWidget {
  const _CertificateButton(this.onPressed);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MeskPrimaryButton(
    label: 'Belgeyi gör',
    icon: PixelGlyph.workspacePremiumOutlined,
    onPressed: onPressed,
  );
}

final TextStyle _cardTitle = MeskType.titleItalic.copyWith(
  fontSize: 28,
  height: 1.15,
);
final TextStyle _cardLevel = MeskType.levelNumber.copyWith(fontSize: 30);
final TextStyle _cardText = MeskType.body14.copyWith(
  color: MeskColors.muted,
  height: 1.2,
);
final TextStyle _headlineLevel = _cardLevel.copyWith(color: MeskColors.accent);
final TextStyle _headlineTitle = _cardTitle.copyWith(color: MeskColors.accent);

class _LevelUpBody extends StatelessWidget {
  const _LevelUpBody({
    required this.skillName,
    required this.fromLevel,
    required this.toLevel,
    required this.viaBonus,
  });

  final String skillName;
  final int? fromLevel;
  final int toLevel;
  final bool viaBonus;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      MeskLabel(skillName),
      _Headline(
        child: Text(levelChangeText(fromLevel, toLevel), style: _headlineLevel),
      ),
      Text(
        levelHoursLabel(toLevel),
        textAlign: TextAlign.center,
        style: _cardTitle,
      ),
      if (viaBonus) const Text('(bağ bonusu)', style: MeskType.caption),
    ],
  );
}

/// Milestone levels (10, 25, 50, 75, 99) take the whole screen and show a
/// gold-framed badge.
class _MilestoneScreen extends StatelessWidget {
  const _MilestoneScreen({
    required this.skillName,
    required this.fromLevel,
    required this.toLevel,
    required this.viaBonus,
    required this.onDismiss,
    this.onShowCertificate,
  });

  final String skillName;
  final int? fromLevel;
  final int toLevel;
  final bool viaBonus;
  final VoidCallback onDismiss;
  final VoidCallback? onShowCertificate;

  @override
  Widget build(BuildContext context) {
    final from = fromLevel;
    final showCertificate = onShowCertificate;
    return BlockSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onDismiss,
        child: ColoredBox(
          color: MeskColors.bg,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label:
                      '$skillName ${levelChangeText(from, toLevel)}, '
                      '${levelHoursLabel(toLevel)}',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 14,
                    children: [
                      _MilestoneBadge(toLevel),
                      const SizedBox(height: 6),
                      MeskLabel(skillName),
                      _Headline(
                        child: Text(
                          levelChangeText(from, toLevel),
                          style: _headlineLevel,
                        ),
                      ),
                      Text(
                        levelHoursLabel(toLevel),
                        textAlign: TextAlign.center,
                        style: _cardTitle.copyWith(fontSize: 36),
                      ),
                      if (viaBonus)
                        const Text('(bağ bonusu)', style: MeskType.caption),
                      if (showCertificate != null)
                        _CertificateButton(showCertificate),
                      _ContinueButton(onDismiss),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A square badge in a double pixel frame with the level number.
class _MilestoneBadge extends StatelessWidget {
  const _MilestoneBadge(this.level);

  final int level;

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 112,
    padding: const EdgeInsets.all(5),
    decoration: const ShapeDecoration(
      shape: PixelBorder(color: MeskColors.accent),
    ),
    child: DecoratedBox(
      decoration: const ShapeDecoration(
        color: MeskColors.surface,
        shape: PixelBorder(color: MeskColors.accent),
      ),
      child: Center(
        child: Text(
          '$level',
          style: MeskType.bigNumber.copyWith(color: MeskColors.accent),
        ),
      ),
    ),
  );
}

/// "???" that turns into the tier's hours, then what they mean, in hard
/// steps over 1600 ms. With reduced motion the end state shows at once.
class _HiddenTierBody extends StatefulWidget {
  const _HiddenTierBody({required this.skillName, required this.tier});

  final String skillName;
  final HiddenTier tier;

  @override
  State<_HiddenTierBody> createState() => _HiddenTierBodyState();
}

class _HiddenTierBodyState extends State<_HiddenTierBody>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller == null && !MediaQuery.disableAnimationsOf(context)) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = _cardTitle.copyWith(fontSize: 36);
    final controller = _controller;
    final reduced = MediaQuery.disableAnimationsOf(context);
    Widget body(double t) {
      final unknown = !reduced && t < 0.5;
      final named = reduced || t >= 0.5;
      final described = reduced || t >= 0.75;
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          MeskLabel(widget.skillName),
          _Headline(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: unknown ? 1 : 0,
                  child: Text('???', style: style),
                ),
                Opacity(
                  opacity: named ? 1 : 0,
                  child: Text(
                    hiddenTierLabel(widget.tier),
                    textAlign: TextAlign.center,
                    style: style.copyWith(color: MeskColors.accent),
                  ),
                ),
              ],
            ),
          ),
          Opacity(
            opacity: described ? 1 : 0,
            child: Text(
              'Bu yetenekte ${hiddenTierLabel(widget.tier)} emeği geçtin.',
              textAlign: TextAlign.center,
              style: _cardText,
            ),
          ),
        ],
      );
    }

    if (controller == null || reduced) return body(1);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => body(controller.value),
    );
  }
}

class _GoalBody extends StatelessWidget {
  const _GoalBody({required this.skillName, required this.targetSeconds});

  final String skillName;
  final int targetSeconds;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      const MeskLabel('Hedef'),
      _Headline(child: Text('Hedefe ulaştın', style: _headlineTitle)),
      Text(
        '$skillName · ${formatHours(targetSeconds)}',
        textAlign: TextAlign.center,
        style: _cardText,
      ),
    ],
  );
}

/// A Kese card: "Yastık: Sandık" or "Muradına erdin", and the line under it.
class _MoneyBody extends StatelessWidget {
  const _MoneyBody({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      const MeskLabel('Kese'),
      _Headline(
        child: Text(title, textAlign: TextAlign.center, style: _headlineTitle),
      ),
      Text(detail, textAlign: TextAlign.center, style: _cardText),
    ],
  );
}

/// A finished mosaic panel: the panel itself, then its name and its hours.
class _PanelBody extends StatelessWidget {
  const _PanelBody({required this.number, required this.panel});

  /// 1-based.
  final int number;
  final MosaicPanel? panel;

  @override
  Widget build(BuildContext context) {
    final panel = this.panel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        const MeskLabel('Çini mozaiği'),
        if (panel != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: SizedBox(width: 180, child: MosaicPanelView(panel: panel)),
          ),
        _Headline(child: Text('Pano tamamlandı', style: _headlineTitle)),
        Text(
          '$number. pano · 50 saat emek',
          textAlign: TextAlign.center,
          style: _cardText,
        ),
      ],
    );
  }
}

/// A small card above the navigation bar that leaves after four seconds
/// or on a tap; the app stays usable underneath.
class _AchievementToast extends StatefulWidget {
  const _AchievementToast({required this.def, required this.onDismiss});

  final AchievementDef? def;
  final VoidCallback onDismiss;

  @override
  State<_AchievementToast> createState() => _AchievementToastState();
}

class _AchievementToastState extends State<_AchievementToast>
    with SingleTickerProviderStateMixin {
  static const _life = Duration(seconds: 4);

  late final _controller = AnimationController(vsync: this, duration: _life);

  @override
  void initState() {
    super.initState();
    if (widget.def == null) {
      // Unknown key (e.g. from a newer backup): nothing to show.
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDismiss());
      return;
    }
    _controller
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDismiss();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    if (def == null) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Material(
              color: MeskColors.surface,
              shape: const PixelBorder(color: MeskColors.accent),
              clipBehavior: Clip.hardEdge,
              child: InkWell(
                onTap: widget.onDismiss,
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    spacing: 12,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: const ShapeDecoration(
                          shape: PixelBorder(
                            color: MeskColors.accent,
                            thickness: 2,
                          ),
                        ),
                        child: const PixelIcon(
                          PixelGlyph.starOutline,
                          size: 18,
                          color: MeskColors.accent,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            const MeskLabel('Başarım açıldı'),
                            Text(def.name, style: MeskType.body15),
                            Text(def.condition, style: MeskType.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
