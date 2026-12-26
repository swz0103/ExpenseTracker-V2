import 'package:flutter/painting.dart';

import '../ledger/ledger.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

Glyph iconFor(String key) => _byName[key] ?? Glyph.other;

/// Every glyph by its name, which is what the ledger keeps: looked up for
/// each row drawn, so not gone through one by one.
final _byName = {for (final glyph in Glyph.values) glyph.name: glyph};

/// Marks an account may take, in groups by what the account is, each
/// with the name a screen reader says. None is a category's mark.
const accountIconGroups = [
  (
    '銀行與存款',
    [
      ('bank', Words.bankKind),
      ('passbook', '存摺'),
      ('vault', '金庫'),
      ('hourglass', '定存'),
      ('piggy', '存錢筒'),
      ('jar', '零錢罐'),
      ('envelope', '信封袋'),
      ('goldBar', '金條'),
      ('post', '郵局'),
      ('broker', '證券戶'),
      ('lockSquareRounded', '鎖定存款'),
      ('pigMoney', '豬公'),
      ('moneybagPlus', '緊急金'),
      ('briefcase2', '公司戶'),
    ],
  ),
  (
    '現金與支付',
    [
      ('cash', '現金'),
      ('bills', '鈔票堆'),
      ('wallet', '皮夾'),
      ('phonePay', '手機支付'),
      ('contactless', '感應卡'),
      ('scan', '掃碼'),
      ('watch', '手錶'),
      ('topUp', '儲值卡'),
      ('cashBanknote', '新鈔'),
      ('qrcode', '行動條碼'),
      ('deviceMobileDollar', '電子錢包'),
      ('points', '點數'),
      ('voucher', '禮券'),
      ('cashHeart', '孝親費'),
    ],
  ),
  (
    '卡片與外幣',
    [
      ('chipCard', '信用卡'),
      ('twoCards', '多張卡'),
      ('globe', '外幣'),
      ('dollar', '美元'),
      ('yen', '日圓'),
      ('exchange', '換匯'),
      ('key', '鑰匙'),
      ('chest', '寶箱'),
    ],
  ),
  (
    '各國貨幣',
    [
      ('euro', '歐元'),
      ('won', '韓元'),
      ('coinPound', '英鎊'),
      ('coinYuan', '人民幣'),
      ('coinRupee', '盧比'),
      ('currencyBaht', '泰銖'),
      ('currencyDong', '越南盾'),
      ('currencyDollarAustralian', '澳幣'),
      ('currencyDollarCanadian', '加幣'),
      ('currencyDollarSingapore', '新加坡幣'),
      ('currencyKroneSwedish', '克朗'),
      ('currencyPeso', '披索'),
      ('currencyReal', '巴西幣'),
      ('currencyLira', '土耳其幣'),
      ('currencyRubel', '盧布'),
      ('currencyDirham', '阿聯幣'),
      ('currencyEthereum', '以太幣'),
      ('bitcoin', '虛擬幣'),
    ],
  ),
  (
    '目標與心願',
    [
      ('diamond', '鑽石'),
      ('crown', '皇冠'),
      ('flag', '目標'),
      ('target', '靶心'),
      ('anchor', '預備金'),
      ('lifebuoy', '救生圈'),
      ('star', '星號'),
      ('sprout', '成長'),
      ('family', '家用'),
      ('user', '自己'),
      ('users', '共用'),
      ('buildingAirport', '旅費'),
      ('schoolBell', '學費'),
      ('rosetteNumber1', '主要帳戶'),
      ('circleNumber2', '第二帳戶'),
      ('rosette', '花章'),
      ('medal2', '獎章'),
    ],
  ),
];

/// The six marks offered first for an account of [kind]; the rest open
/// from 更多.
List<String> usualAccountIcons(AccountKind kind) => switch (kind) {
  AccountKind.bank => const [
    'bank',
    'passbook',
    'piggy',
    'hourglass',
    'vault',
    'globe',
  ],
  AccountKind.wallet => const [
    'phonePay',
    'contactless',
    'scan',
    'topUp',
    'watch',
    'wallet',
  ],
  AccountKind.cash => const [
    'cash',
    'wallet',
    'jar',
    'envelope',
    'bills',
    'piggy',
  ],
  AccountKind.card => const [
    'chipCard',
    'twoCards',
    'contactless',
    'star',
    'diamond',
    'crown',
  ],
  AccountKind.loan || AccountKind.receivable => const [],
};

/// The name a screen reader says for the account mark [key].
String accountIconName(String key) {
  for (final (_, marks) in accountIconGroups) {
    for (final (k, name) in marks) {
      if (k == key) return name;
    }
  }
  return key;
}

/// The marks accounts took before the set above, by the one each now
/// shows, so an account kept from then still has a mark of its own.
const _earlierAccountIcons = {
  'coins': Glyph.jar,
  'safe': Glyph.vault,
  'phone': Glyph.phonePay,
  'chat': Glyph.phonePay,
  'store': Glyph.topUp,
  'ticket': Glyph.contactless,
  'card': Glyph.chipCard,
  'suitcase': Glyph.chest,
  'briefcase': Glyph.passbook,
  'home': Glyph.key,
  'car': Glyph.key,
  'school': Glyph.flag,
  'heart': Glyph.piggy,
  'shield': Glyph.anchor,
  'gift': Glyph.chest,
  'investment': Glyph.goldBar,
};

/// The mark the account key [key] shows: its own, the one an earlier
/// key now stands for, or none when it is not known.
Glyph? accountMark(String key) {
  final earlier = _earlierAccountIcons[key];
  if (earlier != null) return earlier;
  for (final (_, marks) in accountIconGroups) {
    for (final (k, _) in marks) {
      if (k == key) return iconFor(k);
    }
  }
  return null;
}

/// The account's own mark, or its kind's.
Glyph accountIcon(Account account) {
  final key = account.icon;
  return (key == null ? null : accountMark(key)) ?? kindIcon(account.kind);
}

Glyph kindIcon(AccountKind kind) => switch (kind) {
  AccountKind.cash => Glyph.cash,
  AccountKind.bank => Glyph.bank,
  AccountKind.wallet => Glyph.phonePay,
  AccountKind.card => Glyph.chipCard,
  AccountKind.loan => Glyph.loan,
  AccountKind.receivable => Glyph.heart,
};

/// [account]'s colour: the one picked for it, else its kind's.
Color accountColor(Account account) => switch (account.color) {
  final argb? => shownColor(Color(argb)),
  null => accountKindColor(account.kind),
};

Color accountKindColor(AccountKind kind) => switch (kind) {
  AccountKind.cash => AppColors.cash,
  AccountKind.bank => AppColors.bank,
  AccountKind.wallet => AppColors.wallet,
  AccountKind.card => AppColors.card,
  AccountKind.loan => AppColors.investment,
  AccountKind.receivable => AppColors.receivable,
};

String groupName(AccountKind kind) => switch (kind) {
  AccountKind.cash => '現金',
  AccountKind.bank => '銀行帳戶',
  AccountKind.wallet => '電子支付',
  AccountKind.card => '信用卡',
  AccountKind.loan => '貸款',
  AccountKind.receivable => '代墊與應收',
};

/// The colour an entry's amount is written in.
Color entryColor(EntryType type) => switch (type) {
  EntryType.expense => AppColors.negative,
  EntryType.income ||
  EntryType.dividend ||
  EntryType.sell => AppColors.positive,
  EntryType.transfer => AppColors.transfer,
  EntryType.buy => AppColors.investment,
};
