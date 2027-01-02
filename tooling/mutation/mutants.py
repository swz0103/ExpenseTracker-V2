# (id, area, file, old, new)  -- old must occur exactly once in file
APP = 'apps/expense_tracker/'
SVC = APP + 'lib/src/core/ledger/services/'
T = APP + 'test/'
def flt(*files): return ('apps/expense_tracker', 'flutter test ' + ' '.join(files))
# Every read method asked with an entry dated tomorrow.
ASOF = 'test/scenarios/ledger/as_of_today_test.dart'
AREAS = {
 'core':    ('packages/core', 'dart test'),
 'trade':   ('packages/ledger/trade_costs', 'dart test'),
 'loans':   ('modules/loans', 'flutter test'),
 'entries': ('packages/ledger/entries', 'dart test'),
 'domain':  ('packages/domain', 'dart test'),
 'balance': flt('test/core/ledger/services/balance_service_test.dart', ASOF),
 # The report service stays in the app; the report's calc is the reports
 # module's (modules/reports/lib/src/calc), read by the app's report tests.
 'report':  flt('test/core/ledger/services/report_service_test.dart', ASOF, 'test/scenarios/reports'),
 'budget':  ('modules/budgets', 'flutter test'),
 'goals':   ('modules/goals', 'flutter test test/calc'),
 'recap':   ('modules/recap', 'flutter test test/calc'),
 'lottery': ('modules/lottery', 'flutter test test/calc'),
 'rates': ('modules/rates', 'flutter test test/calc'),
 'captures': ('modules/captures', 'flutter test test/calc'),
 'imports': ('modules/import_export', 'flutter test test/calc/import_prices_test.dart test/calc/line_entries_test.dart'),
 # The reading of the person's mail stays in the app.
 'mail': flt('test/features/captures/model'),
 'statement': flt('test/core/ledger/services/statement_service_test.dart','test/scenarios/cards/next_statement_test.dart', ASOF),
 'recurring': flt('test/core/ledger/services/recurring_service_test.dart'),
 'cardcycle': flt('test/scenarios/cards/billing_policy_test.dart','test/core/ledger/services/statement_service_test.dart','test/core/ledger/services/balance_service_test.dart','test/baseline/installments_baseline_test.dart','test/scenarios/cards/card_summary_test.dart', ASOF),
 # The card page's sums, in the cards module: its own tests (a book and a
 # billing policy that answer what the app's cannot) and the app's
 # on the real ledger.
 'cardsummary': [('modules/cards', 'flutter test test/calc'),
                 flt('test/scenarios/cards/card_summary_test.dart','test/scenarios/cards/next_statement_test.dart', ASOF)],
 'amount':  ('packages/design', 'flutter test test/display'),
 # What falls due, kept per change and day for the notifications and the
 # calendar: kept no longer than the change and day.
 'reminders': flt('test/scenarios/reminders/shared_plan_property_test.dart'),
 # The book on disk, its keys and its backups: each whole suite, since a
 # change in one file there shows in another's tests.
 'vault': ('infrastructure/vault', 'dart test'),
 'storage': ('infrastructure/storage', 'dart test'),
 'market': ('infrastructure/market', 'dart test'),
 'import': ('modules/import_export', 'flutter test test/calc'),
 'investments': ('modules/investments', 'flutter test test/calc'),
 # 'recurring' above is the app's service, which books them; this is the
 # module's own reckoning of what falls due.
 'recurringplan': ('modules/recurring', 'flutter test test/calc'),
}
# wide pass: for survivors, run a much broader app test set
_wide = 'flutter test test/core/ledger test/scenarios/ledger test/scenarios/entries test/scenarios/recurring test/scenarios/accounts test/features/accounts test/features/recurring test/scenarios/budgets test/scenarios/reports test/baseline test/design_system'
AREAS_WIDE = dict(AREAS)
for k in ('core','trade','loans','entries','domain','balance','report','budget','goals','recap','lottery','rates','captures','imports','mail','statement','recurring','cardcycle','cardsummary','amount'):
    AREAS_WIDE[k] = ('apps/expense_tracker', _wide)

# The packages with no mutant, and why: every other one has an area
# (test_mutate.py).
NO_MUTANTS = {
    'packages/kernel': 'works nothing out of the book: the ids, and the list '
                       'of what each module adds',
    'packages/shell': 'works nothing out: the interfaces and points a '
                      'module is given',
}

MUTANTS = []
_n = {}
def M(area, f, old, new):
    _n[area] = _n.get(area, 0) + 1
    MUTANTS.append((f'{area}-{_n[area]:02d}', area, f, old, new))

# ---------------- core: money ----------------
C = 'packages/core/lib/money/money.dart'
# The one rounding: Money.quantizeRatio, Fraction.toMinor and
# every share and cost division round by it; core-01..03 keep their ids.
RD = 'packages/core/lib/money/rounded_divide.dart'
M('core',RD,'if (n.remainder(d) * BigInt.two >= d)','if (n.remainder(d) * BigInt.two > d)')  # half-up -> half-down
M('core',RD,'quotient += BigInt.one;','quotient += BigInt.zero;')
M('core',RD,'numerator.isNegative != denominator.isNegative ? -quotient : quotient','quotient')  # sign dropped
M('core',C,'numerator * BigInt.from(10).pow(currency.scale),','numerator * BigInt.from(10).pow(currency.scale + 1),')
M('core',C,'if (denominator <= BigInt.zero) {','if (denominator < BigInt.zero) {')
M('core',C,'if (scale > currency.scale) {','if (scale >= currency.scale) {')
M('core',C,'pow(currency.scale - scale)','pow(currency.scale + scale)')
M('core',C,'if (minorUnits < minMinorUnits || minorUnits > maxMinorUnits) {','if (minorUnits <= minMinorUnits || minorUnits > maxMinorUnits) {')
M('core',C,'if (minorUnits < minMinorUnits || minorUnits > maxMinorUnits) {','if (minorUnits < minMinorUnits || minorUnits >= maxMinorUnits) {')
M('core',C,'static final maxMinorUnits = (BigInt.one << 63) - BigInt.one;','static final maxMinorUnits = (BigInt.one << 63);')
M('core',C,'weights.any((weight) => weight <= BigInt.zero)','weights.any((weight) => weight < BigInt.zero)')
M('core',C,'return byFraction != 0 ? byFraction : a.compareTo(b);','return byFraction != 0 ? byFraction : b.compareTo(a);')
M('core',C,'fractions[b].compareTo(fractions[a])','fractions[a].compareTo(fractions[b])')
M('core',C,'final sign = minorUnits.isNegative ? -BigInt.one : BigInt.one;','final sign = BigInt.one;')
M('core',C,'weights.length > 10000','weights.length >= 10000')
M('core',C,"padLeft(currency.scale + 1, '0')","padLeft(currency.scale, '0')")
M('core',C,"final sign = minorUnits.isNegative ? '-' : '';","final sign = '';")
M('core',C,'Money operator -(Money other) {\n    _requireCurrency(other);\n    return Money(currency, minorUnits - other.minorUnits);','Money operator -(Money other) {\n    _requireCurrency(other);\n    return Money(currency, minorUnits + other.minorUnits);')
M('core',C,'!_minorUnitsPattern.hasMatch(amount)','_minorUnitsPattern.hasMatch(amount)')  # 19: retargeted, the length check moved
M('core',C,'scale < 0 || scale > 18','scale < 0 || scale > 17')
M('core',C,'numerator.bitLength > 4096','numerator.bitLength >= 4096')
M('core',C,'text.length > 128','text.length >= 128')
M('core',C,"static const _whole = {ntd, 'JPY', 'KRW'};","static const _whole = {ntd, 'JPY'};")
M('core',C,'BigInt.from(10).pow(scale),','BigInt.from(10).pow(scale + 1),')
M('core',C,'amount.length > 20 ||','amount.length >= 20 ||')
M('core',C,'if (json[\'version\'] != 1 ||','if (json[\'version\'] != 2 ||')
M('core',C,'sign * unit','unit')
P = 'packages/core/lib/percent/percent.dart'
M('core',P,'if ((n % d) * 2 >= d) quotient += 1;','if ((n % d) * 2 > d) quotient += 1;')
M('core',P,'final negative = (numerator < 0) != (denominator < 0);','final negative = (numerator < 0) == (denominator < 0);')
M('core',P,'divideRounded(part * 100, whole)','divideRounded(part * 10, whole)')
M('core',P,'divideRounded(part * 1000, whole)','divideRounded(part * 100, whole)')
M('core',P,'roundHalfAwayFromZero(ratio * 100, 1)','roundHalfAwayFromZero(ratio * 100, 0)')
M('core',P,'bool isOver(int part, int whole) => part > whole;','bool isOver(int part, int whole) => part >= whole;')
M('core',P,'if (denominator == 0) {','if (denominator == 1) {')
M('core',P,'int percent(int part, int whole) =>\n    whole == 0 ? 0','int percent(int part, int whole) =>\n    whole < 0 ? 0')
# rateText moved here from the loans module.
M('core',P,'cents % 10 == 0','cents % 5 == 0')
M('core',P,"padLeft(2, '0')}'","padLeft(1, '0')}'")
M('core',P,'if (cents == 0) return','if (cents == 1) return')
F = 'packages/core/lib/money/amount_format.dart'
M('core',F,"return value < 0 ? '-$grouped' : grouped;","return value <= 0 ? '-$grouped' : grouped;")
M('core',F,'(digits.length - i) % 3 == 0','(digits.length - i) % 3 == 1')
M('core',F,'if (i > 0 && (digits.length - i)','if (i >= 0 && (digits.length - i)')
M('core',F,"fraction.codeUnitAt(decimals) >= '5'.codeUnitAt(0)","fraction.codeUnitAt(decimals) > '5'.codeUnitAt(0)")
M('core',F,'return value < 0 ? -scaled.toInt() : scaled.toInt();','return scaled.toInt();')
M('core',F,"padLeft(scale + 1, '0')","padLeft(scale, '0')")
M('core',F,"return text == '-0' ? '0' : text;","return text;")
M('core',F,"return RegExp(r'^-[0.,]+$').hasMatch(text) ? text.substring(1) : text;","return text;")
M('core','packages/core/lib/money/power_of_ten.dart','for (var i = 0; i < exponent; i++) {','for (var i = 0; i <= exponent; i++) {')
_n['core'] += 1  # core-48 was splitSign's, deleted with it; the ids after it keep theirs
M('core',F,'final scaled = product.round();','final scaled = product.floor();')
M('core',F,'final sign = minor < 0 ? \'-\' : \'\';','final sign = minor <= 0 ? \'-\' : \'\';')
R = 'packages/core/lib/money/price.dart'
M('core',R,'const priceScale = 10000;','const priceScale = 1000;')
M('core',R,'(price * priceScale).round()','(price * priceScale).floor()')
S = 'packages/core/lib/money/amount_sum.dart'
M('core',S,'roundedDivide(numerator * BigInt.from(10).pow(scale), denominator)','roundedDivide(numerator * BigInt.from(10).pow(scale + 1), denominator)')
M('core',S,'roundedDivide(numerator * BigInt.from(10)','roundedDivide(numerator.abs() * BigInt.from(10)')  # sign dropped
M('core',S,'numerator * o.denominator - o.numerator * denominator,','numerator * o.denominator + o.numerator * denominator,')
M('core',S,'n = -n;','n = n;')
M('core',S,'return gcd <= BigInt.one','return gcd < BigInt.one')

# ---------------- trade costs ----------------
CH = 'packages/ledger/trade_costs/lib/calc/charges.dart'
M('trade',CH,'const fullFeePerMillion = 1425;','const fullFeePerMillion = 1424;')
M('trade',CH,'BigInt.from(_million * BrokerDiscountRange.highest)','BigInt.from(_million ~/ 10 * BrokerDiscountRange.highest)')
M('trade',CH,'oddLot ? oddLotMinimumFee : minimumFee','oddLot ? minimumFee : oddLotMinimumFee')
M('trade',CH,'quantity.coefficient < BigInt.from(boardLotShares)','quantity.coefficient <= BigInt.from(boardLotShares)')
M('trade',CH,'if (gross.minorUnits == BigInt.zero) return gross;','if (gross.minorUnits == BigInt.one) return gross;')
M('trade',CH,'const defaultMinimumFee = 20;','const defaultMinimumFee = 21;')
M('trade',CH,'const defaultOddLotMinimumFee = 1;','const defaultOddLotMinimumFee = 2;')
M('trade',CH,'minimumFee < 0 ||','minimumFee <= 0 ||')
M('trade',CH,'oddLotMinimumFee < 0) {','oddLotMinimumFee <= 0) {')
M('trade',CH,'dayTrade ? rates.dayTradeTax : rates.stockTax','dayTrade ? rates.stockTax : rates.dayTradeTax')
M('trade',CH,'InstrumentKind.etf ||\n      InstrumentKind.receiptOrNote ||\n      InstrumentKind.warrant => rates.etfTax,','InstrumentKind.etf ||\n      InstrumentKind.receiptOrNote ||\n      InstrumentKind.warrant => rates.stockTax,')
M('trade',CH,'InstrumentKind.bondEtf => rates.bondEtfTax,','InstrumentKind.bondEtf => rates.etfTax,')
M('trade',CH,'BigInt.from(perTenThousand) ~/ BigInt.from(10000)','BigInt.from(perTenThousand) ~/ BigInt.from(1000)')
M('trade',CH,'gross.minorUnits < BigInt.from(rates.premiumThreshold)','gross.minorUnits <= BigInt.from(rates.premiumThreshold)')
M('trade',CH,'final cap = BigInt.from(rates.premiumCap);','final cap = BigInt.from(rates.premiumCap ~/ 10);')
M('trade',CH,'base * BigInt.from(rates.premiumBasisPoints)','base * BigInt.from(rates.premiumBasisPoints + 1)')
M('trade',CH,'if (!quantity.isWhole) {','if (false) {')
M('trade',CH,'if (gross.currency != _twd) {\n      throw const InvestmentException(InvestmentError.currencyMismatch);\n    }\n    if (gross.minorUnits.isNegative) {\n      throw const InvestmentException(InvestmentError.invalidInput);\n    }\n    if (!quantity','if (gross.currency != _twd) {\n      throw const InvestmentException(InvestmentError.currencyMismatch);\n    }\n    if (false) {\n      throw const InvestmentException(InvestmentError.invalidInput);\n    }\n    if (!quantity')
M('trade',CH,'final base = gross.minorUnits > cap ? cap : gross.minorUnits;','final base = gross.minorUnits > cap ? gross.minorUnits : cap;')
M('trade',CH,'Money(_twd, BigInt.zero);\n  }\n  final cap','Money(_twd, BigInt.one);\n  }\n  final cap')
RT = 'packages/ledger/trade_costs/lib/rules/taiwan_rates.dart'
M('trade',RT,'if (rates.from.compareTo(date) <= 0) return rates;','if (rates.from.compareTo(date) < 0) return rates;')
M('trade',RT,'BusinessDate(2021, 1, 1)','BusinessDate(2021, 1, 2)')
M('trade',RT,'BusinessDate(2017, 4, 28)','BusinessDate(2017, 4, 29)')
M('trade',RT,'BusinessDate(2017, 1, 1)','BusinessDate(2017, 1, 2)')
M('trade',RT,'BusinessDate(2027, 1, 1)','BusinessDate(2027, 1, 2)')
M('trade',RT,'BusinessDate(2028, 1, 1)','BusinessDate(2028, 1, 2)')
M('trade',RT,'premiumBasisPoints: 211,\n      premiumThreshold: 20000,\n      premiumCap: 10000000,\n    ),\n    TaiwanRates._(\n      from: BusinessDate(2027','premiumBasisPoints: 191,\n      premiumThreshold: 20000,\n      premiumCap: 10000000,\n    ),\n    TaiwanRates._(\n      from: BusinessDate(2027')
M('trade',RT,'from: BusinessDate(2028, 1, 1),\n      stockTax: 30,\n      dayTradeTax: 30','from: BusinessDate(2028, 1, 1),\n      stockTax: 30,\n      dayTradeTax: 15')
ST = 'packages/ledger/trade_costs/lib/calc/settlement.dart'
M('trade',ST,'TradeKind.buy => -(gross + fee)','TradeKind.buy => -(gross - fee)')
M('trade',ST,'TradeKind.sell => gross - fee - tax','TradeKind.sell => gross - fee + tax')
M('trade',ST,'TradeKind.sell => gross - fee - tax','TradeKind.sell => gross - tax')
M('trade',ST,'TradeKind.dividend => gross - fee - tax','TradeKind.dividend => gross - fee + tax')
M('trade',ST,'TradeKind.capitalReturn => gross','TradeKind.capitalReturn => gross - fee')
MD = 'packages/ledger/trade_costs/lib/rules/taiwan_market_days.dart'
M('trade',MD,'const taiwanSettlementDays = 2;','const taiwanSettlementDays = 3;')
M('trade',MD,'const taiwanSettlementDays = 2;','const taiwanSettlementDays = 1;')
M('trade',MD,'workdays: const {},','workdays: closed.workdays,')
M('trade',MD,'2025-05-01,holiday,勞動節\n','')
BD = 'packages/ledger/trade_costs/lib/calc/broker_discount.dart'
M('trade',BD,'basisPoints >= lowest &&','basisPoints > lowest &&')
M('trade',BD,'basisPoints <= highest;','basisPoints < highest;')
M('trade',BD,'static const highest = 10000;','static const highest = 10001;')
M('trade',BD,'static const lowest = 1;','static const lowest = 0;')
M('trade',BD,'final places = inUnit ? 3 : 4;','final places = inUnit ? 4 : 3;')
M('trade',BD,"int.parse(fraction.padRight(places, '0'))","int.parse(fraction.padLeft(places, '0'))")
M('trade',BD,'if (fraction.length > places)','if (fraction.length >= places)')
M('trade',BD,".length > 2) {\n    return const DiscountOutOfRange","  .length > 3) {\n    return const DiscountOutOfRange")
M('trade',BD,"number == '.')","number == '..')")
M('trade',BD,'basisPoints.clamp(lowest, highest)','basisPoints.clamp(lowest + 1, highest)')
M('trade',BD,"number.isEmpty ||","false ||")
# The board lot is one constant the fee reads.
M('trade',CH,'const boardLotShares = 1000;','const boardLotShares = 100;')
IN = 'packages/ledger/trade_costs/lib/rules/instruments.dart'
M('trade',RT,'BusinessDate(2037, 1, 1)','BusinessDate(2037, 1, 2)')
M('trade',RT,'dayTradeTax: 15,\n      etfTax: 10,\n      bondEtfTax: 0,\n      activeBondEtfTax: 0','dayTradeTax: 15,\n      etfTax: 10,\n      bondEtfTax: 10,\n      activeBondEtfTax: 0')
M('trade',RT,'dayTradeTax: 15,\n      etfTax: 10,\n      bondEtfTax: 0,\n      activeBondEtfTax: 0','dayTradeTax: 15,\n      etfTax: 10,\n      bondEtfTax: 0,\n      activeBondEtfTax: 10')
M('trade',IN,"'D' => InstrumentKind.activeBondEtf","'D' => InstrumentKind.bondEtf")
# A receipt or a note is taxed as an ETF, not as a stock.
M('trade',CH,'InstrumentKind.etf ||\n      InstrumentKind.receiptOrNote ||\n      InstrumentKind.warrant => rates.etfTax,','InstrumentKind.etf || InstrumentKind.warrant => rates.etfTax,\n      InstrumentKind.receiptOrNote => rates.stockTax,')
# So is a warrant, and a real estate trust is exempt.
M('trade',CH,'InstrumentKind.etf ||\n      InstrumentKind.receiptOrNote ||\n      InstrumentKind.warrant => rates.etfTax,','InstrumentKind.etf || InstrumentKind.receiptOrNote => rates.etfTax,\n      InstrumentKind.warrant => rates.stockTax,')
M('trade',CH,'InstrumentKind.realEstateTrust => 0,','InstrumentKind.realEstateTrust => rates.etfTax,')
M('trade',CH,'InstrumentKind.convertibleBond => rates.bondTax,','InstrumentKind.convertibleBond => rates.etfTax,')

# ---------------- loans ----------------
LP = 'modules/loans/lib/src/calc/loan_plan.dart'
M('loans',LP,'final monthlyRateDivisor = BigInt.from(120000);','final monthlyRateDivisor = BigInt.from(100000);')
M('loans',LP,'LoanRounding.halfUp => roundedDivide(numerator, denominator),','LoanRounding.halfUp => numerator ~/ denominator,')
M('loans',LP,'LoanRounding.down => numerator ~/ denominator,','LoanRounding.down => (numerator + denominator - BigInt.one) ~/ denominator,')
M('loans',LP,'const loanInterestRounding = LoanRounding.halfUp;','const loanInterestRounding = LoanRounding.down;')
M('loans',LP,'if (amount == null || amount <= 0) return null;','if (amount == null || amount < 0) return null;')
M('loans',LP,'if (months == null || months <= 0) return null;','if (months == null || months < 0) return null;')
M('loans',LP,'final last = k == months;','final last = k == months - 1;')
M('loans',LP,'for (var k = 1; k <= months; k++) {','for (var k = 1; k < months; k++) {')
M('loans',LP,'interestOn(amount, k) - interestOn(amount, k - 1)','interestOn(amount, k) - interestOn(amount, k - 2)')
M('loans',LP,'interestOn(amount, k) - interestOn(amount, k - 1)','interestOn(amount)')
M('loans',LP,'LoanRepay.even => level - interest,','LoanRepay.even => level,')
M('loans',LP,'final principal = last ? owed : wanted.clamp(0, owed);','final principal = wanted.clamp(0, owed);')
M('loans',LP,'final principal = last ? owed : wanted.clamp(0, owed);','final principal = last ? owed : wanted;')
M('loans',LP,'final principal = last ? owed : wanted.clamp(0, owed);','final principal = last ? owed : wanted.clamp(1, owed);')
M('loans',LP,'final share = keep ?? _evenShare(amount, months);','final share = keep ?? _evenShare(amount, months) + 1;')
M('loans',LP,'payment: interest + principal,','payment: principal,')
M('loans',LP,'(monthlyRateDivisor + yearly).pow(months)','(monthlyRateDivisor + yearly).pow(months - 1)')
M('loans',LP,'monthlyRateDivisor * (grown - monthlyRateDivisor.pow(months))','monthlyRateDivisor * (grown - monthlyRateDivisor.pow(months - 1))')
M('loans',LP,'last: schedule.last.payment,','last: schedule.first.payment,')
M('loans',LP,'first: schedule.first.payment,','first: schedule.last.payment,')
M('loans',LP,'if (yearly == BigInt.zero) {','if (yearly <= BigInt.zero) {')
M('loans',LP,'LoanRepay.principal => share,','LoanRepay.principal => share + 1,')
M('loans',LP,'BigInt.from(owed) * yearly * BigInt.from(forMonths),','BigInt.from(owed) * yearly,')
RA = 'modules/loans/lib/src/model/rate.dart'
M('loans',RA,'(next >= 5 ? 1 : 0)','(next > 5 ? 1 : 0)')
M('loans',RA,'hundredths <= maxLoanRate =>','hundredths < maxLoanRate =>')
M('loans',RA,'whole * 100 + kept','whole * 10 + kept')
M('loans',RA,"|| !text.contains(RegExp(r'\\d'))",'|| false')
M('loans',RA,'decimals.length > 2 ? int.parse(decimals[2]) : 0','decimals.length > 3 ? int.parse(decimals[2]) : 0')
# A rate past 100% and a rate below nothing are read as typed.
M('loans',RA,'when hundredths >= 0 &&','when hundredths >= -1 &&')
M('loans',RA,'RateRead(negative ? -hundredths : hundredths)','RateRead(hundredths)')
M('loans',RA,"wholeDigits.length > '$_wholeCap'.length","wholeDigits.length > 3")
# Below nothing by however little, too small to keep, and the
# spellings read (a trailing %, full-width).
M('loans',RA,"if (hundredths == 0 && text.contains(RegExp('[1-9]'))) {","if (hundredths == 0 && false) {")
M('loans',RA,"text.contains(RegExp('[1-9]'))","text.contains(RegExp('[0-9]'))")
M('loans',RA,"if (hundredths == 0 && text","if (hundredths <= 1 && text")
M('loans',RA,'return negative ? const RateRead(-1) : const RateTooSmall();','return const RateTooSmall();')
M('loans',RA,'return negative ? const RateRead(-1) : const RateTooSmall();','return negative ? const RateRead(0) : const RateTooSmall();')
M('loans',RA,'return negative ? const RateRead(-1) : const RateTooSmall();','return negative ? const RateRead(-1) : const RateRead(0);')
M('loans',RA,"if (text.endsWith('%')) {","if (false) {")
M('loans',RA,'text = text.substring(0, text.length - 1).trimRight();','text = text.substring(0, text.length - 1);')
M('loans',RA,'var text = halfWidth(typed).trim();','var text = typed.trim();')

# ---------------- entries ----------------
PL = 'packages/ledger/entries/lib/model/planned.dart'
M('entries',PL,'bool countsOn(DateTime day, DateTime today) => !day.isAfter(today);','bool countsOn(DateTime day, DateTime today) => day.isBefore(today);')
M('entries',PL,'bool countsOn(DateTime day, DateTime today) => !day.isAfter(today);','bool countsOn(DateTime day, DateTime today) => !day.isAfter(today.add(const Duration(days: 1)));')
M('entries',PL,'bool isPlanned(Entry e, DateTime today) => !countsOn(e.date, today);','bool isPlanned(Entry e, DateTime today) => countsOn(e.date, today);')
M('entries',PL,'const maxDaysAhead = 365;','const maxDaysAhead = 366;')
M('entries',PL,'today.day + maxDaysAhead','today.day - maxDaysAhead')
M('entries',PL,'entries.where((e) => countsOn(e.date, today))','entries.where((e) => !countsOn(e.date, today))')
ER = 'packages/ledger/entries/lib/rules/entry_rules.dart'
M('entries',ER,'e.date.isAfter(latestEntryDay(today))','!e.date.isBefore(latestEntryDay(today))')
M('entries',ER,'e.isInvestment && isPlanned(e, today)','e.isInvestment && !isPlanned(e, today)')
M('entries',ER,'else if (e.isInvestment && isPlanned(e, today))','else if (isPlanned(e, today))')
M('entries',ER,'if (e.amount <= 0 && !stock)','if (e.amount < 0 && !stock)')
M('entries',ER,'if (e.amount <= 0 && !stock)','if (e.amount <= 0)')
M('entries',ER,'if (e.amount > most)','if (e.amount >= most)')
M('entries',ER,'AmountTooLarge(maxAmountAnyCurrency),\n    if (e.fee < 0 || e.tax < 0)','AmountTooLarge(maxAmountAnyCurrency),\n    if (e.fee < 0 && e.tax < 0)')
M('entries',ER,'AmountTooLarge(maxAmountAnyCurrency),\n    if (e.fee < 0 || e.tax < 0)','AmountTooLarge(maxAmountAnyCurrency),\n    if (e.fee < 0)')
M('entries',ER,'AmountTooLarge(maxAmountAnyCurrency),\n  if (e.fee < 0 || e.tax < 0)','AmountTooLarge(maxAmountAnyCurrency),\n  if (e.fee < 0)')
M('entries',ER,'if (facts.account == null) const UnknownAccount(),','')
M('entries',ER,'if (e.account == e.to)','if (e.account != e.to)')
M('entries',ER,'else if (to == null)','else if (to != null)')
M('entries',ER,'if (_currencyOf(facts) != homeCode && e.home == null)','if (_currencyOf(facts) != homeCode)')
M('entries',ER,'if (facts.account?.kind == AccountKind.card) const CardTransferOut()','if (facts.account?.kind != AccountKind.card) const CardTransferOut()')
M('entries',ER,'if (e.fee > 0 && foreign)','if (e.fee >= 0 && foreign)')
M('entries',ER,'if (e.fee > 0 && toCard)','if (e.fee >= 0 && toCard)')
M('entries',ER,'to.currency != _currencyOf(facts) && e.received == null','to.currency != _currencyOf(facts) || e.received == null')
M('entries',ER,'if (foreign && toCard)','if (!foreign && toCard)')
M('entries',ER,'if (_currencyOf(facts) != homeCode) const ForeignInvestment()','if (_currencyOf(facts) == homeCode) const ForeignInvestment()')
M('entries',ER,'if (facts.account?.kind.isDebt ?? false) const InvestmentFromDebt()','if (!(facts.account?.kind.isDebt ?? false)) const InvestmentFromDebt()')
M('entries',ER,'-e.shares > held','-e.shares >= held')
M('entries',ER,'e.isReduction && held != null','held != null')
M('entries',ER,'!e.isReduction && e.tax > e.amount','!e.isReduction && e.tax >= e.amount')
M('entries',ER,'if (e.holding == null) const MissingHolding()','if (e.holding != null) const MissingHolding()')
M('entries',ER,'if (_isTrade(e) && e.shares <= 0)','if (_isTrade(e) && e.shares < 0)')
M('entries',ER,'e.dayTrade && e.type != EntryType.sell','e.dayTrade && e.type == EntryType.sell')
M('entries',ER,'(e.type == EntryType.sell || e.isReduction) && facts.oversells','(e.type == EntryType.sell) && facts.oversells')
M('entries',ER,'e.account != refunded.account','e.account == refunded.account')
M('entries',ER,'refunded.kind == AccountKind.card &&','refunded.kind != AccountKind.card &&')
M('entries',ER,'final most when e.amount > most','final most when e.amount >= most')
M('entries',ER,'refunded.left + refunded.own case final most','refunded.left case final most')
M('entries',ER,'=> [\n  if (e.installments < 0 || e.installments > maxInstallments)','=> [\n  if (e.installments < 0 || e.installments > maxInstallments + 1)')
M('entries',ER,'SharesTooLarge(maxShares),\n  if (e.installments < 0 || e.installments > maxInstallments)','SharesTooLarge(maxShares),\n  if (e.installments < -1 || e.installments > maxInstallments)')
M('entries',ER,'SharesTooLarge(maxShares),\n  if (e.installments < 0 || e.installments > maxInstallments)','SharesTooLarge(maxShares),\n  if (e.installments < 0 || e.installments >= maxInstallments)')
M('entries',ER,'if (e.installments > 1 &&','if (e.installments >= 1 &&')
M('entries',ER,'(e.type != EntryType.expense || account?.kind != AccountKind.card)','(e.type != EntryType.expense && account?.kind != AccountKind.card)')
M('entries',ER,'if (after < 0 && !(','if (after <= 0 && !(')
M('entries',ER,'if (e.type == EntryType.buy) ..._balanceIssues','if (e.type == EntryType.sell) ..._balanceIssues')
M('entries',ER,'if (after < 0 && !(facts.account?.kind.isDebt ?? false))','if (after < 0 && (facts.account?.kind.isDebt ?? false))')
M('entries',ER,'if (total != e.amount) SplitTotalMismatch','if (total > e.amount) SplitTotalMismatch')
M('entries',ER,'if (amount <= 0) positive = false;','if (amount < 0) positive = false;')
M('entries',ER,'d.isUtc &&\n    d.hour','d.hour')
M('entries',ER,'d.millisecond == 0 &&','true &&')
M('entries',ER,'d.microsecond == 0;','true;')
M('entries',ER,'if (e.amount < 0) const MissingAmount(trade: false),','if (e.amount <= 0) const MissingAmount(trade: false),')
M('entries',ER,"if (e.type == EntryType.transfer && (e.to ?? '').isEmpty)","if (e.type == EntryType.transfer && (e.to ?? '').isNotEmpty)")
M('entries',ER,'const maxInstallments = 60;','const maxInstallments = 61;')
RR = 'packages/ledger/entries/lib/rules/record_rules.dart'
M('entries',RR,'if (amount <= 0) const MissingAmount(trade: false),','if (amount < 0) const MissingAmount(trade: false),')
M('entries',RR,'end.isBefore(start)','!end.isAfter(start)')
M('entries',RR,'if (every < 1) const IntervalTooSmall(),','if (every < 0) const IntervalTooSmall(),')
M('entries',RR,'if (day < 1 || day > 31) const DayOutOfRange(),','if (day < 0 || day > 31) const DayOutOfRange(),')
M('entries',RR,'if (day < 1 || day > 31) const DayOutOfRange(),','if (day < 1 || day > 32) const DayOutOfRange(),')
M('entries',RR,'if (amount < 0) const MissingAmount(trade: false),\n  if (amount > max','if (amount <= 0) const MissingAmount(trade: false),\n  if (amount > max')
M('entries',RR,'name != null && name.trim().isEmpty','name != null && name.isEmpty')
M('entries',RR,'(closingDay < 1 || closingDay > 31)','(closingDay < 1 || closingDay > 30)')
M('entries',RR,'(dueDay < 1 || dueDay > 31)','(dueDay < 2 || dueDay > 31)')
M('entries',RR,'limit != null && limit < 0','limit != null && limit <= 0')
M('entries',RR,'if (limit < 0) const NegativeBudgetLimit(),','if (limit <= 0) const NegativeBudgetLimit(),')
M('entries',RR,'warning < 1 || warning > 100','warning < 1 || warning > 99')
M('entries',RR,'warning < 1 || warning > 100','warning < 2 || warning > 100')
EN = 'packages/ledger/entries/lib/model/entry.dart'
M('entries',EN,'EntryType.income when isRefund => -worth,','EntryType.income when isRefund => worth,')
M('entries',EN,'EntryType.transfer => fee,','EntryType.transfer => 0,')
M('entries',EN,'EntryType.income when !isRefund => worth,','EntryType.income => worth,')
M('entries',EN,'int get arrived => received ?? amount;','int get arrived => amount;')
M('entries',EN,'bool get isReduction => type == EntryType.dividend && shares < 0;','bool get isReduction => type == EntryType.dividend && shares <= 0;')
M('entries',EN,'type == EntryType.dividend && !isReduction ? settlement : 0;','type == EntryType.dividend ? settlement : 0;')
M('entries',EN,'if (spending == 0) return const [];','if (spending <= 0) return const [];')
M('entries',EN,'bool get _splitCounts => parts.isNotEmpty && home == null;','bool get _splitCounts => parts.isNotEmpty;')
M('entries',EN,'EntryType.dividend when isReduction => TradeKind.capitalReturn,','')
M('entries',RR,'loanRate != null && loanRate > maxLoanRate','loanRate != null && loanRate >= maxLoanRate')
# What a changed schedule gives counts from the day it was changed for, with the days before.
RM = 'packages/ledger/entries/lib/model/recurring.dart'
M('entries',RM,'if (!d.isBefore(from)) d,','d,')
M('entries',RM,'for (final d in earlierDays)','for (final d in const <DateTime>{})')
M('entries',EN,'price: type == EntryType.buy || type == EntryType.sell','price: type == EntryType.buy')
# A price a share is kept where the amount does not tell it and still makes the amount.
TP = 'packages/ledger/entries/lib/model/trade_price.dart'
M('entries',TP,'if (off.abs() >= priceScale) return null;','if (off.abs() > priceScale) return null;')
M('entries',TP,'if (steps / priceScale != price) return null;','')
M('entries',TP,'scaledPrice(amount / shares) == steps ? null : price','price')
# Which entry is the trade a broker tells of.
SM = 'packages/ledger/entries/lib/rules/same_trade.dart'
M('entries',SM,'(e.isUndated || e.date == day)','(e.date == day)')
M('entries',SM,'(e.isUndated || e.date == day)','true')
M('entries',SM,'    e.shares == shares &&\n','')
M('entries',SM,'max(100, amount)','amount')
M('entries',SM,'.abs() * 100','.abs() * 10')

# ---------------- domain ----------------
LM = 'packages/domain/lib/src/investments/lot_math.dart'
M('domain',LM,'cost * sold[i] ~/ lots[i].units;','(cost * sold[i] + lots[i].units - BigInt.one) ~/ lots[i].units;')
M('domain',LM,'final taken = sold[i] == lots[i].units\n          ? cost','final taken = sold[i] == BigInt.zero\n          ? cost')
M('domain',LM,'if (method == InvestmentCostMethod.fifo) {','if (method != InvestmentCostMethod.fifo) {')
M('domain',LM,': totalCost * quantity ~/ totalQuantity;',': (totalCost * quantity + totalQuantity - BigInt.one) ~/ totalQuantity;')
M('domain',LM,'_spread(totalCost - allocated, left, totalQuantity - quantity, keptCosts);','_spread(totalCost - allocated, left, totalQuantity, keptCosts);')
M('domain',LM,'final taken = toSell < lot.units ? toSell : lot.units;','final taken = toSell > lot.units ? toSell : lot.units;')
M('domain',LM,'quantity < BigInt.zero || quantity > totalQuantity','quantity < BigInt.zero || quantity >= totalQuantity')
M('domain',LM,'quantity < BigInt.zero || quantity > totalQuantity','quantity <= BigInt.zero || quantity > totalQuantity')
M('domain',LM,'units.lastIndexWhere((u) => u > BigInt.zero)','units.lastIndexWhere((u) => u >= BigInt.zero)')
M('domain',LM,'final share = i == last ? rest : amount * units[i] ~/ total;','final share = i == last ? rest : (amount * units[i] + total - BigInt.one) ~/ total;')
M('domain',LM,'if (expanded.remainder(divisor) != BigInt.zero) return null;','if (expanded.remainder(divisor) == BigInt.zero) return null;')
M('domain',LM,'final expanded = units * BigInt.from(newShares);','final expanded = units * BigInt.from(oldShares);')
M('domain',LM,'wholeSharesOnly ? total % unitsPerShare : BigInt.zero','wholeSharesOnly ? total ~/ unitsPerShare : BigInt.zero')
M('domain',LM,'BigInt.from(10).pow(12)','BigInt.from(10).pow(11)')
M('domain',LM,'i >= 0 && drop > BigInt.zero','i > 0 && drop > BigInt.zero')
M('domain',LM,'final taken = drop < units[i] ? drop : units[i];','final taken = drop > units[i] ? drop : units[i];')
M('domain',LM,'if (units[i] == BigInt.zero) continue;\n    final taken','final taken')
M('domain',LM,'roundedDivide(costs[i] * taken, units[i])','(costs[i] * taken) ~/ units[i]')
M('domain',LM,'final lowered = returned < basis ? returned : basis;','final lowered = returned > basis ? returned : basis;')
M('domain',LM,'if (lowered > BigInt.zero) {','if (lowered >= BigInt.zero) {')
M('domain',LM,'if (costs[i] > BigInt.zero) i,','if (costs[i] >= BigInt.zero) i,')
M('domain',LM,'costs[i] -= parts[n].minorUnits;','costs[i] += parts[n].minorUnits;')
M('domain',LM,'costs[i] -= cost;\n    droppedCost += cost;','droppedCost += cost;')
IN = 'packages/domain/lib/src/credit_cards/installments.dart'
M('domain',IN,'total - each * (count - 1)','total - each * count')
M('domain',IN,'if (count < 1 || total < 0) {','if (count < 2 || total < 0) {')
M('domain',IN,'if (count < 1 || total < 0) {','if (count < 1 || total <= 0) {')
M('domain',IN,'for (var i = 1; i < count; i++) each','for (var i = 1; i <= count; i++) each')
CB = 'packages/domain/lib/src/credit_cards/card_billing.dart'
CR = 'packages/domain/lib/src/credit_cards/card_rules.dart'
M('domain',CB,'if (day.compareTo(actual[i]) <= 0) {','if (day.compareTo(actual[i]) < 0) {')
M('domain',CB,'day = actual[i].addDays(1);','day = actual[i].addDays(2);')
M('domain',CB,'(close, _moved[close] ?? close),','(close, close),')
M('domain',CR,'if (left > 0) return BillDue(dueOn, left);','if (left >= 0) return BillDue(dueOn, left);')
M('domain',CR,'if (left == 0) return BillDueToday(dueOn);','if (left == 1) return BillDueToday(dueOn);')
M('domain',CR,'if (owed <= 0) return const BillPaid();','if (owed < 0) return const BillPaid();')
M('domain',CR,'return BillOverdue(dueOn, -left);','return BillOverdue(dueOn, left);')
M('domain',CR,'final last = payBy ?? dueOn;','final last = dueOn;')
M('domain',CR,'if (dueOn == null) return const BillNotYetBilled();','if (dueOn == null) return const BillPaid();')  # 36: dropping the line left dueOn nullable below, which does not compile
M('domain',CR,'final left = today.daysUntil(last);','final left = today.daysUntil(last) - 1;')  # 38: retargeted
M('domain',CB,'static const maxShiftDays = 7;','static const maxShiftDays = 6;')
M('domain',CB,'static const maxJoinedShiftDays = 14;','static const maxJoinedShiftDays = 13;')
M('domain',CB,'if (shift > (joined ? maxJoinedShiftDays : maxShiftDays) ||','if (shift > maxShiftDays ||')
M('domain',CB,'closesOn.compareTo(dueOn) >= 0) {','closesOn.compareTo(dueOn) > 0) {')
M('domain',CB,'if (date.compareTo(actual[i].$1) <= 0) {','if (date.compareTo(actual[i].$1) < 0) {')
M('domain',CB,'due.compareTo(close) > 0 ? due','due.compareTo(close) >= 0 ? due')
M('domain',CB,'if (date.compareTo(change.until) < 0) {','if (date.compareTo(change.until) <= 0) {')
M('domain',CB,'return date == cycle.closesOn ? cycle.closesOn : cycle.startsAfter;','return date == cycle.closesOn ? cycle.startsAfter : cycle.closesOn;')
M('domain',CB,'close.compareTo(scheduledStartsAfter) > 0 &&','close.compareTo(scheduledStartsAfter) >= 0 &&')
M('domain',CB,'close.compareTo(scheduledClose) <= 0;','close.compareTo(scheduledClose) < 0;')
M('domain',CB,'if (startsAfter.compareTo(closesOn) >= 0 ||','if (startsAfter.compareTo(closesOn) > 0 ||')
M('domain',CB,'(earlier != null && until.compareTo(earlier) <= 0)','(earlier != null && until.compareTo(earlier) < 0)')
M('domain',CB,'for (var offset = -3; offset <= 3; offset++) {','for (var offset = -3; offset <= 2; offset++) {')
M('domain',CB,'closingDay < 1 || closingDay > 31 || dueDay < 1 || dueDay > 31','closingDay < 1 || closingDay > 31 || dueDay < 2 || dueDay > 31')
M('domain',CB,'closingDay < 1 || closingDay > 31 || dueDay < 1 || dueDay > 31','closingDay < 1 || closingDay > 30 || dueDay < 1 || dueDay > 31')
HR = 'packages/domain/lib/src/investments/holding_rules.dart'
M('domain',HR,'shares > 0 ? HoldingStatus.held','shares >= 0 ? HoldingStatus.held')
# What a change of shares leaves over goes to the lots rounded down the most.
M('domain',LM,'return byRest != 0 ? byRest : a.compareTo(b);','return a.compareTo(b);')
M('domain',LM,'return byRest != 0 ? byRest : a.compareTo(b);','return byRest != 0 ? -byRest : a.compareTo(b);')
M('domain',LM,'return byRest != 0 ? byRest : a.compareTo(b);','return byRest != 0 ? byRest : b.compareTo(a);')
M('domain',LM,'for (final i in order.take(left.toInt())) {','for (final i in order.take(0)) {')
# the PDFs a bank or a broker sends, locked and packed
PK = 'packages/domain/lib/src/pdf/pdf_lock.dart'
PF = 'packages/domain/lib/src/pdf/pdf_file.dart'
PT = 'packages/domain/lib/src/pdf/pdf_text.dart'
PW = 'packages/domain/lib/src/pdf/pdf_fonts.dart'
M('domain',PK,'if (!_same(opened, check.take(opened.length).toList())) {','if (false) {')
M('domain',PK,'(!= 5, final int edition && (2 || 3 || 4))','(_, final int edition && (2 || 3 || 4))')
M('domain',PK,'if (!_same(made(check.sublist(32, 40)), check.sublist(0, 32))) {','if (false) {')
M('domain',PF,'if (++walked > 2 * _most) throw','if (++walked > 200000) throw')
M('domain',PF,'!_within(from)','from >= bytes.length')
M('domain',PF,'_lock?.open(raw, of) ?? raw','raw')
M('domain',PT,'left < other.right && right > other.left','left < other.right')
M('domain',PT,'left < other.right && right > other.left','right > other.left')
M('domain',PT,'one.left - words.last.last.right < one.size * _gap','false')
M('domain',PW,'++mapped > _mostCodes','false')
# A share's price in the app's CSV.
CE = 'packages/domain/lib/src/data_exchange/cells.dart'
M('domain',CE,'    if (text.trim().isEmpty) return 0;\n    final steps','    final steps')
M('domain',CE,'text.trim().replaceFirstMapped(AmountCell._dollar, (m) => m[1]!)','text.trim()')
M('domain',CE,'steps == null ? null : steps / priceScale','steps == null ? null : steps / 100')
M('domain',CE,'trimmedDecimals(price, _decimals, grouped: false)','trimmedDecimals(price, 2, grouped: false)')
M('domain',CE,'trimmedDecimals(price, _decimals, grouped: false)','trimmedDecimals(price, _decimals)')
M('domain','packages/domain/lib/src/data_exchange/columns.dart',"PriceCell(), whenUsed: true","PriceCell()")

# ---------------- app: balance ----------------
# Retargeted to the code of 2026-11 where the review-11 text is gone; the
# ids keep the review's numbering and intent.
BS = SVC + 'balance_service.dart'
RB = SVC + 'running_balance.dart'
M('balance',BS,'EntryType.transfer => -(e.amount + e.fee),','EntryType.transfer => -(e.amount),')
M('balance',BS,'change += e.arrived;','change += e.amount;')
M('balance',BS,'EntryType.expense => -from.billed(e, at),','EntryType.expense => from.billed(e, at),')
M('balance',BS,'EntryType.income => e.amount,','EntryType.income => -e.amount,')
M('balance',RB,'e.to == id;\n    if (!from && !into) continue;','e.to == id;\n    if (!from) continue;')  # 05 transfer in
M('balance',BS,'if (change > 0) {','if (change >= 0) {')
M('balance',BS,'outflow -= change;','outflow += change;')
M('balance',RB,'steps.add((day.microsecondsSinceEpoch, -share));','steps.add((day.microsecondsSinceEpoch, share));')
M('balance',RB,'(i < days.length && days[i] <= steps[k].$1)','(i < days.length && days[i] < steps[k].$1)')
M('balance',BS,'if (!a.inNetWorth) continue;\n      final worth = worthOf(a, until: day);','final worth = worthOf(a, until: day);')  # 10
M('balance',BS,'} else if (a.kind == AccountKind.receivable) {','} else if (a.kind == AccountKind.card) {')  # 11
M('balance',BS,'return _market.valueAtHomeOn(balance(a.id, until: day), a.currency, day);','return a.foreign && _market.rateOf(a.currency) == null ? null : _market.valueAtHomeOn(balance(a.id, until: day), a.currency, day);')  # 12 ARC-06: a currency the rates map dropped is unrated, though the dated table keeps it (cardDebt gone; the undated valueAtHome gone)
M('balance',BS,'owedBy[a.id] = -worth;','owedBy[a.id] = worth;')  # 13
M('balance',BS,'var value = balance(account, until: from);','var value = balance(account);')  # 14 the trend's first value
M('balance',BS,').changesIn(from.add(const Duration(days: 1)), today)',').changesIn(from, today)')  # 15 the first day twice
M('balance',BS,'if (points.last.day.isBefore(before)) {','if (points.last.day.isBefore(day)) {')  # 16
M('balance',BS,'points.add((day: before, value: points.last.value));','points.add((day: before, value: value));')  # 17 level between changes
M('balance',BS,'final worth = worthOf(a, until: day);','final worth = worthOf(a);')  # 18
M('balance',BS,'ratedWorthOf(a) == null &&','ratedWorthOf(a) != null &&')
M('balance',BS,'        when identical(from, own)) {','        ) {')
M('balance',RB,'return low == 0 ? 0 : totals[low - 1];','return low == 0 ? 0 : totals[low == days.length ? low - 1 : low];')
M('balance',BS,'return total + running.until(end);','return running.until(end);')
M('balance',BS,'if (!countsOn(day, today)) continue;','')  # 23 flowOf as of today
M('balance',RB,'if (!countsOn(at, day)) {','if (at.isAfter(day.add(const Duration(days: 1)))) {')  # 24 tomorrow counted
M('balance',BS,'counted: _holdings.sharesCountedOn(h.code, day),','counted: _holdings.sharesCountedOn(h.code, _today()),')  # 25
M('balance',RB,'final to = _firstAtOrAfter(last.microsecondsSinceEpoch + 1);','final to = _firstAtOrAfter(last.microsecondsSinceEpoch);')
M('balance',BS,"('flow', account, month.year, month.month, today),","('flow', account, month.year, month.month),")
M('balance',BS,"    from,\n    _today(),\n  ), () => _trend","    from,\n  ), () => _trend")
M('balance',BS,'owed -= worth;','owed += worth;')
M('balance',RB,'if (cancels.isNotEmpty) {','if (cancels.isNotEmpty && false) {')
M('balance',BS,'if (countsOn(day, at)) change -= billed;','change -= billed;')
M('balance',BS,'points.last = (day: day, value: value);','')  # the day\'s first change only
M('balance',BS,'return countsOn(first, _today()) ? first : null;','return first;')  # one dated ahead

# ---------------- report ----------------
RSV = SVC + 'report_service.dart'
# Payment by payment, what a person owes; and what counts as a visit.
OWS = 'packages/ledger/entries/lib/rules/owed_sums.dart'
# The names and their uses moved to the name service (ledger reads).
NSV = SVC + 'name_service.dart'
MTS = SVC + 'month_tallies.dart'
M('report',RSV,'month, {String? account}) => account == null','month, {String? account}) => account != null')
M('report',RSV,'e.account == account)','e.account != account)')
M('report',RSV,'for (final m in monthStarts(from, to)) {','for (final m in monthStarts(from, monthStart(to, -1))) {')  # 03
M('report',RSV,'if (!e.date.isBefore(from) && !e.date.isAfter(to)) yield e;','if (e.date.isAfter(from) && !e.date.isAfter(to)) yield e;')
M('report',RSV,'if (!e.date.isBefore(from) && !e.date.isAfter(to)) yield e;','if (!e.date.isBefore(from) && e.date.isBefore(to)) yield e;')
M('report','modules/reports/lib/src/calc/comparison.dart','    tally.expense,\n','    tally.income,\n')  # 06: 比較 from the tallies
M('report','modules/reports/lib/src/calc/period_tally.dart','_income += e.earning;','_income += e.amount;')  # 07
M('report',EN,'type == EntryType.expense && merchant.isNotEmpty;','type == EntryType.expense;')
M('report',RSV,'rows.sort((a, b) => b.$3.compareTo(a.$3));','rows.sort((a, b) => a.$3.compareTo(b.$3));')
M('report',RSV,'rows.sort((a, b) => b.$2.compareTo(a.$2));','rows.sort((a, b) => a.$2.compareTo(b.$2));')
M('report',RSV,'if (e.spending == 0) continue;','if (e.spending != 0) continue;')
M('report',OWS,'var credit = -opening;','var credit = opening;')
M('report',OWS,'credit += paid;','credit -= paid;')  # 13
M('report',RSV,'if (countsOn(e.date, _today()) && !without.contains(e.id)) e,','if (!without.contains(e.id)) e,')  # 14 owedBy as of today
M('report',OWS,'if (id != openingId && left[id]! > 0) (entries[id]!, left[id]!),','if (id != openingId && left[id]! >= 0) (entries[id]!, left[id]!),')  # 15
M('report',OWS,'for (final id in lent.reversed)','for (final id in lent)')
M('report',MTS,'income += e.earning;','income += e.spending;')  # 17 a month's income, one source
M('report',NSV,'for (final back in const [0, 1]) {','for (final back in const [0]) {')
M('report',NSV,'final month = monthStart(_today(), -back);','final month = monthStart(_today(), back);')  # 19
M('report',NSV,'(counts[b] ?? 0).compareTo(counts[a] ?? 0)','(counts[a] ?? 0).compareTo(counts[b] ?? 0)')
M('report',MTS,'dividends += e.dividendNet;','dividends += e.settlement;')
M('report',MTS,'EntryType.expense => 0,\n        EntryType.income => 1,','EntryType.expense => 1,\n        EntryType.income => 0,')  # 22 categoriesByUse's sides, kept a month at a time
M('report',NSV,'_tallies.tagUses(_today())','_tallies.tagUses(DateTime.utc(9999))')  # 23 tagStats as of today: a 預定 entry would count before its day
M('report',RSV,'countedOn(_entries.inMonth(year, month), _today());','_entries.inMonth(year, month);')
M('report',RSV,'if (!e.isVisit) continue;','if (e.isVisit) continue;')
M('report',RSV,'totals[name] = (totals[name] ?? 0) + value;','totals[name] = (totals[name] ?? 0) - value;')
M('report',RSV,'DateTime get firstDay => _entries.firstDate ?? _today();','DateTime get firstDay => _today();')
M('report',RSV,'for (final e in countedOn(entries, _today())) {','for (final e in entries) {')  # totalsOf
M('report',RSV,'    for (final e in counted) {','    for (final e in entries) {')  # flowOfEntries as of today
M('report',RSV,'int spentOn(DateTime day, {DateTime? asOf}) => countedOn(\n    _entries.onDay(day),\n    asOf ?? _today(),\n  ).fold','int spentOn(DateTime day, {DateTime? asOf}) => _entries.onDay(day).fold')
M('report',NSV,'_tallies.tagUses(_today())..sort((a, b) => b.$2.compareTo(a.$2));','_tallies.tagUses(_today())..sort((a, b) => a.$2.compareTo(b.$2));')  # tagStats order
M('report',NSV,'final byVisits = b.$2.compareTo(a.$2);','final byVisits = a.$2.compareTo(b.$2);')  # merchantStats order
M('report',RSV,"'owedBy',\n          person,\n          _today(),","'owedBy',\n          person,")
M('report',NSV,"_cache.remember(('tagStats', _today()), _tagStats);","_cache.remember(('tagStats'), _tagStats);")
M('report',NSV,'if (!counted.contains(tag)) tag,','if (false) tag,')  # 34 tags only on 預定 entries dropped
M('report',RSV,'counts[e.merchant] = (counts[e.merchant] ?? 0) + 1;','counts[e.merchant] = (counts[e.merchant] ?? 0) + 2;')
# The report's calc, in the reports module (P4-2).
RC = 'modules/reports/lib/src/calc/'
M('report',RC+'period_tally.dart','_expense += spent;','_expense -= spent;')
M('report',RC+'comparison.dart','int get left => income - expense;','int get left => income + expense;')

# ---------------- budget ----------------
# The budgets' calc, in the budgets module (P4-4).
BU = 'modules/budgets/lib/src/calc/budget_service.dart'
M('budget',BU,'(current ? _today().day : days, days)','(days, days)')
M('budget',BU,'final current = year == _today().year && month == _today().month;\n    return (current','final current = year == _today().year || month == _today().month;\n    return (current')  # 02
M('budget',BU,'if (passed >= days || passed == 0) return max(0, spent);','if (passed > days || passed == 0) return max(0, spent);')
M('budget',BU,'if (passed >= days || passed == 0) return max(0, spent);','if (passed >= days) return max(0, spent);')
M('budget',BU,'final heading = own * days ~/ passed + _roundsUp(own * days, passed);','final heading = own * days ~/ passed;')  # 05
M('budget',BU,'final heading = own * days ~/ passed + _roundsUp(own * days, passed);','final heading = own * passed ~/ days + _roundsUp(own * days, passed);')  # 06
M('budget',BU,'if (!carry || limit == 0) return limit;','if (!carry) return limit;')
M('budget',BU,'if (!carry || limit == 0) return limit;','if (carry || limit == 0) return limit;')
M('budget',BU,'if (!budget.countsIn(last.year, last.month)) return limit;','if (budget.countsIn(last.year, last.month)) return limit;')
M('budget',BU,'if (!budget.countsIn(year, month)) return 0;','if (false) return 0;')
M('budget',BU,'left.clamp(0, before)','left')
M('budget',BU,'final last = monthStart(DateTime.utc(year, month), -1);','final last = monthStart(DateTime.utc(year, month), -2);')  # 12
M('budget',BU,'final left = before - spent;','final left = before + spent;')
M('budget',BU,'total += spendingUnder(e, budget.category, _book.parentOf);','total -= spendingUnder(e, budget.category, _book.parentOf);')  # 14
M('budget',BU,'if (budget.category == allSpending) return wholeSpending','if (budget.category != allSpending) return wholeSpending')
M('budget',BU,'if (e.tags.contains(tag)) total += e.spending;','if (!e.tags.contains(tag)) total += e.spending;')
M('budget',BU,'for (final e in countedOn(_book.inMonth(year, month), _today())) {\n      if (e.tags','for (final e in _book.inMonth(year, month)) {\n      if (e.tags')
M('budget',BU,'for (final e in countedOn(_book.inMonth(year, month), _today())) {\n      total += spendingUnder','for (final e in _book.inMonth(year, month)) {\n      total += spendingUnder')  # 18
M('budget',BU,'if (budget.tag case final tag?) return spentOnTag','if (budget.tag case final tag? when false) return spentOnTag')
M('budget',BU,'if (rest * 2 < denominator) return 0;','if (rest * 2 <= denominator) return 0;')
M('budget',BU,'return numerator < 0 ? -1 : 1;','return 1;')
M('budget',BU,'return max(0, heading + standing);','return heading + standing;')
M('budget',BU,'if (original == null || original.date.isBefore(first)) {','if (original == null || !original.date.isAfter(first)) {')
M('budget',BU,'for (final e in countedOn(_book.inMonth(year, month), _today())) {\n      final of','for (final e in _book.inMonth(year, month)) {\n      final of')
M('budget',BU,'perDay: spent > 0 ? divideRounded(spent, days) : 0,','perDay: spent > 0 ? divideRounded(spent, days - 1) : 0,')
M('budget',BU,'final remaining = days - passed + 1;','final remaining = days - passed;')
M('budget',BU,'perDay: left > 0 ? left ~/ remaining : 0,','perDay: left ~/ remaining,')
M('budget',BU,'share: max(0, allowance - before) ~/ daysLeft,','share: (allowance - before) ~/ daysLeft,')
M('budget',BU,'share: max(0, allowance - before) ~/ daysLeft,','share: max(0, allowance - before - spent) ~/ daysLeft,')
M('budget',BU,'int get left => share - spent;','int get left => share;')
M('budget',BU,'forecast: passed >= forecastFrom ?','forecast: passed > forecastFrom ?')
M('budget',BU,'saved: total - spent','saved: spent - total')
M('budget',BU,'bool get overBudget => (forecast ?? 0) > total;','bool get overBudget => (forecast ?? 0) >= total;')
# What an entry touches is what spentAgainst counts;
# a refund puts nothing over; a bar fills at most all of it.
M('budget',BU,'if (entry.spending == 0) return false;','if (false) return false;')
M('budget',BU,'return spendingUnder(entry, budget.category, _book.parentOf) != 0;','return true;')
M('budget',BU,'if (entry.spending <= 0 && entry.invested == 0) return false;','if (false) return false;')
M('budget',BU,'(spent / allowance).clamp(0.0, 1.0)','(spent / allowance)')
M('budget',BU,'? allowance(budget, year, month) - budget.limitIn(year, month)','? allowance(budget, year, month)')
# What the whole budget leaves out.
M('budget',BU,'return all - left;','return all + left;')
M('budget',BU,'if (lineOf(name, _book.parentOf).any(outside.contains)) left += value;','if (outside.contains(name)) left += value;')
M('budget',BU,'total += e.spending - _leftOut(e, _book.outside);','total += e.spending;')
M('budget',BU,'return entry.spending != _leftOut(entry, _book.outside);','return true;')
M('budget',BU,'for (final e in countedOn(_book.inMonth(year, month), _today())) {\n      left +=','for (final e in _book.inMonth(year, month)) {\n      left +=')
M('budget',BU,'if (e.date != day) continue;','')
M('budget',BU,'outside: outside,\n            investing: investing,','')
# What buying shares took, its own budget.
M('budget',BU,'if (budget.category == allInvesting) return investedIn(year, month);','')
M('budget',BU,'if (budget.category == allInvesting) return bought;','')
M('budget',BU,'if (entry.spending <= 0 && entry.invested == 0) return false;','if (entry.spending <= 0) return false;')
M('budget',BU,'for (final e in countedOn(_book.inMonth(year, month), _today())) {\n      total += e.invested;','for (final e in _book.inMonth(year, month)) {\n      total += e.invested;')
# The whole budget counting them too.
M('budget',BU,'investing ?? _investing ? investedIn(year, month) : 0;','investedIn(year, month);')  # 50
M('budget',BU,'(_investing ? investedIn(year, month) : 0);','0;')
M('budget',BU,'if (investing) beside += e.invested;','')
M('budget',BU,'if (budget.category == allSpending && bought) return budget.investing;','')
# How much more than the whole budget its limits come to.
M('budget',BU,'allInvesting => bought,','allInvesting => true,')
M('budget',BU,"_ when name.startsWith('#') => false,","_ when name.startsWith('#') => true,")  # 55
M('budget',BU,'!line.any(out.contains) && !line.skip(1).any(set.containsKey),','!line.any(out.contains),')
M('budget',BU,'!line.any(out.contains) && !line.skip(1).any(set.containsKey),','!line.skip(1).any(set.containsKey),')
M('budget',BU,'if (b.countsIn(year, month)) b.category: b.limitIn','b.category: b.limitIn')
M('budget',BU,'..removeWhere((_, limit) => limit == 0);',';')
M('budget',BU,'return max(0, inside - whole);','return inside - whole;')  # 60

# ---------------- goals ----------------
# The savings goals' calc, in the goals module.
GP = 'modules/goals/lib/src/calc/goal_plan.dart'
GM = 'modules/goals/lib/src/calc/goals_month.dart'
M('goals',GP,'(target - _base + months - 1) ~/ months : 0','(target - _base) ~/ months : 0')
M('goals',GP,'(target - _base + months - 1) ~/ months : 0','(target - saved + months - 1) ~/ months : 0')
M('goals',GP,'_atLeastNone(now.monthsUntil(due) + 1)','_atLeastNone(now.monthsUntil(due))')
M('goals',GP,'bool get asks => !goal.closed && _base < target;','bool get asks => _base < target;')
M('goals',GP,'bool get asks => !goal.closed && _base < target;','bool get asks => !goal.closed && saved < target;')
M('goals',GP,'int get _putIn => _atLeastNone(putThisMonth);','int get _putIn => putThisMonth;')
M('goals',GP,'final months = over < paceMonths ? over : paceMonths;','final months = paceMonths;')
M('goals',GP,'sum += _sumOf(now.addMonths(-i));','sum += _sumOf(now.addMonths(1 - i));')
M('goals',GP,'(perMonth > _putIn ? perMonth : _putIn)','perMonth')
M('goals',GP,'if (left == 0 || perMonth <= 0) return null;','if (perMonth <= 0) return null;')
M('goals',GP,'final months = since.monthsUntil(due) + 1;','final months = since.monthsUntil(due);')
M('goals',GP,'return goal.opening + (target - goal.opening) * over ~/ months;','return target * over ~/ months;')
M('goals',GP,'final planned = plannedBy(now.previous);','final planned = plannedBy(now);')
M('goals',GP,'isJudged && saved < planned','isJudged && saved <= planned')
M('goals',GP,'final level = (target * percent + 99) ~/ 100;','final level = target * percent ~/ 100;')
M('goals',GP,'planned.monthsUntil(now) > 0','planned.monthsUntil(now) >= 0')
M('goals',GM,'int get put => need - left;','int get put => need + left;')
M('goals',GM,'final over = p.putThisMonth - (p.monthly ?? 0);','final over = p.putThisMonth;')
M('goals',GM,'if (plan.leftThisMonth > 0) (plan, plan.leftThisMonth),','(plan, plan.leftThisMonth),')
M('goals',GM,'static bool _over(GoalPlan plan) => plan.goal.closed || plan.left == 0;','static bool _over(GoalPlan plan) => plan.goal.closed;')
# Judged once a whole month after the one it was set in is over, or its last is.
M('goals',GP,'since.monthsUntil(now) > 1','since.monthsUntil(now) > 0')
M('goals',GP,' > 1 || monthsLeft == 0;',' > 1;')

# ---------------- recap ----------------
# The month review's calc, in the recap module.
RF = 'modules/recap/lib/src/calc/month_flow.dart'
RC = 'modules/recap/lib/src/calc/recap.dart'
M('recap',RF,'List<Entry>.unmodifiable(countedOn(entries, today))','List<Entry>.unmodifiable(entries)')
M('recap',RF,'Map.unmodifiable(byTopCategory(byName, parentOf)),','Map.unmodifiable(byName),')
M('recap',RF,'(left / income).clamp(0.0, 1.0)','(left / income)')
M('recap',RC,'if (count < fewestLunches) return null;','if (count == 0) return null;')
M('recap',RC,'now.largest.skip(1).take(nextShown)','now.largest.take(nextShown)')
M('recap',RC,'(spent * 100 / all).round(),','(spent * 100 / now.expense).round(),')
M('recap',RC,'if (e.note.contains(RecapWords.lunch)) return e.spending;','if (e.note == RecapWords.lunch) return e.spending;')
M('recap',RC,'visits[often.first]!.length < fewestVisits','visits[often.first]!.length < 1')
M('recap',RC,'if (byTimes != 0) return byTimes;','')
M('recap',RC,'..sort()),','),')
M('recap',RC,'if (visits.length < _fewestForHabit) return null;','')
M('recap',RC,'e.date.weekday >= DateTime.saturday','e.date.weekday > DateTime.saturday')
M('recap',RC,'if (weekends * 2 > visits.length)','if (weekends * 2 >= visits.length)')
M('recap',RC,'weekends * 5 <= visits.length','weekends * 5 < visits.length')
M('recap',RC,'if (before.expense <= 0) return null;','')
M('recap',RC,'if (less.isEmpty && more.isEmpty) return null;','')
M('recap',RC,'(cost - was) * 5 < by * 3','cost * 5 < by * 3')
M('recap',RC,'if (topOf(name, flow.parentOf) == category) cost += value;','if (name == category) cost += value;')
M('recap',RC,'if (now.entries.isEmpty) return const [];','')
M('recap',RC,'.any((e) => !isPlanned(e, today))','.isNotEmpty')

# ---------------- lottery ----------------
# The invoice lottery's calc, in the lottery module.
LP = 'modules/lottery/lib/src/calc/draw_period.dart'
LN = 'modules/lottery/lib/src/calc/winning_numbers.dart'
LC = 'modules/lottery/lib/src/calc/period_check.dart'
M('lottery',LP,'month.month.isOdd ? month : month.previous','month')
M('lottery',LP,'while (period.drawnOn.isAfter(today))','while (!period.drawnOn.isBefore(today))')
M('lottery',LP,'DateTime get drawnOn => _dayOf(2, 25);','DateTime get drawnOn => _dayOf(1, 25);')
M('lottery',LP,'_dayOf(6, 5)','_dayOf(5, 5)')
M('lottery',LP,'add(Duration(days: day - 1))','add(Duration(days: day))')
M('lottery',LP,'return left < 0 ? null : left;','return left <= 0 ? null : left;')
M('lottery',LN,'if (digits == grand) return Prize.grand;','')
M('lottery',LN,'number.endsWith(end)','number.contains(end)')
M('lottery',LN,'Prize.values.skip(2)','Prize.values.skip(3)')
M('lottery',LN,'fifth(1000, 4)','fifth(1000, 5)')
M('lottery',LN,'pays >= third.pays','pays > third.pays')
M('lottery',LN,'if (numbers.isWhole) read[DrawPeriod(month)] = numbers;','read[DrawPeriod(month)] = numbers;')
M('lottery',LN,'from.isEven || from > 11 || to != from + 1','from > 11 || to != from + 1')
M('lottery',LN,'from.isEven || from > 11 || to != from + 1','from.isEven || from > 11')
M('lottery',LN,'first.isNotEmpty && [special','[special')
M('lottery',LC,'number == null || entry.date.isAfter(today)','number == null')
M('lottery',LC,'if (entry.type != EntryType.expense) continue;','')
M('lottery',LC,'byNumber.putIfAbsent(number, () => []).add(entry)','byNumber[number] = [entry]')
M('lottery',LC,'return byDay != 0 ? byDay : a.number.compareTo(b.number);','return byDay;')
M('lottery',LC,'for (final prize in Prize.values) {','for (final prize in Prize.values.reversed) {')
# The last day to claim moves on past a day off.
M('lottery',LP,'calendar.onOrAfter(','calendar.onOrBefore(')

# ---------------- rates ----------------
# The exchange rates' calc, in the rates module.
RE = 'modules/rates/lib/src/calc/exchange.dart'
RD = 'modules/rates/lib/src/calc/rate_days.dart'
RL = 'modules/rates/lib/src/calc/rate_line.dart'
M('rates',RE,'back ? sum * worth : sum / worth','back ? sum / worth : sum * worth')
M('rates',RE,'double get sum => hundredths / 100;','double get sum => hundredths / 10;')
M('rates',RE,'back: back ?? !this.back','back: back ?? this.back')
M('rates',RD,'a.day.compareTo(b.day)','b.day.compareTo(a.day)')
M('rates',RD,'on.day.isAfter(by)','!on.day.isBefore(by)')
M('rates',RD,'if (on.worth.containsKey(code)) return on;','return on;')
M('rates',RD,'Duration(days: DateTime.daysPerWeek)','Duration(days: 1)')
M('rates',RD,'now.worth[code]! / before.worth[code]! - 1','now.worth[code]! / before.worth[code]!')
M('rates',RL,'monthsAfter(last.$1, -span.months)','monthsAfter(last.$1, -1)')
M('rates',RL,'!d.$1.isBefore(from)','d.$1.isAfter(from)')
M('rates',RL,'last / days.first.$2 - 1','days.first.$2 / last - 1')
M('rates',RL,'worth < 0.01 ? 1000 : 1','worth <= 0.01 ? 1000 : 1')
M('rates',RL,'shown >= 10','shown > 10')
M('rates',RL,'shown >= 1\n','shown > 1\n')
M('rates',RL,'int get _places => decimals + 2;','int get _places => decimals;')
M('rates',RL,'decimals > 0 && rest % 10 == 0','decimals > 0 && rest % 10 != 0')
# The rates of the moment, over those of the day.
M('rates',RD,'static const _slip = 0.1;','static const _slip = 0.5;')
M('rates',RD,'day.difference(last.day).inDays <= span','day.difference(last.day).inDays > span')
M('rates',RD,'if (on != same) on,','on,')
M('rates',RD,'{...?same?.worth, ...worth},','worth,')

# ---------------- captures ----------------
# What a bank's notice or mail is read as and booked as, in the captures
# module.
CN = 'modules/captures/lib/src/calc/notice.dart'
CB = 'modules/captures/lib/src/calc/bank_words.dart'
CM = 'modules/captures/lib/src/calc/mail.dart'
CR = 'modules/captures/lib/src/calc/mail_reader.dart'
CD = 'modules/captures/lib/src/calc/capture_draft.dart'
CG = 'modules/captures/lib/src/calc/capture_groups.dart'
CS = 'modules/captures/lib/src/calc/sure_drafts.dart'
CX = 'modules/captures/lib/src/calc/bill.dart'
CK = 'modules/captures/lib/src/calc/bill_check.dart'
M('captures',CN,'read != null && captureIssues(read, currency: homeCode).isEmpty','read != null')
M('captures',CN,'text: notice.text,','')
M('captures',CN,"replaceAll(',', '')","replaceAll(',', '.')")
M('captures',CN,'lastFour: _four.hasMatch(digits) ? digits : null','lastFour: digits')
M('captures',CB,'at.month == month && at.hour == hour','at.hour == hour')
M('captures',CB,'at.month == month && at.hour == hour','at.month == month')
M('captures',CD,'bool get ready => card != null && capture.text == null;','bool get ready => card != null;')
M('captures',CD,' &&\n          !_toldAlike(e, booked[e.id], capture)','')
M('captures',CD,'(heard == null ||','(heard != null &&')
M('captures',CD,'capture.sources.any((o) => o.from == s.from)','false')
M('captures',CD,'read.where((c) => c.invoice == null)','read')
M('captures',CD,'waiting.where((c) => c.text == null)','waiting')
M('captures',CD,'(take(c) || takeTold(c))','take(c)')
M('captures',CD,'(take(c) || takeTold(c))','takeTold(c)')
M('captures',CD,'c.amount == invoice.amount && ','')
M('captures',CD,' && dayOf(c.at) == dayOf(invoice.at)','')
M('captures',CD,'if (at >= 0) told.removeAt(at);','')
M('captures',CD,'payer ?? book.lastPayer','book.lastPayer')
M('captures',CD,'invoice != null\n      ? pays\n      : named','false ? pays : named')
M('captures',CD,'mark: invoice == null ? null : EntryMark.invoice,','')
M('captures',CD,"kind: capture.kind ?? invoice ?? ''","kind: capture.kind ?? ''")
M('captures',CD,'if (at >= 0) entries.removeAt(at);','')
M('captures',CD,'e.amount == capture.amount &&\n          ','')
M('captures',CD,'mayBeOn(e.account, capture, cards) &&\n          ','')
M('captures',CD,'named.length == 1\n      ? named.single\n      : null','named.firstOrNull')
M('captures',CD,'before == null || before.merchant.isEmpty','before == null')
M('captures',CD,"account: card?.id ?? '',","account: '',")
M('captures',CD,"note: capture.text ?? invoice ?? '',","note: invoice ?? '',")
M('captures',CD,"note: capture.text ?? invoice ?? '',","note: capture.text ?? '',")
M('captures',CG,'draft.capture.text != null','draft.capture.text == null')
M('captures',CG,'CaptureGroup(group, digits: digits)','CaptureGroup(group)')
M('captures',CG,'if (unread.isNotEmpty) ','')
M('captures',CG,'draft.capture.invoice != null','false')
M('captures',CG,'card: invoices.first.card, ','')
M('captures',CS,'heard.contains(draft.capture.id) &&\n        ','')
M('captures',CS,'draft.ready &&\n        ','')
M('captures',CS,'book.knows(draft.entry.merchant) &&\n        ','')
M('captures',CS,'!book.repeats(draft.entry.amount, draft.entry.account) &&\n        ','')
M('captures',CS,'!_written(book, draft.capture) &&\n        ','')
M('captures',CS,' &&\n        !_toldElsewhere(book, draft.capture)','')
M('captures',CS,'const _near = 3;','const _near = 2;')
M('captures',CS,'const _near = 3;','const _near = 4;')
M('captures',CS,'!e.id.startsWith(Capture.entryPrefix) &&\n            ','')
M('captures',CS,'e.amount == capture.amount &&\n            ','')
M('captures',CS,' &&\n            mayBeOn(e.account, capture, cards)','')
M('captures',CS,'c.amount == capture.amount &&\n        ','')
M('captures',CS,'cards.mayBeOne(c.lastFour, capture.lastFour) &&\n        ','')
M('captures',CS,'cards.mayBeOne(c.lastFour, capture.lastFour)','c.lastFour == capture.lastFour')
M('captures',CS,'draft.capture.invoice == null &&\n        ','')
M('captures',CS,' &&\n        !c.sharesReader(capture)','')
M('captures',CM,".join('\\t')\n        .trimRight()",".join('\\t')\n        .trim()")
M('captures',CM,"words.write('\\t')","words.write(' ')")
M('captures',CR,'in:anywhere -in:spam','-in:spam')
M('captures',CR,"(mail.from.endsWith('@$domain') || mail.from.endsWith('.$domain'))",'mail.from.endsWith(domain)')
M('captures',CR,'&&\n      mail.subject.contains(subject)','')
M('captures',CR,'_Purchases(mail, [_subjectOf(mail)])','_Purchases(mail, const [])')
M('captures',CR,'if (told.isEmpty) return null;','')
M('captures',CR,'if (!text.contains(MailWords.invoiceHead)) return null;','')
M('captures',CR,'InvoiceRefusal.voided || InvoiceRefusal.repeated => false','InvoiceRefusal.voided => false')
M('captures',CR,'InvoiceRefusal.voided || InvoiceRefusal.repeated => false','InvoiceRefusal.repeated => false')
M('captures',CR,'!_ofNothing.hasMatch(lines[line - 1])','true')
M('captures',CR,'!_ofNothing.hasMatch(lines[line - 1])','false')
M('captures',CR,'invoice: desk.noteOf(i.items, i.number),','')
M('captures',CR,'invoice: told.invoice,','')
M('captures',CS,'MailReader.of(draft.capture) != MailReader.cathayBill &&\n        ','')
M('captures',CX,'!day.isAfter(_sent)','true')
M('captures',CX,'day.month == month && ','')
M('captures',CX,'_paid = _lines.length;','')
M('captures',CX,'all.contains(null)','false')
M('captures',CX,'row.amount, _before]','row.amount]')
M('captures',CX,"day: part == null ? row.day : row.posted ?? row.day",'day: row.day')
M('captures',CX,"if (row.charge) shop = shop.replaceFirst(_whichFor, '').trimRight();",'')
M('captures',CX,'whole: _wholes[row.what],','')
M('captures',CX,'currency.isNotEmpty && currency != homeCode','currency != homeCode')
M('captures',CX,'_firstYear + int.parse(day[1]!)','int.parse(day[1]!)')
M('captures',CK,'when amount > 0','when amount != 0')
M('captures',CK,'if (known[i] case final heard?) purchases.add(_toldBy(one, heard));','')
M('captures',CK,'} else if (lines[i].charge) {','} else if (false) {')
M('captures',CK,'if (off != null && off != 0)','if (off != null)')
M('captures',CK,'one.at.isAfter(sum.at) ? one.at : sum.at','sum.at')
M('captures',CK,'c.text == null && c.invoice == null','c.text == null')
M('captures',CK,'c.text == null && c.invoice == null','c.invoice == null')
M('captures',CK,'if (!_booked.contains(e.id)) e','e')
M('captures',CK,'static const _near = 3;','static const _near = 2;')
M('captures',CK,'static const _near = 3;','static const _near = 4;')
M('captures',CK,'static const _rateMoved = 5;','static const _rateMoved = 6;')
M('captures',CK,'static const _rateMoved = 5;','static const _rateMoved = 4;')
M('captures',CK,'line.abroad ? amount * _rateMoved ~/ 100 : 0','0')
M('captures',CK,'line.abroad ? amount * _rateMoved ~/ 100 : 0','amount * _rateMoved ~/ 100')
M('captures',CK,'if (whole != null) (whole.day, whole.amount),','')
M('captures',CK,'_heard.removeAt(at)','_heard[at]')
M('captures',CK,'entries.removeAt(at);','')
M('captures',CK,' && mayBeOn(e.account, one, _cards)','')
M('captures',CK,'(final its?, final billed?) => _digits.one(its, billed),','(final its?, final billed?) => true,')
M('captures',CR,"words: '$seller $number'","words: number")
M('captures',CR,"=> '$mail$_place$place';",'=> mail;')
M('captures',CR,'source.from == name ? source.id.split(_place).first : null','source.id.split(_place).first')
M('captures',CR,'captureIssues(read, currency: homeCode).isEmpty ? read : null','read')
M('captures',CR,'kind: told.kind.isEmpty ? null : told.kind','kind: told.kind')
M('captures',CR,'merchant: shopName(told.shop)','merchant: told.shop')
M('captures',CR,'told.add((digits: digits, cells: {}));\n      heads = cells;','told.add((digits: null, cells: {}));\n      heads = cells;')
M('captures',CR,"      heads = null;\n",'')
# One purchase told of twice, and the last fours one card goes by.
CA = 'packages/ledger/entries/lib/model/capture.dart'
M('captures',CD,'          dayOf(o.at) == dayOf(c.at) &&\n','')
M('captures',CD,' &&\n          !o.sharesReader(c)','')
M('captures',CD,'          digits.mayBeOne(o.lastFour, c.lastFour) &&\n','')
M('captures',CD,'for (final c in [...told.where(known), ...told.where((c) => !known(c))]) {','for (final c in told) {')
M('captures',CD,'once.removeAt(at);','')
M('captures',CA,'a == b || _cards.any((c) => c.contains(a) && c.contains(b));','a == b;')
M('captures',CA,' || !_known(a) || !_known(b);',';')
# Who a mail is from: what Gmail found, not what the mail says of itself.
SN = 'modules/captures/lib/src/calc/mail_sender.dart'
M('captures',SN,'from.length == 1 &&','from.isNotEmpty &&')
M('captures',SN,"'authentication-results').firstOrNull","'authentication-results').lastOrNull")
M('captures',CS,'!draft.capture.unverified &&','')
M('captures',CR,'return _mail.verified ? all :','return true ? all :')
# The trades in shares a broker's mail tells of: what is not ticked, as the
# book has it, another mail told of it, or it may be wrong; what was not read.
TD = 'modules/captures/lib/src/calc/trade_draft.dart'
M('captures',TD,'            !capture.unverified &&\n','')
M('captures',TD,'            trade.agrees &&\n','')
M('captures',TD,'            !known.contains(capture.id) &&\n','')
M('captures',TD,' &&\n            !twice.contains(capture.id);',';')
M('captures',TD,'ready && !beyond && (','ready && (')
M('captures',TD,'if (ticked) run.add(entry);','')
M('captures',TD,'o.key != mail && o.value >= nth','o.key != mail')
M('captures',TD,'if (capture.unverified) ...?doubtful','...?doubtful')
M('captures',TD,'          !e.id.startsWith(own) &&\n','')
M('captures',TD,'if (!twice.contains(capture.id)) trades.removeAt(at);','')
M('captures',TD,'trade.sell && trade.dayTrade ? 1 : 0','0')
M('captures',CD,'if (c.trade == null) c,','c,')
M('captures',CR,'one == null ? left++ : told.add(one);','if (one != null) told.add(one);')
M('captures',CR,'unreadAs ?? mail.subject','mail.subject')
M('captures',CR,'if (trade.name.length > mostSaid) return null;','')

# ---------------- imports ----------------
# The price of a trade in the app's CSV: written where the book keeps it,
# read on a trade alone, said when it does not make the amount, and no part
# of what tells one trade from another.
IX = 'modules/import_export/lib/src/calc/'
M('imports',IX + 'import_file.dart','price.cell.write(e.price)','price.cell.write(e.shares == 0 ? null : e.sharePrice)')
M('imports',IX + 'line_entries.dart','final price = trade\n','final price = kind != LineKind.split\n')
M('imports',IX + 'line_entries.dart','      price: price,\n','')
M('imports',IX + 'line_entries.dart','if (price != 0 && ','if (')
M('imports',IX + 'line_entries.dart','scaledPrice(made.sharePrice) != scaledPrice(price)','made.price != price')
M('imports',IX + 'line_entries.dart','      unpriced.add(_id);\n','')
M('imports',IX + 'import_reader.dart','          if (_entries.unpriced.contains(e.id)) e.id,','          e.id,')
M('imports',IX + 'import.dart','          if (unpriced.contains(e.id)) e.id,','          e.id,')
M('imports',IX + 'import.dart','      unpriced: unpriced,\n','')
M('imports',IX + 'import_lines.dart','    e.holding,\n    e.shares,\n','    e.holding,\n    e.shares,\n    e.price,\n')

# ---------------- mail ----------------
# What the app keeps of each kind of mail, and which it reads: a password
# that opened nothing is let go of alone, and a broker's statements are read
# only once turned on, and not before then.
MF = APP + 'lib/src/features/captures/model/mail_feed.dart'
ME = APP + 'lib/src/features/captures/model/mail_settings.dart'
M('mail',ME,'          _keyOf(reader)?.turn(null);','          _bills.turn(null);\n          _trades.turn(null);')
M('mail',ME,'reader == MailReader.cathayTrades && _tradesSince == null','false')
M('mail',ME,'_tradesSince ??= since;','_tradesSince = since;')
M('mail',ME,'    _stopTrades();\n','')
M('mail',MF,'_settings.letGoOf(reader);','_settings.letGoOf(MailReader.cathayBill);')
M('mail',MF,'if (reader.locked && _settings.passwordOf(reader) == null) continue;','')
M('mail',MF,'if (_settings.hasOpened(reader)) {','if (_settings.hasOpened(MailReader.cathayBill)) {')
M('mail',MF,'today!.subtract(lookBack)','today!.subtract(lookBack * 2)')
M('mail',MF,'reader == MailReader.cathayTrades && own.isAfter(on)','reader == MailReader.cathayTrades')
M('mail',MF,'if (bills) _settings.readBill(id);','_settings.readBill(id);')
M('mail',APP + 'lib/src/features/captures/model/statement_trades.dart','if (!trade.credit) trade,','trade,')

# ---------------- statement ----------------
SS = SVC + 'statement_service.dart'
M('statement',SS,'_today().subtract(const Duration(days: 1))','_today().subtract(const Duration(days: 0))')
M('statement',SS,'e.to == card.id &&\n          e.date.isAfter(end)','e.to == card.id &&\n          !e.date.isBefore(end)')
M('statement',SS,'e.to == card.id &&\n          e.date.isAfter(end)','e.to == card.id &&\n          e.date.isAfter(end.add(const Duration(days: 1)))')
M('statement',SS,'return -_balances.balance(card.id, until: end) - paid;','return -_balances.balance(card.id, until: end) + paid;')
M('statement',SS,'max(0, owedFromClose(card) - openedSince(card))','min(0, owedFromClose(card) - openedSince(card))')
M('statement',SS,'return -_balances.balance(card.id, until: end) - paid;','return -_balances.balance(card.id) - paid;')
M('statement',SS,'paid += e.arrived;','paid += e.amount;')
M('statement',SS,'for (final e in countedOn(_after(card, end), _today())) {','for (final e in _after(card, end)) {')  # 08 paid as of today
M('statement',SS,'EntryType.income || EntryType.transfer => true,','EntryType.income => true,')
M('statement',SS,'EntryType.expense => e.installments < 2,','EntryType.expense => e.installments < 3,')
M('statement',SS,'EntryType.expense => e.installments < 2,','EntryType.expense => e.installments < 1,')
M('statement',SS,'for (final e in countedOn(_after(card, end), _today()))\n        if','for (final e in _after(card, end))\n        if')  # 12 unbilled as of today
M('statement',SS,'if (e.account == card.id && posted(e)) e,','if (posted(e)) e,')  # 13
M('statement',SS,'_balances.stillToBill(e) > 0)','_balances.stillToBill(e) >= 0)')  # 14
M('statement',SS,'e.installments > 1 &&\n            monthStart(','e.installments >= 1 &&\n            monthStart(')  # 15
M('statement',SS,'payBy: payByOf(due).value,','payBy: null,')
M('statement',SS,'today: BusinessDate.of(today),','today: BusinessDate.of(today.add(const Duration(days: 1))),')
M('statement',SS,'() => billing.closedBy(card, closedBy),','() => billing.closedBy(card, _today()),')
M('statement',SS,'if (byDate[middle].date.isAfter(end)) {','if (!byDate[middle].date.isBefore(end)) {')
M('statement',SS,']..sort(newestFirst(_entries));',']..sort((a, b) => newestFirst(_entries)(b, a));')
M('statement',SS,"('due', card.id, closedBy, _today()),","('due', card.id, closedBy),")
M('statement',SS,'      for (final e in countedOn(\n        _after(card, monthStart(closedBy, -maxInstallments - _billedWithin)),\n        _today(),\n      ))','      for (final e in _after(card, monthStart(closedBy, -maxInstallments - _billedWithin)))')
M('statement',SS,'max(0, owedFromClose(card) - openedSince(card))','max(0, owedFromClose(card) + openedSince(card))')  # the opening not billed
M('statement','packages/ledger/accounts/lib/model/account.dart','when on.isAfter(close) && opening < 0','when !on.isBefore(close) && opening < 0')
# What the next statement asks.
M('statement',SS,'(sum, e) => sum - _balances.effect(e, card.id, at: e.date),','(sum, e) => sum + _balances.effect(e, card.id, at: e.date),')
M('statement',SS,'-_balances.balance(card.id) - statementDue(card),','-_balances.balance(card.id) + statementDue(card),')
M('statement',SS,'nextClose(card) == _today()\n','nextClose(card) == statement(card).$2\n')
M('statement',SS,'(sum, e) => sum + _balances.nextBilled(e),','(sum, e) => sum - _balances.nextBilled(e),')
M('statement',SS,'max(0, openedSince(card) - owedFromClose(card))','max(0, openedSince(card) + owedFromClose(card))')
M('statement',SS,'statement(card).$2.add(const Duration(days: 1)))','statement(card).$2.add(const Duration(days: 0)))')
M('statement',SS,']..sort(newestFirst(_entries));',']..sort((a, b) => b.date.compareTo(a.date));')  # of one day, the last written first

# ---------------- reminders ----------------
# What falls due shared per change and day.
RM = APP + 'lib/src/features/reminders/model/reminders.dart'
M('reminders',RM,'final now = (_revision(), today);','final now = (0, today);')
M('reminders',RM,'final now = (_revision(), today);','final now = (_revision(), windowStart.subtract(windowStart.difference(DateTime.utc(2000))));')
M('reminders',RM,'      _kept.clear();\n','')

# ---------------- recurring ----------------
# Rewritten (settled days, nearest day): a fresh set.
RE = SVC + 'recurring_service.dart'
M('recurring',RE,'item.firstMonth ?? (booked.isEmpty ? _today() : booked.first.date);','item.firstMonth ?? (booked.isEmpty ? _today() : booked.last.date);')
M('recurring',RE,'if (back != null && back.isBefore(from)) from = back;','if (back != null && back.isAfter(from)) from = back;')
M('recurring',RE,'final latest = booked.last.date.isAfter(_today())\n        ? booked.last.date\n        : _today();','final latest = _today();')
M('recurring',RE,'for (final m in monthStarts(first, monthStart(latest, 1)))','for (final m in monthStarts(first, latest))')
M('recurring',RE,'!day.isAfter(_today()),','true,')
M('recurring',RE,'date.difference(day).inDays <= slipDays),\n    );','date.difference(day).inDays < slipDays),\n    );')
M('recurring',RE,'a.year == b.year && a.month == b.month;','a.year == b.year;')
M('recurring',RE,'return d.year == date.year && d.month == date.month ? 2 : 3;','return d.year == date.year && d.month == date.month ? 3 : 2;')
M('recurring',RE,'if (rd < rb) best = d;','if (rd > rb) best = d;')
M('recurring',RE,'if (gap < 0 || (gap == 0 && d.isBefore(b))) best = d;','if (gap < 0 || (gap == 0 && d.isAfter(b))) best = d;')
M('recurring',RE,'? d.compareTo(b)','? b.compareTo(d)')
M('recurring',RE,'if (!item.active) return null;\n      final end','final end')
M('recurring',RE,'final end = monthEnd(_today().year, _today().month);','final end = _today();')
M('recurring',RE,'return days.isEmpty ? null : days.first;','return days.isEmpty ? null : days.last;')
M('recurring',RE,'if (!item.active) return const [];','')
M('recurring',RE,'monthStarts(from.isBefore(open) ? open : from, to)','monthStarts(from, to)')
M('recurring',RE,'if (!d.isBefore(from) &&\n            !d.isAfter(to) &&','if (d.isAfter(from) &&\n            !d.isAfter(to) &&')
M('recurring',RE,'            !d.isAfter(to) &&\n            !booked.contains(d) &&','            d.isBefore(to) &&\n            !booked.contains(d) &&')
M('recurring',RE,'            !booked.contains(d) &&\n            enteredByHand(item, d) == null) {','            enteredByHand(item, d) == null) {')
M('recurring',RE,'final next = monthStart(_today(), 1);','final next = monthStart(_today(), 2);')
M('recurring',RE,'if (!item.skipped.contains(d)) return d;','return d;')
M('recurring',RE,'if (!item.active) return null;\n    final next','final next')
M('recurring',RE,'when !d.isAfter(_today())) r,','when d.isBefore(_today())) r,')
M('recurring',RE,'when d.isAfter(_today())) (r, d),','when !d.isBefore(_today())) (r, d),')
M('recurring',RE,']..sort((a, b) => a.$2.compareTo(b.$2));',']..sort((a, b) => b.$2.compareTo(a.$2));')
M('recurring',RE,'return pending.isAfter(_today()) ? _today() : pending;','return pending;')
M('recurring',RE,'type: item.income ? EntryType.income : EntryType.expense,','type: item.income ? EntryType.expense : EntryType.income,')
M('recurring',RE,'final found when found.isTodays && date != _today() => null,','final found when false => null,')
M('recurring',RE,'final pending = day ?? pendingDate(item) ?? _today();','final pending = pendingDate(item) ?? _today();')
M('recurring',RE,"('settled', item, _today()),","('settled', item),")
# An item's worth is at today's rate as net worth finds it.
M('recurring',RE,'bool rated(Recurring item) => _atHomeToday(item) != null;','bool rated(Recurring item) => _market.rates.containsKey(_accounts.resolve(item.account).currency);')
M('recurring',RE,'    _accounts.resolve(item.account).currency,\n    _today(),\n  );','    _accounts.resolve(item.account).currency,\n    _today().subtract(const Duration(days: 30)),\n  );')
# Paid ahead is less than a month ahead, and only when all then find a day.
M('recurring',RE,'day.difference(date).inDays < 28 &&','')
M('recurring',RE,'return late.length == rest.length','return true')

# ---------------- card cycle ----------------
CY = 'packages/ledger/accounts/lib/model/card_cycle.dart'
M('cardcycle',CY,'count < 2 ? [total] : installmentShares(total, count);','count < 1 ? [total] : installmentShares(total, count);')
M('cardcycle',CY,'if (count < 2) return e.amount;','if (count < 1) return e.amount;')
M('cardcycle',CY,'.take(periods)','.take(periods + 1)')
M('cardcycle',CY,'_utc(cycle.startsAfter).add(const Duration(days: 1))','_utc(cycle.startsAfter)')
M('cardcycle',CY,'if (day.isAfter(until)) break;','if (!day.isBefore(until)) break;')  # 05
M('cardcycle',CY,'if (e.installments < 1) return 0;','if (e.installments < 2) return 0;')
M('cardcycle',CY,'for (var keep = a.history.length; keep >= 0; keep--) {','for (var keep = a.history.length; keep > 0; keep--) {')
M('cardcycle',CY,'closingDay: a.closingDay ?? CardSchedule.defaultClosingDay,','closingDay: a.closingDay ?? CardSchedule.defaultClosingDay + 1,')
M('cardcycle',CY,'dueDay: a.dueDay ?? CardSchedule.defaultDueDay,','dueDay: a.dueDay ?? CardSchedule.defaultDueDay + 1,')
M('cardcycle',CY,'if (count < 2) return [(e.date, e.amount)];','if (count < 1) return [(e.date, e.amount)];')
M('cardcycle',CY,'(_utc(day), shares[k]),','(_utc(day), shares[0]),')  # 11
M('cardcycle',CY,'_day(e.date),\n        count,\n      ).indexed)','_day(e.date.add(const Duration(days: 1))),\n        count,\n      ).indexed)')  # 12
M('cardcycle',CY,'_utc(cycle.dueOn),','_utc(cycle.closesOn),')
M('cardcycle',CY,'final until = _utc(_day(at));','final until = _utc(_day(at.add(const Duration(days: 1))));')
M('cardcycle',CY,'if (kept != null && identical(kept.$1, this)) return kept.$2;','if (kept != null) return kept.$2;')
M('cardcycle',CY,'if (day.isAfter(at)) left += share;','if (!day.isBefore(at)) left += share;')
M('cardcycle',CY,'left += share;\n    }\n    for (final r in refunds) {\n      if (r.date.isAfter(at)) continue;','left += share;\n    }\n    for (final r in refunds) {')
M('cardcycle',CY,'if (!day.isAfter(at)) continue;','if (day.isBefore(at)) continue;')  # 18

# ---------------- card summary ----------------
# The card's sums are the cards module's (modules/cards/lib/src/calc), read
# over the app's ledger by the app's card tests.
CSM = 'modules/cards/lib/src/calc/card_summary.dart'
M('cardsummary',CSM,'notBilled - spentSince + overpaid;','notBilled - spentSince - overpaid;')
M('cardsummary',CSM,'_book.billedPeriods(e, today);','_book.billedPeriods(e, today.subtract(const Duration(days: 1)));')
M('cardsummary',CSM,'int unbilledOf(Entry e) => _book.stillToBill(e);','int unbilledOf(Entry e) => e.amount;')  # 03
M('cardsummary',CSM,'return l == null ? null : l - debt - pending;','return l == null ? null : l - debt + pending;')
M('cardsummary',CSM,'return l == null ? null : l - debt - pending;','return l == null ? null : l - debt;')
M('cardsummary',CSM,'((debt + pending) / l).clamp(0, 1)','((debt + pending) / l).clamp(0, 2)')
M('cardsummary',CSM,'((debt + pending) / l).clamp(0, 1)','((debt) / l).clamp(0, 1)')
M('cardsummary',CSM,'final taken = debt + pending;','final taken = debt;')
M('cardsummary',CSM,'(debt + pending) * 100 >= l * nearLimitPercent','(debt + pending) * 100 > l * nearLimitPercent')
M('cardsummary',CSM,'static const nearLimitPercent = 80;','static const nearLimitPercent = 90;')
M('cardsummary',CSM,'l != null && l > 0 && (debt','l != null && (debt')
M('cardsummary',CSM,'DateTime get nextStart => end.add(const Duration(days: 1));','DateTime get nextStart => end;')  # 12
M('cardsummary',CSM,'int get cycleDays => nextClose.difference(end).inDays;','int get cycleDays => end.difference(nextClose).inDays;')  # 13
M('cardsummary',CSM,'int get daysGone => today.difference(end).inDays;','int get daysGone => end.difference(today).inDays;')
M('cardsummary',CSM,'    }\n    return nextClose;\n  }','    }\n    return end;\n  }')  # 15
M('cardsummary',CSM,'if (value == nextClose) return key;','if (value != nextClose) return key;')
M('cardsummary',CSM,'Entry? get payment => owed == 0\n      ? null','Entry? get payment => owed < 0\n      ? null')
M('cardsummary',CSM,'if (!e.date.isBefore(year)) thisYear += part;','if (e.date.isAfter(year)) thisYear += part;')
M('cardsummary',CSM,'if (e.mark == mark) return e.amount;','if (e.mark == mark) return -e.amount;')  # 19
M('cardsummary',CSM,'if (e.date.isAfter(end)) sinceClose += part;','if (!e.date.isBefore(end)) sinceClose += part;')  # 20
M('cardsummary',CSM,'late final int debt = -_book.balance(card.id);','late final int debt = _book.balance(card.id);')
M('cardsummary',CSM,'int get closingDay => _days.closing;','int get closingDay => card.closingDay ?? 1;')
M('cardsummary',CSM,'late final BillingDays _days = _billing.billingDays(card);','late final BillingDays _days = _billing.billingDays(card, close: today);')
M('cardsummary',CSM,'reward ? otherIncomeCategory : feeCategory','reward ? feeCategory : otherIncomeCategory')
M('cardsummary',CSM,'late final int pending = plans.fold(0, (sum, e) => sum + unbilledOf(e));','late final int pending = plans.fold(0, (sum, e) => sum - unbilledOf(e));')
M('cardsummary',CSM,'if (e.account != card.id) return 0;','')
M('cardsummary',CSM,'_book.byId(of)?.mark == mark) return -e.amount;','_book.byId(of)?.mark == mark) return e.amount;')
M('cardsummary',CSM,'for (final e in countedOn(after, today)) {','for (final e in after) {')
M('cardsummary',CSM,'if (e.date.isBefore(year) && !e.date.isAfter(end)) continue;','if (e.date.isBefore(year) && e.date.isAfter(end)) continue;')

# ---------------- amount.dart ----------------
AM = 'packages/design/lib/display/amount.dart'
M('amount',AM,'String signed(int value) => value > 0','String signed(int value) => value >= 0')
M('amount',AM,"'$minusSign${groupDigits(-value)}'","'$minusSign${groupDigits(value)}'")
M('amount',AM,"? '+${groupDigits(value)}'","? '${groupDigits(value)}'")
M('amount',AM,"String spent(int value) => '$minusSign${groupDigits(value)}';","String spent(int value) => '${groupDigits(value)}';")
M('amount',AM,'divideRounded(value, 1000)','value ~/ 1000')
M('amount',AM,'divideRounded(value, 1000)','divideRounded(value, 100)')
M('amount',AM,'if (value.abs() < 100000) return groupDigits(value);','if (value.abs() <= 100000) return groupDigits(value);')
M('amount',AM,'if (value.abs() < 100000) return','if (value < 100000) return')
M('amount',AM,"text.endsWith('.0') ? text.substring(0, text.length - 2) : text","text.endsWith('.0') ? text.substring(0, text.length - 1) : text")
M('amount',AM,'String amountIn(int minor, String currency) => currency == _home','String amountIn(int minor, String currency) => currency != _home')
M('amount',AM,"final zeros = '.${'0' * scale}';","final zeros = '.${'0' * (scale + 1)}';")
M('amount',AM,'return scale > 0 && text.endsWith(zeros)','return scale >= 0 && text.endsWith(zeros)')
M('amount',AM,'scale == 0 ? groupDigits(minor) : _shown(keyedAmount(minor, scale));','scale == 1 ? groupDigits(minor) : _shown(keyedAmount(minor, scale));')
M('amount',AM,'figures(minor, Currency.scaleOf(currency), grouped: false);','figures(minor, Currency.scaleOf(currency), grouped: true);')
M('amount',AM,'_shown(figures(minor, Currency.scaleOf(currency)));','_shown(figures(minor, Currency.scaleOf(currency), grouped: false));')
M('amount',AM,"currency == _home ? r'NT$' : currency;","currency == _home ? currency : r'NT$';")
M('amount',AM,"'$currency ${figuresIn(minor, currency)}';","'${figuresIn(minor, currency)}';")
M('amount',AM,'_names[currency] ?? currency','_names[currency] ?? _home')
M('amount',AM,"final text = figures(minor, scale, grouped: false);\n  final zeros","final text = figures(minor, scale, grouped: true);\n  final zeros")
# ---------------- infrastructure/vault: keyring and backups ----------------
LB = 'infrastructure/vault/lib/src/ledger_backup/ledger_backup.dart'
M('vault',LB,'(chunk.length >= sizes.count || text + size > sizes.text)','(chunk.length >= sizes.count && text + size > sizes.text)')
KR = 'infrastructure/vault/lib/src/backup_security/keyring.dart'
M('vault',KR,'final slot = keyring._devices.where((slot) => slot.id == deviceId)','final slot = keyring._devices.where((slot) => slot.id != deviceId)')
M('vault',LB,'if (leading.length < end) {','if (leading.length <= end) {')
LV = 'infrastructure/vault/lib/src/ledger_vault/ledger_vault.dart'
M('vault',LV,'if (await keyringFile.exists() && await _pending.exists()) {','if (await keyringFile.exists() || await _pending.exists()) {')
M('vault',KR,'if (second && password != null && passphrase == null) {','if (second && password == null && passphrase == null) {')
M('vault',LB,'if (!salvage && !apart) rethrow;','if (!salvage || !apart) rethrow;')
M('vault',KR,'_readEpoch(epochs[i], i + 1)','_readEpoch(epochs[i], i + 2)')
M('vault',LB,'if (_after == 0 || end?.files != files) {','if (_after == 0 && end?.files != files) {')
FB = 'infrastructure/vault/lib/src/backup_security/file_box.dart'
M('vault',FB,'      } on FormatException {\n        return false;','      } on FormatException {\n        return true;')
M('vault',KR,'epochs.isEmpty || epochs.length > _maxBackupEpochs','epochs.isEmpty && epochs.length > _maxBackupEpochs')
M('vault',LV,'if (!await databaseFile.exists() && _completePending()) {','if (_completePending()) {')
M('vault',LV,'if (damagedCopies().isNotEmpty) {','if (damagedCopies().isEmpty) {')
M('vault',LV,'if (_asideSinceOpen.contains(copy.path)) continue;','')
M('vault',LV,'copies.take(copies.length - keptDamagedCopies)','copies.take(copies.length - keptDamagedCopies + 1)')
M('vault',LV,'if (!committed) {','if (committed) {')
M('vault',LB,'if (version >= 4 && header.keyring.hasPassword) {','if (version > 4 && header.keyring.hasPassword) {')
M('vault',LB,'if ((header.layout ?? 0) > EncryptedDatabase.schema) {','if ((header.layout ?? 0) >= EncryptedDatabase.schema) {')
M('vault',LB,'if (end.chunks != chunks - 1 || end.rows != rows) {','if (end.chunks != chunks - 1 && end.rows != rows) {')
M('vault',LB,'if (frame.isNotEmpty && frame.length != file.length) return null;','')
M('vault',LB,'if (!salvage || await _anyOpens(reader, read, keys)) return read;','if (await _anyOpens(reader, read, keys)) return read;')
M('vault',KR,'if (_backupKeys.length >= _maxBackupEpochs) {','if (_backupKeys.length > _maxBackupEpochs) {')
AP = 'infrastructure/vault/lib/src/backup_security/attempt_policy.dart'
M('vault',AP,'if (step.failures > failures) break;','if (step.failures >= failures) break;')
PWP = 'infrastructure/vault/lib/src/backup_security/password_policy.dart'
M('vault',PWP,'if (normalized.runes.length < minimumLength) {','if (normalized.runes.length <= minimumLength) {')
M('vault',PWP,'if (normalized.runes.length < minimumLength) {','if (normalized.length < minimumLength) {')
IBX = 'infrastructure/vault/lib/src/backup_security/inbox.dart'
M('vault',IBX,'..sort((a, b) => a.path.compareTo(b.path))','..sort((a, b) => b.path.compareTo(a.path))')

# ---------------- infrastructure/storage: the encrypted store ----------------
ED = 'infrastructure/storage/lib/src/encrypted_database.dart'
M('storage',ED,'if (_closeAfter && _apart == null) close();','if (_closeAfter && _apart != null) close();')
M('storage',ED,'if (_apart != null || _paging > 0) {','if (_apart != null && _paging > 0) {')
PR = 'infrastructure/storage/lib/src/paged_read.dart'
M('storage',PR,'WHERE p.most IS NOT NULL AND p.kept >= p.most','WHERE p.most IS NOT NULL AND p.kept > p.most')
M('storage',ED,'if (key == EncryptedDatabase._revision) {','if (key != EncryptedDatabase._revision) {')
M('storage',ED,'if (revision < 0) {','if (revision <= 0) {')
M('storage',ED,'if (length == 0) {','if (length != 0) {')
M('storage',ED,'if (_closed || _apart != null || !_db.autocommit) return;','if (_closed || _apart != null && !_db.autocommit) return;')
M('storage',PR,'final last = there.length < page;','final last = there.length <= page;')
M('storage',ED,'if (_readingApart && !_closed) return;','if (_readingApart || !_closed) return;')
M('storage',ED,"db.execute('PRAGMA locking_mode = EXCLUSIVE');",'')
M('storage',ED,"db.execute('COMMIT');\n    } on SqliteException catch (error) {\n      if (error.resultCode == _busy) {","db.execute('COMMIT');\n    } on SqliteException catch (error) {\n      if (error.resultCode != _busy) {")
RPF = 'infrastructure/storage/lib/src/replace_file.dart'
M('storage',RPF,'if (!_replaced(name).any(kept)) continue;','')
M('storage',RPF,'at.difference((await entry.stat()).modified) <= olderThan','at.difference((await entry.stat()).modified) > olderThan')
M('storage',RPF,'if (await next.exists()) await next.delete();','')
LYT = 'infrastructure/storage/lib/src/layout.dart'
M('storage',LYT,'for (final step in steps.skip(version)) {','for (final step in steps) {')
M('storage',LYT,"if (!db.autocommit) db.execute('ROLLBACK');",'')
M('storage',ED,'return !log.existsSync() || log.lengthSync() == 0;','return !log.existsSync();')
M('storage',ED,'return length % pageSize != 0;','return false;')
M('storage',PR,"if (!aside.containsKey(r['seq']) && !since.contains(r['seq']))","if (!aside.containsKey(r['seq']))")
M('storage',PR,'if (aside.isNotEmpty) rows.sort((a, b) => a.seq.compareTo(b.seq));','')
M('storage',ED,"db.execute('PRAGMA synchronous = FULL');","db.execute('PRAGMA synchronous = NORMAL');")

# ---------------- infrastructure/market: reading prices and rates ----------------
MKD = 'infrastructure/market/lib/src/market_data/market_data.dart'
M('market',MKD,'if (tables is List && tables.isEmpty && fields == null) return const [];','if (tables is List && tables.isEmpty || fields == null) return const [];')
M('market',MKD,"if (row is! List || row.length != fields.length) {\n      throw const FormatException('Invalid report row');\n    }\n    final month","if (row is! List) {\n      throw const FormatException('Invalid report row');\n    }\n    final month")
M('market',MKD,'last = MarketResult(fetched.state, reason: fetched.reason);\n        continue;','last = MarketResult(fetched.state, reason: fetched.reason);\n        break;')
M('market',MKD,'for (var back = 0; back < 2; back++) {','for (var back = 0; back < 1; back++) {')
M('market',MKD,'final unreached = fetched.state != MarketState.available;','final unreached = fetched.state == MarketState.failed;')
RDY = 'infrastructure/market/lib/src/market_data/rate_days.dart'
M('market',RDY,'if (day.isAfter(today)) continue;','if (day.isAfter(today)) break;')
M('market',RDY,'if (day.isAfter(today)) continue;','')
M('market',RDY,'when rate.isFinite && rate > 0) {','when rate.isFinite && rate >= 0) {')
M('market',MKD,'return age < 0 || age > maximumObservationAge.inDays;','return age < 0 || age >= maximumObservationAge.inDays;')
DR = 'infrastructure/market/lib/src/market_data/day_rates.dart'
M('market',DR,'if (rate is! num || !rate.isFinite || rate <= 0) continue;','if (rate is! num || !rate.isFinite || rate < 0) continue;')
M('market',MKD,'now.isBefore(marketCloseOn(asOf))','now.isAfter(marketCloseOn(asOf))')
M('market',MKD,'(kept == null || other.asOf.compareTo(kept.asOf) > 0)','(kept == null || other.asOf.compareTo(kept.asOf) >= 0)')
M('market',MKD,'!now.isBefore(cached.fetchedAt.value) &&\n','')
M('market',MKD,'now.difference(failed) < retryAfter','now.difference(failed) > retryAfter')
M('market',MKD,'if (inFlight != null) return inFlight;','')
M('market',MKD,'if (identical(_cache[uri], snapshot)) _cache.remove(uri);','')
M('market',DR,"day.compareTo(last['Date']! as String) > 0","day.compareTo(last['Date']! as String) < 0")
M('market',DR,'return said.compareTo(today) > 0 ? today : said;','return said;')
RNW = 'infrastructure/market/lib/src/market_data/rates_now.dart'
M('market',RNW,'age > maximumAge || age < const Duration(minutes: -10)','age > maximumAge')
M('market',RNW,'at.value.isBefore(dollar.at.value) ? at : dollar.at','at.value.isAfter(dollar.at.value) ? at : dollar.at')

# ---------------- modules/import_export: matching a file to the book ----------------
XA = 'modules/import_export/lib/src/calc/import_accounts.dart'
M('import',XA,'answer == addAccountAnswer ||','answer != addAccountAnswer ||')
XI = 'modules/import_export/lib/src/calc/import.dart'
M('import',XI,'if (gained == 0 && spent == 0) continue;','if (gained == 0 || spent == 0) continue;')
M('import',XA,'if (booked.length != 1 || _taken.contains(booked.single)) continue;','continue;')
XF = 'modules/import_export/lib/src/calc/import_file.dart'
M('import',XF,'if (!counted) continue;','if (!counted) break;')
XR = 'modules/import_export/lib/src/calc/import_reader.dart'
M('import',XR,'signed: signs == SpendingSigns.signed && !blank,','signed: signs == SpendingSigns.signed || !blank,')
M('import',XA,'if (first == null || first.name == name && first.currency == code) {','if (first == null || first.name == name || first.currency == code) {')
M('import',XA,'if (among.length == 1 && ids.length == 1 && !among.single.archived) {\n        _byFileAccount','if (among.length == 1 && ids.length == 1) {\n        _byFileAccount')
M('import',XA,'free.where((k) => _noted[k]!.name == now)','free.where((k) => _noted[k]!.name != now)')
M('import',XA,'if (_byFileAccount.containsKey(key) || asking.containsKey(key)) continue;\n      (groups','if (_byFileAccount.containsKey(key) && asking.containsKey(key)) continue;\n      (groups')
M('import',XR,'final original = made.refundOf == null','final original = made.refundOf != null')
XFR = 'modules/import_export/lib/src/calc/file_refunds.dart'
M('import',XFR,'if (!_matches.readAsSpending(e) && left(e) >= amount) return e;','if (!_matches.readAsSpending(e) && left(e) > amount) return e;')
M('import',XFR,'if (!_matches.readAsSpending(e) && left(e) >= amount) return e;','if (left(e) >= amount) return e;')
M('import',XFR,'return inBook - (_refunded[spending.id] ?? 0);','return inBook;')
M('import',XFR,'_book.refundsOf(e.id).isEmpty &&\n','')
XBM = 'modules/import_export/lib/src/calc/book_matches.dart'
M('import',XBM,'? held(marked: true) ?? held(marked: false)','? held(marked: true)')
M('import',XBM,'if (ShopMatch.written.same(shop, e.merchant)) return e;\n        found ??= e;','found ??= e;')
M('import',XBM,'!taken.contains(e.id) &&\n','')
XQR = 'modules/import_export/lib/src/calc/invoice_qr.dart'
M('import',XQR,'if (date.month != month) return null;','')
M('import',XQR,'if (total == null || total <= 0) return null;','if (total == null || total < 0) return null;')
M('import',XQR,'itemCount: itemCount < items.length ? items.length : itemCount,','itemCount: itemCount,')
XIL = 'modules/import_export/lib/src/calc/import_lines.dart'
M('import',XIL,'negative * 2 > count','negative * 2 >= count')
M('import',XIL,'negative >= signedSpendingAtLeast','negative > signedSpendingAtLeast')
XIV = 'modules/import_export/lib/src/calc/invoices.dart'
M('import',XIV,'invoiceNumberIn(e.note) == null &&\n','')

# ---------------- modules/investments: returns, dividends, statements ----------------
IS = 'modules/investments/lib/src/calc/statement.dart'
M('investments',IS,'paid == (sell ? amount - fee - tax : amount + fee)','paid == (sell ? amount - fee + tax : amount + fee)')
IR = 'modules/investments/lib/src/calc/returns.dart'
M('investments',IR,'if (best == null || off < bestOff) (best, bestOff)','if (best == null || off > bestOff) (best, bestOff)')
IP = 'modules/investments/lib/src/calc/past_splits.dart'
M('investments',IP,'if (joins ? missing >= 0 : missing <= 0) continue;','if (joins ? missing >= 0 : missing < 0) continue;')
M('investments',IR,'h.shares <= 0 ? const []','h.shares < 0 ? const []')
M('investments',IR,'if (!_isCash(e) || !e.date.isAfter(since)) continue;','if (!_isCash(e)) continue;')
M('investments',IR,'final trades = countedOn(book.tradesOf(h.code), today).toList();','final trades = book.tradesOf(h.code).toList();')
M('investments',IR,'amount: divideRounded(e.dividendNet * h.shares, then),','amount: divideRounded(e.dividendNet * then, h.shares),')
M('investments',IS,'return date.month == month && date.day == day ? date : null;','return date;')
IO = 'modules/investments/lib/src/calc/dividend_outlook.dart'
M('investments',IO,'late final int total = sums.fold(0, (a, b) => a + b);','late final int total = sums.fold(0, (a, b) => a - b);')
ID = 'modules/investments/lib/src/calc/past_drafts.dart'
M('investments',ID,'bool get ready => !known && code != null && trade.agrees;','bool get ready => !known && code != null;')
M('investments',IP,'math.min(held, trades.fold(0, (sum, e) => sum + _moved(e)))','math.min(held, trades.fold(0, (sum, e) => sum - _moved(e)))')
M('investments',IP,'(e) => e.isPast && !isKeptSplit(e) && e.date.isBefore(split.day),','(e) => e.isPast && !isKeptSplit(e),')
M('investments',IP,'return last.isAfter(today) ? today : last;','return last;')
M('investments',IP,'if (!e.isUndated) e.date,','e.date,')

# ---------------- modules/recurring: where a period stands, a month's plan ----------------
PS = 'modules/recurring/lib/src/calc/period_status.dart'
M('recurringplan',PS,'return on.isAfter(now)','return !on.isBefore(now)')
M('recurringplan',PS,'if (!active) return RecurringPeriodStatus.paused;','')
M('recurringplan',PS,'if (skipped) return RecurringPeriodStatus.skipped;','')
RS = 'modules/recurring/lib/src/calc/recurring_schedule.dart'
M('recurringplan',RS,'bool get settled => booked != null || skipped;','bool get settled => booked != null;')
M('recurringplan',RS,'bool get open => asked && !settled;','bool get open => !settled;')
M('recurringplan',RS,'asked && statusOn(today) == RecurringPeriodStatus.due;','statusOn(today) == RecurringPeriodStatus.due;')
M('recurringplan',RS,'if (!item.active) continue;','if (!item.active) break;')
M('recurringplan',RS,'asked: !day.isBefore(open),','asked: day.isAfter(open),')
M('recurringplan',RS,'list.sort((a, b) => book.worth(b.item).compareTo(book.worth(a.item)));','list.sort((a, b) => book.worth(a.item).compareTo(book.worth(b.item)));')
M('recurringplan',RS,'if (!x.asked && !x.settled) x,','if (!x.asked) x,')
MUTANTS = [x for x in MUTANTS if x is not None]

# Mutants that cannot change what the code does, with why: left out of the
# score. Each was checked by hand; a code change can make one live again.
EQUIVALENT = {
    # budget-07 (the limit-of-0 return) is live:
    # allowanceAsSet takes a limit other than the budget's own, and the
    # month before's leftover is held to that month's limit, not this one.
    # core-45/46 were core-42/43 until three mutants were put before them;
    # the reasons stayed on the old ids, and the rounding mutants now there
    # went unrun. test_mutate.py now checks each reason names the
    # code its mutant changes.
    'core-45': "trimmedDecimals: figures() writes '-' only for a minor "
               "below 0, whose digits keep one that is not 0 (|minor| >= 1), "
               "and trimming takes only zeros after the point and the point "
               "itself; roundHalfAwayFromZero gives the int 0, never -0, for "
               "what rounds to nothing. So text is never '-0'",
    'core-46': "fixedDecimals: figures() writes '-' only for a minor below "
               "0, whose digits keep one that is not 0, so its text never "
               "matches ^-[0.,]+$; a value that rounds to nothing is the "
               "int 0 and written without a sign",
    'core-57': 'Fraction: the gcd of a non-zero denominator is at least 1, '
               'so dividing by a gcd of 1 changes nothing',
    'trade-45': 'readBrokerDiscount: three whole digits (100 and up) are '
                'past the range anyway and read DiscountOutOfRange; the '
                'guard only keeps int.parse off huge numbers',
    'loans-21': '_levelPayment: no rate below nothing reaches it, since '
                 'loanSchedule gives none for one (tested), so '
                 '<= 0 and == 0 choose alike',
    # domain-28's reason was installmentCloses', gone since, and
    # domain-49's was domain-50's: both are run again, and killed.
    'domain-50': 'CardSchedule._closesAround: every month has a scheduled '
                 'close (a day past the month end clamps to it, and each '
                 'change of days starts on a close of its own), and a close '
                 'moves 14 days at most, so the close of the month two after '
                 "a date's is always after the date and cycleFor stops there; "
                 'the third month after is never chosen. The windows differ '
                 'only at the end of the calendar (a date of September or '
                 'October 9999, whose window holds a close due in 10000), '
                 'which no entry reaches: an entry is dated a year after '
                 'today at most (latestEntryDay)',
    'balance-06': 'flowOf: a change of 0 adds 0 to the inflow or the '
                  'outflow alike',
    'balance-09': '_buildRunning: a change and an instalment step on the '
                  'same day are merged in either order; balances count a '
                  'whole day, and flows sum each side apart',
    'budget-03': 'forecast: on the last day (passed == days) the pace path '
                 'gives own * days ~/ days = own with nothing left to round, '
                 'so max(0, own + standing) = max(0, spent), what the guard '
                 'returns; passed is never above days',
    'budget-04': 'forecast: no day of a month leaves 0 days gone (daysGone '
                 'is at least 1), so the guard is never reached',
    'statement-13': 'unbilled: of the entries kept by the card, only a '
                    'transfer into it is not its own, and posted() leaves '
                    'transfers out already',
    'statement-15': 'instalmentsOn: a purchase in one payment has nothing '
                    'still to bill after today, so stillToBill > 0 leaves '
                    'it out already',
    'statement-21': "statementDue's cache key: closedBy is today less a "
                    'day, so the key changes with today either way',
    'recurring-04': '_settled: a day in the month after the latest booking '
                    'and today is after every booking and after today, '
                    'and in none of their months, so no booking can take it',
    'recurring-12': 'pendingDate: unpostedDates already gives a paused item '
                    'no days, so it is null either way',
    'cardcycle-01': 'installmentAmounts: installmentShares of one payment '
                    'is the whole total, as [total] is',
    'cardcycle-10': '_stepsOf: billingSteps is only asked of a purchase in '
                    'more than one instalment (the running balance, '
                    'cancelledBy and stillToBill all check first)',
    'amount-12': "keyedAmount: at scale 0 the zeros are '.', which no "
                 'figure without decimals ends with',
    'statement-02': 'owedFromClose: _after already gives only entries after '
                    'the close, so a payment on the close day never reaches '
                    'the check',
    'cardcycle-17': 'stillToBill: a refund dated after the day cancels '
                    'on its own day or later, and its changes come to '
                    'nothing, so counting them changes no sum',
}
