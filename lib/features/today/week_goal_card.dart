import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/views.dart';
import '../../domain/day.dart';
import '../../domain/format.dart';
import '../../domain/goal_plan.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/progress_ring.dart';
import '../goals/goal_plan_providers.dart';
import '../goals/pace_copy.dart';
import '../goals/week_strip.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// "hedef 100 sa · 31 Mart"; the year is shown only for deadlines more than
/// a year away.
String goalTargetLine(GoalPlanView view, LocalDay today) {
  final target = 'hedef ${formatHours(view.goal.targetSeconds)}';
  final deadline = view.goal.deadline;
  if (deadline == null) return '$target · son tarih yok';
  final date = deadline.toDateTime();
  final far = today.daysUntil(deadline) > 365;
  return '$target · ${far ? formatDate(date) : formatDayMonth(date)}';
}

/// The "Bu hafta" card of Today: one page per active goal (behind first),
/// paged horizontally with dots. Every page gets the height of the tallest,
/// so the screen does not jump while paging. Tapping a page opens its plan.
class WeekGoalCard extends StatefulWidget {
  const WeekGoalCard({super.key, required this.plans, required this.today});

  /// Non-empty, in display order.
  final List<GoalPlanView> plans;
  final LocalDay today;

  @override
  State<WeekGoalCard> createState() => _WeekGoalCardState();
}

class _WeekGoalCardState extends State<WeekGoalCard> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plans = widget.plans;
    final page = math.min(_page, plans.length - 1);
    Widget pageOf(GoalPlanView v) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: _GoalPage(view: v, today: widget.today),
    );
    return MeskCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/plan/${plans[page].goal.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                const Expanded(child: MeskLabel('Bu hafta')),
                if (plans.length > 1)
                  _PageDots(count: plans.length, index: page),
              ],
            ),
          ),
          _TallestPage(
            sizers: [for (final v in plans) ExcludeFocus(child: pageOf(v))],
            pager: PageView(
              controller: _controller,
              onPageChanged: (i) => setState(() => _page = i),
              children: [for (final v in plans) pageOf(v)],
            ),
          ),
        ],
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Hedef ${index + 1} / $count',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: i == index ? 14 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? MeskColors.accent : MeskColors.track,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}

/// One goal: name and level, target, the week ring, the day strip, the pace
/// copy and "Odaklan".
class _GoalPage extends StatelessWidget {
  const _GoalPage({required this.view, required this.today});

  final GoalPlanView view;
  final LocalDay today;

  @override
  Widget build(BuildContext context) {
    final plan = view.plan;
    final skill = view.skill.skill;
    final suggestion = suggestionLine(plan);
    final streak = streakLine(plan);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Name and target share a line when they fit; otherwise the
        // target moves under the name, which keeps the full width.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 8,
              children: [
                Flexible(
                  child: Text(
                    skill.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MeskType.sectionTitle,
                  ),
                ),
                Text(
                  'Sv. ${view.skill.level}',
                  style: MeskType.levelNumber.copyWith(
                    fontSize: 17,
                    color: MeskColors.muted,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(goalTargetLine(view, today), style: MeskType.caption),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _WeekProgress(plan),
        const SizedBox(height: 14),
        WeekStrip(days: plan.days, height: 34),
        const SizedBox(height: 14),
        Text(paceLine(plan), style: MeskType.body14),
        const SizedBox(height: 4),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  if (suggestion != null)
                    Text(suggestion, style: MeskType.caption),
                  if (streak != null)
                    Text(
                      streak,
                      style: MeskType.caption.copyWith(
                        color: MeskColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            MeskPrimaryButton(
              key: ValueKey('week-goal-focus-${skill.id}'),
              label: 'Odaklan',
              icon: PixelGlyph.playArrowRounded,
              onPressed: () => context.go('/odak?skill=${skill.id}'),
            ),
          ],
        ),
      ],
    );
  }
}

/// The gold ring of done / target with the two numbers next to it.
class _WeekProgress extends StatelessWidget {
  const _WeekProgress(this.plan);

  final GoalWeekPlan plan;

  @override
  Widget build(BuildContext context) {
    final target = plan.weekTargetSeconds;
    final done = plan.weekDoneSeconds;
    final ratio = target > 0 ? done / target : 0.0;
    return Row(
      spacing: 14,
      children: [
        ProgressRing(
          value: ratio,
          size: 56,
          strokeWidth: 4,
          color: MeskColors.accent,
          child: target > 0
              ? Text(
                  formatPercent(ratio),
                  style: MeskType.levelNumber.copyWith(fontSize: 15),
                )
              : null,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text.rich(
                TextSpan(
                  style: MeskType.levelNumber.copyWith(fontSize: 26),
                  children: [
                    TextSpan(text: formatDuration(done)),
                    if (target > 0)
                      TextSpan(
                        text: ' / ${formatDuration(target)}',
                        style: const TextStyle(
                          fontSize: 18,
                          color: MeskColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                target > 0 ? 'yapılan / haftanın hedefi' : 'bu hafta yapılan',
                style: MeskType.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Lays [pager] out at the height of the tallest of [sizers]. The sizers are
/// laid out to be measured only: never painted, hit, focused, read out, or
/// found by finders.
class _TallestPage extends MultiChildRenderObjectWidget {
  _TallestPage({required Widget pager, required List<Widget> sizers})
    : super(children: [pager, ...sizers]);

  @override
  MultiChildRenderObjectElement createElement() => _TallestPageElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTallestPage();
}

class _TallestPageElement extends MultiChildRenderObjectElement {
  _TallestPageElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final pager = children.firstOrNull;
    if (pager != null) visitor(pager);
  }
}

class _TallestParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderTallestPage extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TallestParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TallestParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TallestParentData) {
      child.parentData = _TallestParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final pager = firstChild!;
    var height = 0.0;
    for (var c = childAfter(pager); c != null; c = childAfter(c)) {
      c.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      height = math.max(height, c.size.height);
    }
    pager.layout(BoxConstraints.tightFor(width: width, height: height));
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(firstChild!, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      firstChild!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      visitor(firstChild!);
}

/// Shown instead of [WeekGoalCard] while no goal is active: invites to set
/// one, picking the skill first.
class WeekGoalInvite extends StatelessWidget {
  const WeekGoalInvite({super.key, required this.skills});

  /// Skills that can get a goal (not archived).
  final List<SkillView> skills;

  Future<void> _start(BuildContext context) async {
    if (skills.isEmpty) {
      await context.push('/yetenekler/yeni');
      return;
    }
    final sorted = [...skills]
      ..sort((a, b) => trCompare(a.skill.name, b.skill.name));
    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: MeskColors.surface,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(0, 20, 0, 12),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: MeskLabel('Hangi yetenek için?'),
            ),
            for (final v in sorted)
              ListTile(
                minTileHeight: 48,
                title: Text(v.skill.name, style: MeskType.body15),
                trailing: Text('Sv. ${v.level}', style: MeskType.caption),
                onTap: () => Navigator.pop(context, v.skill.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    await context.push('/hedef/$picked');
  }

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const MeskLabel('Bu hafta'),
        const SizedBox(height: 12),
        Text(
          'Bir hedef koy, haftalık planını çıkarayım.',
          style: MeskType.sectionTitle.copyWith(fontSize: 22, height: 1.15),
        ),
        const SizedBox(height: 6),
        const Text(
          'Kalan süreyi haftalara bölerim; her gün ne kadarın yeteceğini '
          'görürsün.',
          style: MeskType.caption,
        ),
        const SizedBox(height: 16),
        MeskPrimaryButton(
          label: 'Hedef koy',
          icon: PixelGlyph.flagOutlined,
          onPressed: () => _start(context),
        ),
      ],
    ),
  );
}
