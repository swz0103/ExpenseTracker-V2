import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/motion.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

/// Pills on one row that slides sideways and fades out at its end, the
/// chosen one filled and brought into sight: what narrows a long list.
class SlidingPills extends StatefulWidget {
  const SlidingPills({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<SlidingPills> createState() => _SlidingPillsState();
}

class _SlidingPillsState extends State<SlidingPills> {
  final _scroll = ScrollController();
  final _chosen = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.selected != 0) _bringIn();
  }

  @override
  void didUpdateWidget(SlidingPills old) {
    super.didUpdateWidget(old);
    if (widget.selected == old.selected &&
        listEquals(widget.labels, old.labels)) {
      return;
    }
    _pills = _masked();
    if (widget.selected != old.selected) _bringIn();
  }

  /// The row as last built: a save under it builds the page again, not the
  /// pills, which are the same.
  late Widget _pills = _masked();

  /// Slides the row, and only the row, until the chosen pill is in the
  /// middle of it, or as near as the row goes.
  void _bringIn() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final pill = _chosen.currentContext?.findRenderObject();
    if (!mounted || pill == null || !_scroll.hasClients) return;
    unawaited(
      _scroll.position.ensureVisible(
        pill,
        alignment: 0.5,
        duration: Motion.of(context, Motion.short4),
      ),
    );
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _pills;

  Widget _masked() => ShaderMask(
    // The row fades out before the buttons: there is more to slide to.
    blendMode: BlendMode.dstIn,
    shaderCallback: (box) => LinearGradient(
      colors: const [AppColors.ink, AppColors.none],
      stops: [1 - _fade / box.width, 1],
    ).createShader(box),
    child: _row(),
  );

  static const _fade = Space.s3;

  Widget _row() => SingleChildScrollView(
    controller: _scroll,
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.only(right: _fade),
    child: Row(
      children: [
        for (final (i, label) in widget.labels.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s1),
          KeyedSubtree(
            key: i == widget.selected ? _chosen : null,
            child: ChoicePill(
              label: label,
              selected: i == widget.selected,
              onTap: () => widget.onSelected(i),
            ),
          ),
        ],
      ],
    ),
  );
}

/// A button at the end of such a row, the search or 篩選, one as large as
/// the other: filled in the accent, with how many filters are on
/// ([count]), while any narrows the list.
class NarrowButton extends StatelessWidget {
  const NarrowButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.count = 0,
  });

  final Glyph glyph;
  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = count > 0;
    return Tooltip(
      message: on ? '$label（$count）' : label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: Space.target),
        child: ButtonFace(
          color: on ? solidFill(AppColors.accent) : PressColors.button,
          onTap: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GlyphIcon(
                glyph,
                size: 16,
                color: on ? solidInk(AppColors.accent) : AppColors.accent,
              ),
              if (on) ...[
                const SizedBox(width: Space.s2),
                Text(
                  '$count',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: solidInk(AppColors.accent),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
