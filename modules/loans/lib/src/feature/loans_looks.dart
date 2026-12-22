import 'package:design/glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

/// What the app draws and does for 代墊與借貸 and its pages: an account's
/// action tile, the same on every account's page, and a new person paid
/// for, as an account is opened through the app's book.
final class LoansLooks {
  const LoansLooks({required this.action, required this.addPerson});

  /// One of an account's actions under its figure; `solid` for the one to
  /// do first, 收回 or 記一筆還款.
  final Widget Function({
    required Glyph icon,
    required String label,
    required VoidCallback onTap,
    required bool solid,
  })
  action;

  /// Adds someone called `name`, owing nothing yet, to the people paid
  /// for; their account's id.
  final String Function(BookView book, String name) addPerson;
}
