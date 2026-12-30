/// Every path the rules know about, in one place. Today's layout; later
/// phases move code and only edit this file. All paths are relative to the
/// repository root, with `/` between folders.
library;

/// The app's Dart root.
const appLib = 'apps/expense_tracker/lib';

/// The app's tests.
const appTest = 'apps/expense_tracker/test';

/// The app's package name, for `package:` imports of its own files.
const appPackage = 'expense_tracker';

/// Where each feature lives: `<featuresDir>/<name>/...`.
const featuresDir = '$appLib/src/features';

/// Where each feature's tests live: `<featureTestsDir>/<name>/...`.
const featureTestsDir = '$appTest/features';

/// Roots scanned for Dart files (code and tests).
const scanRoots = [
  'apps/expense_tracker/lib',
  'apps/expense_tracker/test',
  'packages/core/lib',
  'packages/core/test',
  'packages/domain/lib',
  'packages/domain/test',
  'packages/kernel/lib',
  'packages/kernel/test',
  '$designDir/lib',
  '$designDir/test',

  '$shellDir/lib',
  '$shellDir/test',
  ledgerDir,
  modulesDir,
  infrastructureDir,
];

/// The contribution points the app's screens read and modules add to: a
/// Flutter package.
const shellDir = 'packages/shell';

/// The design system: a Flutter package of colours, type, controls,
/// dialogs, how amounts and dates are written, and the shared words.
const designDir = 'packages/design';

/// The data packages, `<infrastructureDir>/<name>/` each with `lib/` and
/// `test/`: storage, vault and market.
const infrastructureDir = 'infrastructure';

/// The subject packages of the ledger, `<ledgerDir>/<subject>/` each with
/// `lib/{model,rules,calc}/` and `test/`. Pure (rule A4); every file of
/// their `lib/` needs a test (rule C1a).
const ledgerDir = 'packages/ledger';

/// The ledger subject package [path] belongs to, as
/// `packages/ledger/<subject>`, or null.
String? ledgerPackageOf(String path) {
  const prefix = '$ledgerDir/';
  if (!path.startsWith(prefix)) return null;
  final subject = path.substring(prefix.length).split('/').first;
  return subject.isEmpty ? null : '$prefix$subject';
}

/// The modules, `<modulesDir>/<name>/` each with its entry files directly
/// under `lib/` (exports only) and its insides under
/// [moduleInside]: `calc/` (pure, rule A4), `model/`, `feature/` (what it
/// adds to the contribution points); and `test/`. Every file of the
/// insides needs a test (rule C1a).
const modulesDir = 'modules';

/// Where a module's code is, under the module: its `lib/src/`.
const moduleInside = 'lib/src/';

/// Whether [path], under a module, is in its folder [folder] (`calc/`,
/// `model/`, `feature/`) of [moduleInside].
bool inModuleFolder(String path, String folder) {
  final pkg = modulePackageOf(path);
  return pkg != null && path.startsWith('$pkg/$moduleInside$folder');
}

/// The module [path] belongs to, as `modules/<name>`, or null.
String? modulePackageOf(String path) {
  const prefix = '$modulesDir/';
  if (!path.startsWith(prefix)) return null;
  final name = path.substring(prefix.length).split('/').first;
  return name.isEmpty || !path.substring(prefix.length).contains('/')
      ? null
      : '$prefix$name';
}

/// Whether [path] is code of the screens: the app's, the design system's,
/// the shell's contribution points or a module's feature. The rules about how screens write numbers, read
/// the clock, catch errors and split files (B2, B3, D2, E1) look here.
bool isScreenCode(String path) =>
    path.startsWith('$appLib/') ||
    path.startsWith('$designDir/lib/') ||
    path.startsWith('$shellDir/lib/') ||
    inModuleFolder(path, 'feature/');

/// The folders of a module's `lib/` that are pure calculation (rule A4):
/// its feature may build on the shell's screens.
const modulePureFolders = ['calc/', 'model/'];

/// Pure packages (rule A4) and the tests they must have (rule C1a).
const purePackages = ['packages/core', 'packages/domain', 'packages/kernel'];

/// Packages a feature must not import (rule A3).
const dataPackages = ['storage', 'vault', 'market'];

/// Folders a feature must not import from (rule A3).
const dataFolders = [
  '$appLib/src/app/android/',
  '$appLib/src/core/ledger/persistence/',
];

/// The most lines a function, method or constructor of the code has
/// without an excuse beside it (rule D3).
const functionGuide = 80;

/// How many ways a function may go before it should be split (D4).
const branchGuide = 30;

/// Imports forbidden in the pure packages (rule A4).
const impurePrefixes = ['package:flutter/', 'dart:io', 'dart:ui', 'dart:ffi'];

/// The clock implementation: the one file of the pure packages that may
/// call `DateTime.now()` (rule A4).
const clockFiles = ['packages/core/lib/time/clock.dart'];

/// Owners of number formatting and parsing (rule B2): the amount parser,
/// figures and percentages of core, and how the design system shows them.
const numberFormatOwners = ['packages/core/lib', '$designDir/lib/display/'];

/// Where a figure may be grouped with `groupDigits` (rule B10): the
/// amount display and the ledger's shown amounts.
const groupDigitsOwners = [
  '$designDir/lib/display/',
  '$appLib/design_system/display/',
  '$appLib/src/core/widgets/shown_amounts.dart',
];

/// Owners of "now" (rule B3): the time folder and the composition roots.
const clockOwners = [
  '$appLib/src/core/time/',
  '$appLib/main.dart',
  '$appLib/main_preview.dart',
];

/// Owner of padding numbers into dates and times shown to people
/// (rule B3); machine forms (`2026-01-05`, file stamps) are core's
/// `BusinessDate`, `YearMonth` and `twoDigits`.
const paddingOwners = ['$designDir/lib/display/'];

/// Where user-facing text must not be written inline (rule B9): the
/// app's features and frame, and every module's `lib/` ([isModuleLib]).
const textScopes = ['$appLib/src/features/', '$appLib/src/app/'];

/// Owners of the user-facing text (rule B9): the app's catalogues, the
/// design system's shared words, and each module's words file
/// ([moduleWordsFile]).
const textOwners = ['$appLib/src/core/messages/', '$designDir/lib/words/'];

/// Each module's words, under its insides ([moduleInside]): the one file
/// of it that writes what the person reads (rules B7 and B9).
const moduleWordsFile = 'model/words.dart';

/// Whether [path] is under a module's `lib/`.
bool isModuleLib(String path) =>
    modulePackageOf(path) != null &&
    path.startsWith('${modulePackageOf(path)}/lib/');

/// Whether [path] is a module's words file ([moduleWordsFile]).
bool isModuleWords(String path) =>
    modulePackageOf(path) != null &&
    path == '${modulePackageOf(path)}/$moduleInside$moduleWordsFile';

/// The status words (rule B7): written as a string literal only by their
/// owners; everywhere else they come from the status presentation.
const statusWords = [
  '已逾期',
  '已繳清',
  '已出帳',
  '未出帳',
  '超支',
  '快用完',
  '已賣光',
  '已入帳',
  '已略過',
  '已暫停',
  '已結清',
  '部分收回',
];

/// Where rule B7 looks: the app's code, and every module's `lib/`
/// ([isModuleLib]), whose words file owns its statuses' words.
const statusWordScopes = ['$appLib/'];

/// Owners of the status words (rule B7): the status presentation and its
/// messages file.
const statusWordOwners = [
  '$appLib/design_system/display/status.dart',
  'packages/design/lib/words/status_words.dart',
];

/// Owner of calendar arithmetic (rule B4): core's time folder.
const calendarOwners = ['packages/core/lib/time/'];

/// Values with one owner (rule B5), each written only under its owners.
const ownedValues = <Object, List<String>>{
  // The app's font family: `appFont`.
  'Nunito': ['$designDir/lib/theme.dart'],
  // The build-number define: `currentBuild`.
  'APP_BUILD': ['$appLib/src/features/settings/model/app_update.dart'],
  // The last calendar year: `maxYear`.
  9999: ['packages/core/lib/time/month_arithmetic.dart'],
  // The home currency's code: `Currency.ntd`.
  'TWD': ['packages/core/lib/money/money.dart'],
  // Where the source and the releases are: `LicenseWords.repository`;
  // the update's addresses are built on it.
  'https://github.com/swz0103/ExpenseTracker-V2': [
    '$appLib/src/core/messages/legal_messages.dart',
  ],
};

/// Where the registry of single sources lives.
const ownersFile = 'tooling/rules/owners.yaml';

/// Where the ratchet baseline lives.
const baselineFile = 'tooling/rules/baseline.json';
