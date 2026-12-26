import 'package:design/setting_topic.dart';

import 'package:design/words/words.dart';

import '../ledger/ledger.dart';

import 'package:design/display/amount.dart';

/// 放回 beside a deleted record as read out: which one it puts back.
String putBackNamed(String title) => '放回 $title';

/// Why a refund whose purchase is gone for good is not put back (D127).
const originalGoneNote = '這筆退款的原消費已永久刪除，無法再放回';

/// What to ask before putting an entry back that [hold] stands in the way
/// of (D78): the title, the yes and the words under it; null when it is
/// not asked but refused ([OriginalGone], said with [originalGoneNote]).
(String, String, String)? restoreQuestion(RestoreHold hold) => switch (hold) {
  ClosedAccounts(:final accounts) => (
    '「${accounts.map((a) => a.name).join('」「')}」已封存',
    '解除封存並放回',
    '這筆用到已封存的帳戶，要解除封存再放回嗎？',
  ),
  OriginalInTrash(:final original) => (
    '原消費也在最近刪除',
    '一起放回',
    '這筆退款的原消費「${original.entry.title}」也已刪除，要一起放回嗎？',
  ),
  OriginalGone() => null,
};

/// Why an undo left [count] deleted entries in the trash (D78): what they
/// need is asked there, one entry at a time.
String goneForGoodNote(int count) =>
    '${countOf(count, CountUnit.entries)}已從「最近刪除」永久刪除，無法復原';

String stayedInTrashNote(int count) =>
    '${countOf(count, CountUnit.entries)}沒有復原：帳戶已封存，或原消費不在帳本。'
    '可以到「最近刪除」逐筆放回。';

/// Why an undo of an import left [count] of its entries in the book: each
/// was changed since, or a refund kept in the book refunds it; and the
/// [marks] purchases it left marked as booked from a line, changed since
/// (review 94, R94-3).
String stayedInBookNote(int count, {int marks = 0}) => [
  if (count > 0) '${countOf(count, CountUnit.entries)}留在帳本裡：匯入後改過，或有退款用到它',
  if (marks > 0) '${countOf(marks, CountUnit.entries)}消費仍記著是改記的，再匯入會當作已在帳上',
].join('；');

/// What search finds in TrashSection (N8): each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class TrashTopics {
  static const trash = SettingTopic('最近刪除', words: [Words.delete, '回收', '放回']);
}
