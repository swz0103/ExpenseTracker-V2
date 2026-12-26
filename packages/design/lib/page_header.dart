import 'package:flutter/material.dart';

import 'sizes.dart';
import 'components/one_line.dart';
import 'theme.dart';
import 'spacing.dart';

/// A tab page's title row (總覽, 紀錄, 帳戶, 更多): the title on the left
/// in 22 px and whatever sits on the right. A page opened from another
/// has `CenterHeader` instead: back, the title in the middle.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Clear room under the status bar before the title; taller when the
    // phone's text is larger.
    return Container(
      constraints: const BoxConstraints(minHeight: Controls.tall),
      margin: const EdgeInsets.only(top: Space.s2),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: OneLine(
                title,
                style: const TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A page's list under its [header], which stays put while the rest
/// scrolls under it, with no line between them. [padding] is the list's,
/// its sides the header's too.
///
/// [HeadedList.lazy] takes its lines as [LineRun]s, each line built only
/// as it comes on screen: for a list as long as the book is, such as a
/// person's dealings or a loan's payments.
class HeadedList extends StatelessWidget {
  const HeadedList({
    super.key,
    required this.header,
    required List<Widget> this.children,
    this.padding = EdgeInsets.zero,
    this.physics,
  }) : runs = null;

  const HeadedList.lazy({
    super.key,
    required this.header,
    required List<LineRun> this.runs,
    this.padding = EdgeInsets.zero,
    this.physics,
  }) : children = null;

  final Widget header;
  final List<Widget>? children;
  final List<LineRun>? runs;
  final EdgeInsets padding;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    final runs = this.runs;
    final physics = this.physics ?? FitScrollPhysics(padding.bottom);
    final listPadding = padding.copyWith(top: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: padding.left,
            right: padding.right,
            top: padding.top,
          ),
          child: header,
        ),
        Expanded(
          child: runs == null
              ? ListView(
                  physics: physics,
                  padding: listPadding,
                  children: children!,
                )
              : ListView.builder(
                  physics: physics,
                  padding: listPadding,
                  itemCount: runs.fold(0, (sum, run) => sum! + run.count),
                  itemBuilder: (context, i) {
                    for (final run in runs) {
                      if (i < run.count) return run.build(i);
                      i -= run.count;
                    }
                    return null;
                  },
                ),
        ),
      ],
    );
  }
}

/// [count] lines of a [HeadedList.lazy], the line at a place in the run
/// built by [build] when it comes on screen.
final class LineRun {
  const LineRun(this.count, this.build);

  /// One line, already made.
  LineRun.one(Widget line) : this(1, (_) => line);

  /// Each of [lines], already made.
  LineRun.each(List<Widget> lines) : this(lines.length, (i) => lines[i]);

  final int count;
  final Widget Function(int i) build;
}

/// A list that only moves when there is more than its bottom margin
/// ([slack]) to see: one whose words all fit, but for the empty room at
/// its foot, stays still under the finger.
class FitScrollPhysics extends ClampingScrollPhysics {
  const FitScrollPhysics(this.slack, {super.parent});

  final double slack;

  @override
  FitScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      FitScrollPhysics(slack, parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.maxScrollExtent > slack + 1;
}
