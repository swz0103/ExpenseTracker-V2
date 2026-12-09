import 'dart:io';

/// The app's folders as data: the one place the rule tests learn them, so
/// a folder that is renamed (docs/adr/0009) is changed here and nowhere
/// else. Paths are from the app folder.
abstract final class Layout {
  static const src = 'lib/src';
  static const coreDir = 'lib/src/core/';
  static const featuresDir = 'lib/src/features/';
  static const appDir = 'lib/src/app/';
  static const demoDir = 'lib/src/app/demo/';
  static const ledgerDir = 'lib/src/core/ledger/';

  /// The parts of core, and the other parts each may import. A part may
  /// always import itself.
  static const coreParts = <String, List<String>>{
    'formatting': [],
    // The one clock the app reads the time from.
    'time': [],
    'diagnostics': ['time'],
    'charts': ['formatting'],
    'ledger': ['formatting', 'diagnostics', 'time'],
    'platform': ['ledger', 'formatting', 'diagnostics', 'time'],
    // What the person is told, in one place: of the ledger's values, and
    // of what the phone answered (a scan, the look for a newer version),
    // whose outcomes platform names. Platform uses no words, so the two
    // cannot come to need each other.
    'messages': ['ledger', 'formatting', 'platform'],
    'widgets': [
      'messages',
      'formatting',
      'ledger',
      'charts',
      'platform',
      'diagnostics',
      'time',
      'navigation',
    ],
    // Opening pages and flows: Nav, AppRoutes, openFullScreen; a page of
    // the settings opened on the setting a search found (its words).
    'navigation': ['ledger', 'platform', 'formatting'],
  };

  /// The design system, a package of its own: where colours, type sizes
  /// and buttons are named. Its `display/` (how amounts and dates are
  /// written) and `words/` paint nothing, so a model may use them.
  static const designRoot = '../../packages/design/lib';
  static const designPackage = 'package:design/';
  static const designPlain = [
    'package:design/display/',
    'package:design/words/',
  ];

  /// Every folder of code the screens are made of: the app's, the design
  /// system's and each module's. The rules about what a screen may write
  /// read them all, so code does not escape them by moving to a package.
  static List<String> get screenRoots => [
    'lib',
    designRoot,
    for (final m in Directory('../../modules').listSync()..sort(_byPath))
      if (m is Directory && Directory('${m.path}/lib').existsSync())
        '${m.path}/lib',
  ];

  static int _byPath(FileSystemEntity a, FileSystemEntity b) =>
      a.path.compareTo(b.path);

  /// Every Dart file under [screenRoots].
  static List<File> screenFiles() => [
    for (final root in screenRoots)
      for (final f in Directory(root).listSync(recursive: true)..sort(_byPath))
        if (f is File && f.path.endsWith('.dart')) f,
  ];

  /// [path] of a screen file as the rule tests name it: from `lib/src/`
  /// for the app's, from the repository's root for a package's
  /// (`packages/design/lib/dialogs.dart`).
  static String shortPath(String path) {
    final p = path.replaceAll(r'\', '/');
    if (p.startsWith('$src/')) return p.substring(src.length + 1);
    if (p.startsWith('../../')) return p.substring('../../'.length);
    return p;
  }

  /// The file a [shortPath] names.
  static File fileOf(String shortPath) =>
      shortPath.startsWith('packages/') || shortPath.startsWith('modules/')
      ? File('../../$shortPath')
      : File('$src/$shortPath');

  /// The folders inside a feature, and those that hold screens.
  static const featureFolders = ['model', 'ui', 'forms'];
  static const screenFolders = ['/ui/', '/forms/'];
  static const modelFolder = '/model/';

  /// Folders that paint, which no model or the ledger may import.
  static const paintingDirs = ['core/charts/'];

  /// The one file that pushes a route.
  static const routePusher = '$designRoot/feedback.dart';

  /// The one file of the ledger that touches storage.
  static const storageFile =
      'lib/src/core/ledger/persistence/sql_ledger_data_source.dart';

  /// The ledger's folders, lowest first: each may use only those before
  /// it, and the plain helpers beside ledger.dart. The persistence folder
  /// and ledger.dart put the book together and may use them all but the
  /// commands ([persistenceDir]); of persistence, the commands use only
  /// the batch they hand over ([commandsMayUse]), which needs the models
  /// alone (review 93, R93-10).
  static const ledgerLayers = [
    'models/',
    'cache/',
    'repositories/',
    'services/',
    // The journal of postings beside the records: what the records are
    // as intents, posted afresh, and checked against the services.
    'journal/',
    'commands/',
  ];
  static const ledgerHelpers = [
    'amount_visibility.dart',
    'card_cycle.dart',
    'portfolio.dart',
    'trading.dart',
  ];
  static const commandsMayUse = [
    'persistence/write_batch.dart',
    'persistence/unit_of_work.dart',
  ];

  /// Where the book is put together and kept, inside the ledger.
  static const persistenceDir = 'persistence/';

  /// What the ledger may import besides itself.
  static const ledgerMayImport = [
    'lib/src/core/diagnostics/',
    'lib/src/core/formatting/',
  ];

  /// How long a file grows before it should be split or say why not.
  static const fileGuide = 600;
}
