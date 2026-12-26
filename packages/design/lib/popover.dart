import 'keyboard.dart';

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'shape.dart';
import 'spacing.dart';
import 'theme.dart';
import 'words/words.dart';

/// Opens what [build] makes as a card floating [above] dp off the
/// screen's foot, over the page blurred; a tap off the card, or the
/// phone's back, closes it with none. [build] is given what to call with
/// the value chosen.
///
/// The form keeps its place under it: picking a day for a record leaves
/// the amount and keypad where they were, in sight through the blur.
Future<T?> showPopover<T>(
  BuildContext context, {
  required double above,
  required Widget Function(ValueChanged<T> done) build,
}) {
  letKeyboardGo();
  return showGeneralDialog<T>(
    context: context,
    barrierColor: Colors.transparent,
    barrierDismissible: false,
    transitionDuration: Motion.short3,
    pageBuilder: (context, _, _) =>
        _Popover<T>(above: above < 0 ? 0 : above, content: build),
  );
}

/// Done once the page [context] is on has come fully into sight: what is
/// measured on it before then, such as for [showPopover]'s `above`, is
/// where it was on the way in.
Future<void> settled(BuildContext context) {
  final coming = ModalRoute.of(context)?.animation;
  if (coming == null || coming.status != AnimationStatus.forward) {
    return Future.value();
  }
  final done = Completer<void>();
  void heard(AnimationStatus status) {
    if (status == AnimationStatus.forward) return;
    coming.removeStatusListener(heard);
    done.complete();
  }

  coming.addStatusListener(heard);
  return done.future;
}

class _Popover<T> extends StatelessWidget {
  const _Popover({required this.above, required this.content});

  final double above;
  final Widget Function(ValueChanged<T> done) content;

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: Words.cancel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: navigator.pop,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: ColoredBox(color: AppColors.ink.withValues(alpha: 0.12)),
            ),
          ),
        ),
        SafeArea(
          // [above] is measured from the screen's foot, inset and all.
          bottom: false,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: Space.s3),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Material(
                        color: AppColors.dialog,
                        elevation: 6,
                        borderRadius: BorderRadius.circular(Radii.large),
                        child: Padding(
                          padding: const EdgeInsets.all(Space.s3),
                          child: content((value) => navigator.pop(value)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: above + Space.s2),
            ],
          ),
        ),
      ],
    );
  }
}
