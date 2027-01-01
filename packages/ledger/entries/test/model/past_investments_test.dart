import 'package:ledger_entries/model.dart';
import 'package:test/test.dart';

void main() {
  Entry of(String account, {EntryMark? mark}) => Entry(
    id: 'a',
    date: DateTime.utc(2024, 3, 11),
    type: EntryType.buy,
    amount: 9000,
    account: account,
    holding: '2330',
    shares: 10,
    mark: mark,
  );

  test('過往投資 is what is kept on its own account', () {
    expect(of(pastInvestmentsId).isPast, isTrue);
    expect(of('bank').isPast, isFalse);
  });

  test('a day not remembered is a mark, apart from the account', () {
    expect(of(pastInvestmentsId).isUndated, isFalse);
    expect(of(pastInvestmentsId, mark: EntryMark.undated).isUndated, isTrue);
  });
}
