import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/display/amount.dart' show amountIn, spokenAmount;
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show homeCode;
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_entries/rules.dart' show goalIssues;

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goal_icon_choice.dart';
import 'goals_looks.dart';

/// Opens the form of a new goal, or of [goal], as a bottom sheet; the
/// goal's id once it is kept, null when cancelled.
Future<String?> editGoal(
  BuildContext context,
  GoalsScope scope, {
  Goal? goal,
}) => showSheet<String>(context, (_) => _GoalEditor(scope: scope, goal: goal));

/// A goal's form, the card itself: its icon and name on its own tint with
/// the target in big figures; then its colour, the month it is for, and
/// what is there already. What it takes a month is worked out as it is
/// filled in.
class _GoalEditor extends StatefulWidget {
  const _GoalEditor({required this.scope, this.goal});

  final GoalsScope scope;
  final Goal? goal;

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  GoalsScope get scope => widget.scope;

  late final YearMonth _now = YearMonth.of(scope.book.today);

  /// As it was when the form opened.
  late final Goal _start = widget.goal ?? _fresh();

  late final _name = TextEditingController(text: _start.name);
  late var _icon = _start.icon;
  late var _color = _start.color;
  late var _target = _start.target;
  late var _opening = _start.opening;
  late YearMonth? _due = switch (_start.due) {
    final due? => YearMonth.of(due),
    null => null,
  };

  /// The month last chosen, to come back to from 不設期限.
  late YearMonth _lastDue = _due ?? _inMonths(12);

  /// The icons are open to choose from.
  var _icons = false;
  String? _problem;

  /// A year from now, this month counted.
  Goal _fresh() => Goal(
    id: scope.book.newId(),
    name: '',
    icon: GoalWords.icons.first.$1,
    color: _freeColor().toARGB32(),
    target: 0,
    since: _now.asUtcMidnight,
    due: _inMonths(12).asUtcMidnight,
  );

  /// The first colour no other goal has, so two stand apart in the list.
  Color _freeColor() {
    final used = {for (final goal in scope.book.goals) goal.color};
    return AppColors.categoryColors.firstWhere(
      (color) => !used.contains(color.toARGB32()),
      orElse: () => AppColors.categoryColors.first,
    );
  }

  /// The month [months] months of saving end with, this one the first.
  YearMonth _inMonths(int months) => _now.addMonths(months - 1);

  static const _choices = [3, 6, 12, 24];

  /// How many years on the months to pick from go.
  static const _yearsAhead = 10;

  /// The earliest month it can be for: this one, or the one it was set in
  /// for a goal whose month is already over.
  YearMonth get _earliest {
    final due = _start.due;
    if (due == null) return _now;
    final was = YearMonth.of(due);
    return was.monthsUntil(_now) > 0 ? was : _now;
  }

  Goal _build(String name) => Goal(
    id: _start.id,
    name: name.trim(),
    icon: _icon,
    color: _color,
    target: _target,
    since: _start.since,
    due: _due?.asUtcMidnight,
    opening: _opening,
    puts: _start.puts,
    closedOn: _start.closedOn,
  );

  bool _changed(String name) =>
      name.trim() != _start.name ||
      _icon != _start.icon ||
      _color != _start.color ||
      _target != _start.target ||
      _opening != _start.opening ||
      _due?.asUtcMidnight != _start.due;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final goal = _build(_name.text);
    final issues = goalIssues(goal, currency: homeCode);
    if (issues.isNotEmpty) {
      setState(() => _problem = scope.page.edits.explain(issues.first));
      return;
    }
    if (!scope.looks.refusalShown(context, () => scope.book.save(goal))) {
      return;
    }
    EditGuard.close(context, goal.id);
  }

  Future<void> _ask(
    String title,
    int initial,
    ValueChanged<int> onAmount,
  ) async {
    final value = await scope.looks.calculator(
      context,
      title: title,
      initial: initial,
      color: shownColor(Color(_color)),
    );
    if (value != null && mounted) setState(() => onAmount(value));
  }

  void _setDue(YearMonth? due) => setState(() {
    _due = due;
    if (due != null) _lastDue = due;
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _name,
    builder: (context, form) =>
        EditGuard(changed: _changed(_name.text), child: form!),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(
              widget.goal == null ? GoalWords.add : GoalWords.editTitle,
              style: const TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          _card(),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: Text(problem, style: dangerText),
            ),
          if (_icons)
            GoalIconChoice(
              glyphOf: scope.looks.glyphOf,
              color: shownColor(Color(_color)),
              chosen: _icon,
              onChosen: (icon) => setState(() {
                _icon = icon;
                _icons = false;
              }),
            ),
          const SizedBox(height: Space.s3),
          _colors(),
          _heading(GoalWords.when),
          _whenChoices(),
          if (_due != null) _dueRow(),
          const SizedBox(height: Space.s2),
          _alreadyHave(),
          const SizedBox(height: Space.s3),
          _actions(),
        ],
      ),
    ),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: Space.s3, bottom: Space.s2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  /// The icon, tapped to choose another, and the name; under them the
  /// target, and what it takes a month.
  Widget _card() {
    final color = shownColor(Color(_color));
    final ink = deepOf(color);
    final monthly = GoalPlan(_build(_name.text), scope.book.today).monthly;
    return Container(
      padding: const EdgeInsets.all(Space.s4),
      decoration: BoxDecoration(
        color: tintOf(color, 0.22),
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: GoalWords.changeIcon,
                child: GestureDetector(
                  onTap: () => setState(() => _icons = !_icons),
                  child: SquareIcon(
                    scope.looks.glyphOf(_icon),
                    color,
                    size: IconTile.feature,
                  ),
                ),
              ),
              const SizedBox(width: Space.s4),
              Expanded(
                child: GoalNameField(
                  controller: _name,
                  color: ink,
                  autofocus: widget.goal == null,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s3),
          Text(
            GoalWords.target,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          scope.looks.amountTap(
            label: GoalWords.target,
            onTap: () =>
                _ask(GoalWords.target, _target, (value) => _target = value),
            minor: _target,
            currency: homeCode,
          ),
          if (monthly != null && monthly > 0)
            KeepFigures(
              child: Text(
                GoalWords.needsMonthly(scope.money(monthly)),
                style: TextStyle(fontSize: TextSize.small, color: ink),
              ),
            ),
        ],
      ),
    );
  }

  Widget _colors() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (i, color) in AppColors.categoryColors.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s2),
          SwatchButton(
            color: color,
            selected: color.toARGB32() == _color,
            onTap: () => setState(() => _color = color.toARGB32()),
          ),
        ],
      ],
    ),
  );

  /// 3 個月, 半年, 1 年 and 2 年 from this month on, and 不設期限.
  Widget _whenChoices() => Wrap(
    spacing: Space.s2,
    children: [
      for (final months in _choices)
        ChoicePill(
          label: GoalWords.inMonths(months),
          background: PressColors.choice,
          selected: _due == _inMonths(months),
          onTap: () => _setDue(_inMonths(months)),
        ),
      ChoicePill(
        label: GoalWords.openEnded,
        background: PressColors.choice,
        selected: _due == null,
        onTap: () => _setDue(_due == null ? _lastDue : null),
      ),
    ],
  );

  /// The month itself, on a row that opens the months to pick from.
  Widget _dueRow() {
    final due = GoalWords.dueBy(formatYMMM(_due!.asUtcMidnight));
    return ReadAsButton(
      label: due,
      onTap: _pickDue,
      child: ButtonFace(
        onTap: _pickDue,
        color: PressColors.choice,
        child: Row(
          children: [
            const GlyphIcon(Glyph.calendar, size: 18, color: AppColors.muted),
            const SizedBox(width: Space.s2),
            Expanded(
              child: Text(
                due,
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const GlyphIcon(Glyph.next, size: 15, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDue() async {
    final due = _due!;
    final picked = await pickMonth(
      context,
      chosen: (due.year, due.month),
      now: (_now.year, _now.month),
      earliest: (_earliest.year, _earliest.month),
      latest: (_earliest.year + _yearsAhead, DateTime.monthsPerYear),
    );
    if (picked != null && mounted) {
      _setDue(YearMonth(picked.$1, picked.$2));
    }
  }

  /// What is there for it already, on a row to tap.
  Widget _alreadyHave() => ReadAsButton(
    label: '${GoalWords.alreadyHave} ${spokenAmount(_opening)}',
    onTap: _askOpening,
    child: ButtonFace(
      onTap: _askOpening,
      color: PressColors.choice,
      child: Row(
        children: [
          const Expanded(
            child: Text(
              GoalWords.alreadyHave,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            amountIn(_opening, homeCode),
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );

  void _askOpening() =>
      _ask(GoalWords.alreadyHave, _opening, (value) => _opening = value);

  Widget _actions() => Row(
    children: [
      const Expanded(child: CancelButton()),
      const SizedBox(width: Space.s2),
      Expanded(
        flex: 2,
        child: PanelButton(Words.save, color: AppColors.accent, onTap: _save),
      ),
    ],
  );
}
