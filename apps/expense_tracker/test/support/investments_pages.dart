import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_investments/feature/investments_module.dart';

/// 投資與股息 over [ledger], as the app opens it from 更多: the
/// investments module's page, given the app's book and frame.
Widget investmentsPage(Ledger ledger, Nav nav) => ModulePages.installed().build(
  ledger,
  nav,
  InvestmentsPages.investments,
  null,
)!;

/// The page of the holding [code] over [ledger], as the app opens it from
/// 投資與股息.
Widget holdingPage(Ledger ledger, Nav nav, String code) =>
    ModulePages.installed().build(ledger, nav, InvestmentsPages.holding, code)!;
