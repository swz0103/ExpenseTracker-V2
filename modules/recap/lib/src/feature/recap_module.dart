import 'package:core/foundation_values.dart' show BusinessDate, YearMonth;
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/recap_reads.dart';
import 'recap_looks.dart';
import 'recap_page.dart';

/// The recap module's pages.
abstract final class RecapPages {
  /// 月結回顧, opened on its month as `2026-09`; the month before today's
  /// on any other id.
  static const recap = PageKey('recap.recap');
}

/// The recap module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else.
abstract final class RecapModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('recap');

  /// Adds the module's page to [contributions]. [reads] reads the book a
  /// page is given, and [looks] is what the app draws for it; [host] is
  /// what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required RecapReads Function(BookView book) reads,
    required RecapLooks looks,
  }) {
    contributions
        .on(ShellPoints.pages)
        .add(
          owner,
          ShellPage(
            key: RecapPages.recap,
            build: (context, page) => RecapPage(
              page: page,
              reads: reads(page.book),
              looks: looks,
              month:
                  _monthOf(page.id) ?? YearMonth.of(page.book.today).previous,
            ),
          ),
        );
  }

  static YearMonth? _monthOf(String? id) {
    if (id == null ||
        !RegExp(r'^(?!0000)\d{4}-(0[1-9]|1[0-2])$').hasMatch(id)) {
      return null;
    }
    return YearMonth.of(BusinessDate.parse('$id-01').asUtcMidnight);
  }
}
