/// The places 匯率 has the currencies of, by the code of each: every one
/// the central banks' rates and a traveller's list both hold.
abstract final class RatePlaces {
  static const asia = [
    'JPY',
    'KRW',
    'CNY',
    'HKD',
    'MOP',
    'THB',
    'VND',
    'SGD',
    'MYR',
    'IDR',
    'PHP',
    'INR',
  ];
  static const europe = [
    'EUR',
    'GBP',
    'CHF',
    'CZK',
    'SEK',
    'NOK',
    'DKK',
    'PLN',
    'TRY',
  ];

  /// The Americas and Oceania.
  static const far = ['USD', 'CAD', 'MXN', 'AUD', 'NZD'];

  static const all = [...asia, ...europe, ...far];

  /// Those shown until the person picks their own.
  static const first = [
    'JPY',
    'USD',
    'EUR',
    'KRW',
    'GBP',
    'HKD',
    'THB',
    'AUD',
    'SGD',
    'CNY',
    'CAD',
  ];
}
