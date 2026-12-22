import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/words/words.dart';
import 'package:flutter/widgets.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/record_menu_messages.dart';

/// What a long press on a record offers (H2, 2026-12-20): its category,
/// its account and its day changed without opening it, 代墊 for someone,
/// 多選 to pick it among others, and 刪除 last, in red. A choice left
/// null is not offered: [onCategory] and [onAccount] for spending and
/// income, [onDate] and [onLend] where the record can be opened to change,
/// [onLend] for spending paid for no one yet in the book's own currency.
List<DotsItem> entryMenu({
  required VoidCallback? onCategory,
  required VoidCallback? onAccount,
  required VoidCallback? onDate,
  required VoidCallback? onLend,
  required VoidCallback onPick,
  required VoidCallback onDelete,
}) => [
  if (onCategory != null)
    DotsItem(Glyph.categories, RecordMenuWords.changeCategory, onCategory),
  if (onAccount != null)
    DotsItem(Glyph.wallet, RecordMenuWords.changeAccount, onAccount),
  if (onDate != null)
    DotsItem(Glyph.calendar, RecordMenuWords.changeDate, onDate),
  if (onLend != null) DotsItem(Glyph.people, RecordMenuWords.makeLend, onLend),
  DotsItem(Glyph.check, RecordMenuWords.pickMany, onPick),
  DotsItem(Glyph.trash, Words.delete, onDelete, danger: true),
];

/// Whether [e] can become 代墊 from the menu: spending of the book's own
/// currency, not a refund and not already written with others.
bool canLend(AccountReader accounts, Entry e) =>
    e.type == EntryType.expense &&
    !e.isRefund &&
    e.group == null &&
    e.parts.isEmpty &&
    accounts.resolve(e.account).currency == homeCode;
