// The loan figures the tests before D144 read, each now one reading of
// a [LoanProgress] with no count of its own (the inferred fallback).
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/src/calc/loan_plan.dart';
import 'package:ledger_loans/src/calc/loan_progress.dart';

LoanProgress _progress({
  required int? owed,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  required DateTime? start,
  required DateTime today,
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  DateTime? since,
  int? borrowed,
}) => LoanProgress(
  owed: owed,
  rate: rate,
  months: months,
  repay: repay,
  start: start,
  today: today,
  paid: [...paid],
  whole: [...whole],
  since: since,
  borrowed: borrowed,
);

/// [LoanProgress.plan] of a loan with no count of its own.
LoanPlan? currentLoanPlan({
  required int? owed,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  required DateTime? start,
  required DateTime today,
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  DateTime? since,
  int? borrowed,
}) => _progress(
  owed: owed,
  rate: rate,
  months: months,
  repay: repay,
  start: start,
  today: today,
  paid: paid,
  whole: whole,
  since: since,
  borrowed: borrowed,
).plan;

/// [LoanProgress.thisPeriod] of a loan with no count of its own.
LoanPeriod? currentLoanPeriod({
  required int? owed,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  required DateTime? start,
  required DateTime today,
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  DateTime? since,
  int? borrowed,
}) => _progress(
  owed: owed,
  rate: rate,
  months: months,
  repay: repay,
  start: start,
  today: today,
  paid: paid,
  whole: whole,
  since: since,
  borrowed: borrowed,
).thisPeriod;

/// [LoanProgress.overdue] of a loan with no count of its own.
int paymentsOverdue(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  LoanOwing? terms,
  DateTime? since,
  int? borrowed,
}) => _progress(
  owed: terms?.owed,
  rate: terms?.rate,
  months: terms?.months ?? 100000,
  repay: terms?.repay ?? LoanRepay.even,
  start: start,
  today: today,
  paid: paid,
  whole: whole,
  since: since,
  borrowed: borrowed,
).overdue;
