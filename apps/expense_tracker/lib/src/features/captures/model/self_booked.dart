import '../../../core/ledger/ledger.dart';

/// How many purchases heard of were booked by themselves (刷卡自動入帳),
/// and what takes them out again, to wait in 通知匣 as the others.
typedef SelfBooked = ({int count, Undo undo});

/// [before] and then [after], told and taken back as one; null when
/// neither booked any.
SelfBooked? bothBooked(SelfBooked? before, SelfBooked? after) =>
    switch ((before, after)) {
      (final a?, final b?) => (
        count: a.count + b.count,
        undo: () {
          b.undo();
          a.undo();
        },
      ),
      _ => before ?? after,
    };
