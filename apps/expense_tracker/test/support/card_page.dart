import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_cards/feature/cards_module.dart';

/// The page of the card [id] over [ledger], as the app opens it from
/// 我的帳戶: the cards module's page, given the app's book and looks.
Widget cardPage(Ledger ledger, Nav nav, String id) =>
    ModulePages.installed().build(ledger, nav, CardsPages.card, id)!;
