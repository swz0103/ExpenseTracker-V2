/// Whether [password] is one of those tried first by whoever guesses: a
/// word everyone picks, a run of the keyboard, the alphabet or one key, a
/// year, or up to [_most] of them one after another, with at most one
/// character besides. So `Passw0rd!`, `qwer1234` and `iloveyou2024` are,
/// and `correct horse` is not.
///
/// Such a password falls within the first few million guesses, hours of
/// work even through Argon2id; the rules on length and digits let it by.
bool isCommonPassword(String password) {
  final typed = password.toLowerCase();
  return _pieces(typed) || _pieces(_plain(typed));
}

/// How many words and runs one after another still make a common one.
const _most = 3;

/// Whether [text] is no more than [_most] words and runs, and at most one
/// character besides.
bool _pieces(String text) {
  // At each place, the fewest pieces that reach it, without and with a
  // character left over.
  const never = _most + 1;
  final whole = List.filled(text.length + 1, never);
  final spare = List.filled(text.length + 1, never);
  whole[0] = 0;
  for (var at = 0; at < text.length; at++) {
    void reach(int end, int step) {
      if (whole[at] + step < whole[end]) whole[end] = whole[at] + step;
      if (spare[at] + step < spare[end]) spare[end] = spare[at] + step;
    }

    if (whole[at] < spare[at + 1]) spare[at + 1] = whole[at];
    for (final word in _words) {
      if (text.startsWith(word, at)) reach(at + word.length, 1);
    }
    final run = _runFrom(text, at);
    for (var length = 3; length <= run; length++) {
      reach(at + length, 1);
    }
    if (_year.matchAsPrefix(text, at) != null) reach(at + 4, 1);
  }
  return whole.last <= _most || spare.last <= _most;
}

/// How long the run is that starts at [at]: one character again and again,
/// or each the next of its row, one way or the other.
int _runFrom(String text, int at) {
  var most = 1;
  bool same(String a, String b) => a == b;
  bool beside(String row, String a, String b, int step) {
    final i = row.indexOf(a);
    return i >= 0 && row.indexOf(b) == i + step;
  }

  int along(bool Function(String a, String b) goes) {
    var end = at + 1;
    while (end < text.length && goes(text[end - 1], text[end])) {
      end++;
    }
    return end - at;
  }

  most = along(same);
  for (final row in _rows) {
    for (final step in const [1, -1]) {
      final length = along((a, b) => beside(row, a, b, step));
      if (length > most) most = length;
    }
  }
  return most;
}

/// [text] with the signs written for letters turned back into them.
String _plain(String text) =>
    [for (final sign in text.split('')) _signs[sign] ?? sign].join();

const _signs = {
  '0': 'o',
  '1': 'i',
  '3': 'e',
  '4': 'a',
  '5': 's',
  '7': 't',
  '@': 'a',
  r'$': 's',
  '!': 'i',
};

final _year = RegExp('19[0-9]{2}|20[0-9]{2}');

/// The rows runs are typed along: digits, the alphabet, and a keyboard's
/// rows and columns.
const _rows = [
  '1234567890',
  'abcdefghijklmnopqrstuvwxyz',
  'qwertyuiop',
  'asdfghjkl',
  'zxcvbnm',
  '1qaz2wsx3edc4rfv5tgb6yhn7ujm8ik,9ol.0p;/',
  r'!@#$%^&*()',
];

/// The words of the passwords most often found in leaks, and those a person
/// in Taiwan or keeping this book would think of. The last ones are Chinese
/// words as typed on a Zhuyin keyboard left in English.
const _words = [
  'password', 'passwd', 'pass', 'pwd', 'qwerty', 'admin', 'administrator', //
  'root', 'user', 'guest', 'login', 'welcome', 'letmein', 'access', //
  'secret', 'master', 'default', 'changeme', 'test', 'temp', 'hello', //
  'iloveyou', 'iloveu', 'loveyou', 'love', 'lovely', 'forever', 'angel', //
  'princess', 'sunshine', 'flower', 'monkey', 'dragon', 'tiger', 'panda', //
  'football', 'baseball', 'basketball', 'soccer', 'superman', 'batman', //
  'spiderman', 'ironman', 'pokemon', 'pikachu', 'naruto', 'doraemon', //
  'starwars', 'shadow', 'killer', 'hunter', 'ninja', 'freedom', 'trustno', //
  'whatever', 'computer', 'internet', 'google', 'facebook', 'samsung', //
  'galaxy', 'android', 'iphone', 'apple', 'windows', 'michael', 'jennifer', //
  'jessica', 'michelle', 'jordan', 'daniel', 'charlie', 'ashley', 'andrew', //
  'taiwan', 'taipei', 'woaini', 'nihao', 'mima', 'wode', 'baobao', //
  'money', 'bank', 'extra', 'expense', 'tracker', 'budget', 'account', //
  'ledger', 'jizhang', '1314', '5201314', //
  // 密碼, 我的密碼, 你好, 我愛你.
  'au4a83', 'ji32k7au4a83', 'su3cl3', 'ji394su3', //
];
