import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// tool/notice_files.py (review 124 LOW-7): which files of a library are
/// its NOTICE files, run on archives made here.
void main() {
  test('only a NOTICE at the root or under META-INF counts, in the AAR, '
      'its classes.jar and its libs/*.jar', () async {
    const script = r'''
import io, json, sys, zipfile
sys.path.insert(0, 'tool')
import notice_files

def archive(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w') as z:
        for name, data in files.items():
            z.writestr(name, data)
    return out.getvalue()

nested = archive({'META-INF/NOTICE': 'nested notice'})
inner = archive({
    'META-INF/NOTICE.txt': 'classes notice',
    'NOTICE': 'classes root',
    'libs/inner.jar': nested,
})
lib = archive({'META-INF/NOTICE': 'libs notice'})
aar = archive({
    'NOTICE.md': 'aar root',
    'META-INF/notice': 'aar meta',
    'res/raw/notice_terms.xml': 'resource',
    'assets/NOTICE': 'asset',
    'META-INF/sub/NOTICE': 'deeper',
    'classes.jar': inner,
    'libs/extra.jar': lib,
    'libs/deeper/other.jar': nested,
    'other/classes.jar': nested,
})
print(json.dumps({
    'aar': notice_files.notices(aar),
    'names': {n: notice_files.is_notice(n) for n in [
        'NOTICE', 'NOTICE.txt', 'META-INF/NOTICE', 'META-INF/NOTICE.md',
        'res/raw/notice_terms.xml', 'assets/NOTICE', 'META-INF/a/NOTICE',
        'NOTICES/LICENSE']},
}))
''';
    final result = await Process.run('python3', ['-c', script]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final out = jsonDecode('${result.stdout}') as Map<String, Object?>;
    // Not the resource, the asset, a deeper folder, or a jar elsewhere
    // (nor a jar inside a packaged jar).
    expect(
      out['aar'],
      unorderedEquals([
        'aar root',
        'aar meta',
        'classes notice',
        'classes root',
        'libs notice',
      ]),
    );
    expect(out['names'], {
      'NOTICE': true,
      'NOTICE.txt': true,
      'META-INF/NOTICE': true,
      'META-INF/NOTICE.md': true,
      'res/raw/notice_terms.xml': false,
      'assets/NOTICE': false,
      'META-INF/a/NOTICE': false,
      'NOTICES/LICENSE': false,
    });
  });
}
