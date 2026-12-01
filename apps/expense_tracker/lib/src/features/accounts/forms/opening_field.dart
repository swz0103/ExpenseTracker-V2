import 'package:flutter/material.dart';

import '../../../core/messages/validation_messages.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';

import 'account_editor_state.dart';
import 'account_editor_edit_card.dart';

/// The 期初餘額 field of the account form (D134).
extension OpeningField on AccountEditorState {
  /// 期初餘額 (D134): the opening, apart from 目前餘額, with what changing
  /// it does, and why it may need to when older records are in the book.
  Widget openingGroup() => FormGroup(
    title: accountForm.kind.isDebt
        ? OpeningWords.debtTitle
        : OpeningWords.title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccountField(
          controller: openingField,
          hint: OpeningWords.title,
          number: true,
          error: accountForm.openingProblem,
        ),
        const SizedBox(height: Space.s1),
        Text(
          accountForm.backdatedAhead
              ? OpeningWords.backdated
              : OpeningWords.detail,
          style: mutedSmall,
        ),
      ],
    ),
  );
}
