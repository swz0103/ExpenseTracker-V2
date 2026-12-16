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

  test('a busy repository is asked again as its Retry-After says, within '
      'bounds; past them, or on any other refusal, the run fails and '
      'writes nothing', () async {
    const script = r"""
import email.utils, io, json, os, pathlib, sys, tempfile, urllib.error
sys.path.insert(0, 'tool')
import notice_files as nf

def refusal(code, retry=None):
    headers = {} if retry is None else {'Retry-After': retry}
    return urllib.error.HTTPError('u', code, 'no', headers, io.BytesIO())

class Body(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False

def run(answers, now=1000.0):
    answers = list(answers)
    waits = []
    def urlopen(url, timeout):
        a = answers.pop(0)
        if isinstance(a, Exception): raise a
        return Body(a)
    try:
        got = nf._get('u', urlopen=urlopen, sleep=waits.append, now=lambda: now)
        out = 'none' if got is None else got.decode()
    except nf.Unreachable as e:
        out = 'unreachable'
    except urllib.error.HTTPError as e:
        out = f'http {e.code}'
    return {'out': out, 'waits': waits, 'tries_left': len(answers)}

date = email.utils.formatdate(1000 + 45, usegmt=True)
result = {
    'retry_after': run([refusal(429, '30'), b'ok']),
    'retry_date': run([refusal(429, date), b'ok']),
    'backoff': run([refusal(429), refusal(503), urllib.error.URLError('reset'), b'ok']),
    'capped': run([refusal(429, '3600'), b'ok']),
    'gone': run([refusal(404)]),
    'forbidden': run([refusal(403), b'never']),
    'always_busy': run([refusal(429)] * 20),
    'always_long': run([refusal(429, '120')] * 20),
}

# main(): a library the repository never gives fails the run and leaves
# the notices file as it was.
folder = pathlib.Path(tempfile.mkdtemp())
nf.LOCKFILE = folder / 'gradle.lockfile'
nf.LOCKFILE.write_text('a.b:c:1=sideloadReleaseRuntimeClasspath\n')
nf.OUT = folder / 'notice-files.json'
nf.OUT.write_text('before')
nf.CACHE = folder / 'cache'
def busy(url, timeout): raise refusal(429, '1')
nf.urllib.request.urlopen = busy
nf.time.sleep = lambda s: None
try:
    nf.main()
    result['main'] = 'passed'
except nf.Unreachable as e:
    result['main'] = 'unreachable'
result['kept'] = nf.OUT.read_text()
print(json.dumps(result))
""";
    final result = await Process.run('python3', ['-c', script]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final out = jsonDecode('${result.stdout}') as Map<String, Object?>;
    Map<String, Object?> of(String key) => out[key]! as Map<String, Object?>;
    // Retry-After in seconds or as a date, waited as asked.
    expect(of('retry_after'), {
      'out': 'ok',
      'waits': [30],
      'tries_left': 0,
    });
    expect(of('retry_date')['out'], 'ok');
    expect(of('retry_date')['waits'], [45]);
    // Without one, twice as long each time; a dropped connection too.
    expect(of('backoff'), {
      'out': 'ok',
      'waits': [2, 4, 8],
      'tries_left': 0,
    });
    // Never longer than two minutes at once.
    expect(of('capped')['waits'], [120]);
    expect(of('gone'), {'out': 'none', 'waits': <Object?>[], 'tries_left': 0});
    // A refusal that waiting does not mend fails at once.
    expect(of('forbidden'), {
      'out': 'http 403',
      'waits': <Object?>[],
      'tries_left': 1,
    });
    // Bounded: a fixed number of tries, ten minutes of waiting in all,
    // then a failure, never a quiet pass.
    final busy = of('always_busy');
    expect(busy['out'], 'unreachable');
    expect(busy['waits'], [2, 4, 8, 16, 32, 64, 120]);
    expect(busy['tries_left'], 12);
    final long = of('always_long');
    expect(long['out'], 'unreachable');
    expect(long['waits'], [120, 120, 120, 120, 120]);
    expect(out['main'], 'unreachable');
    expect(out['kept'], 'before');
  });

  test('the POM is read first and only the archive it names is asked for: '
      'a bill of materials asks for no archive at all', () async {
    const script = r"""
import json, sys
sys.path.insert(0, 'tool')
import notice_files as nf
nf._cached = lambda coordinate: None
central = nf.REPOSITORIES[-1]
def pom(packaging):
    body = f'<packaging>{packaging}</packaging>' if packaging else ''
    return f'<project>{body}</project>'.encode()
files = {
    'b/bom/1/bom-1.pom': pom('pom'),
    'a/lib/1/lib-1.pom': pom('aar'),
    'a/lib/1/lib-1.aar': b'AAR',
    'j/lib/1/lib-1.pom': pom(None),
    'j/lib/1/lib-1.jar': b'JAR',
}
out = {}
for coordinate in ('b:bom:1', 'a:lib:1', 'j:lib:1'):
    asked = []
    def get(url):
        asked.append(url)
        if not url.startswith(central + '/'):
            return None
        return files.get(url[len(central) + 1:])
    archive = nf.fetch(coordinate, get)
    out[coordinate] = {
        'archive': archive.decode() if archive else None,
        'central': [u[len(central) + 1:] for u in asked if u.startswith(central)],
    }
print(json.dumps(out))
""";
    final result = await Process.run('python3', ['-c', script]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final out = jsonDecode('${result.stdout}') as Map<String, Object?>;
    expect(out['b:bom:1'], {
      'archive': null,
      'central': ['b/bom/1/bom-1.pom'],
    });
    expect(out['a:lib:1'], {
      'archive': 'AAR',
      'central': ['a/lib/1/lib-1.pom', 'a/lib/1/lib-1.aar'],
    });
    expect(out['j:lib:1'], {
      'archive': 'JAR',
      'central': ['j/lib/1/lib-1.pom', 'j/lib/1/lib-1.jar'],
    });
  });

  test('every failure says why on stderr and exits 1, never silently; an '
      'archive spoiled in transit is fetched once more, and only once '
      '(CI locks job on ee6040e)', () async {
    Future<ProcessResult> python(String body) => Process.run('python3', [
      '-c',
      'import sys, urllib.error\nsys.path.insert(0, "tool")\n'
          'import notice_files as nf\n$body',
    ]);
    // A failure foreseen, one not, a refusal and a busy repository: each
    // exits 1 and says its reason.
    for (final (raised, said) in [
      ('nf.Failed("a:b:1: no pom")', 'a:b:1: no pom'),
      ('KeyError("version")', "KeyError: 'version'"),
      (
        'urllib.error.HTTPError("https://x/a.pom", 403, "Forbidden", {}, None)',
        'https://x/a.pom: HTTP 403 Forbidden, not asked again',
      ),
      ('nf.Unreachable("https://x/a.jar: HTTP 429 after 8 tries")', '429'),
    ]) {
      final result = await python(
        'def entry(): raise $raised\nnf.run(entry)\nprint("not reached")',
      );
      expect(result.exitCode, 1, reason: raised);
      expect('${result.stdout}', isEmpty);
      expect('${result.stderr}', contains(said));
      expect('${result.stderr}', contains('notice-files.json is not written'));
    }
    // An archive that is not a zip, then one that is: read on the second.
    final once = await python(r'''
import io, json, zipfile
out = io.BytesIO()
with zipfile.ZipFile(out, 'w') as z:
    z.writestr('META-INF/NOTICE', 'the notice')
answers = [b'cut short', out.getvalue()]
asked = []
def fetch(coordinate):
    asked.append(coordinate)
    return answers.pop(0)
print(json.dumps({'found': nf.library_notices('a:b:1', fetch), 'asked': len(asked)}))
''');
    expect(once.exitCode, 0, reason: '${once.stderr}');
    expect(jsonDecode('${once.stdout}'), {
      'found': ['the notice'],
      'asked': 2,
    });
    expect('${once.stderr}', contains('a:b:1: BadZipFile'));
    expect('${once.stderr}', contains('fetching it once more'));
    // Spoiled twice: the run stops after that one retry, saying both.
    final twice = await python(r'''
asked = []
def fetch(coordinate):
    asked.append(coordinate)
    return b'cut short'
nf.run(lambda: nf.library_notices('a:b:1', fetch))
''');
    expect(twice.exitCode, 1);
    expect('${twice.stderr}', contains('a:b:1: BadZipFile'));
    expect('${twice.stderr}', contains('after one retry'));
    expect('${twice.stderr}', contains('the first try: BadZipFile'));
    // A refusal is not tried again here: _get has said it once and for all.
    final refused = await python(r'''
asked = []
def fetch(coordinate):
    asked.append(coordinate)
    raise urllib.error.HTTPError('https://x/a.pom', 403, 'Forbidden', {}, None)
try:
    nf.library_notices('a:b:1', fetch)
except urllib.error.HTTPError:
    print(len(asked))
''');
    expect('${refused.stdout}'.trim(), '1');
  });

  test('a busy Maven Central cannot fail the run: the POMs Gradle has '
      'cached are read first, then Central\'s mirror; the file written is '
      'byte for byte the one the network gives, and a POM missing '
      'everywhere still fails (CI locks job, 429 on '
      'kotlinx-coroutines-bom-1.8.0.pom)', () async {
    const script = r"""
import hashlib, io, json, pathlib, sys, tempfile, urllib.error, zipfile
sys.path.insert(0, 'tool')
import notice_files as nf
import google_notices as gn

google, central = nf.REPOSITORIES
mirror = nf.MIRRORS[central]

def archive(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w') as z:
        for name, data in files.items():
            z.writestr(name, data)
    return out.getvalue()

def pom(packaging):
    body = f'<packaging>{packaging}</packaging>' if packaging else ''
    return f'<project>{body}</project>'.encode()

# repository -> path -> bytes: a bill of materials and two jars on
# Central, an aar on Google's Maven.
served = {
    google: {
        'a/lib/1/lib-1.pom': pom('aar'),
        'a/lib/1/lib-1.aar': archive({'META-INF/NOTICE': 'aar notice'}),
    },
    central: {
        'b/bom/1/bom-1.pom': pom('pom'),
        'j/lib/1/lib-1.pom': pom(None),
        'j/lib/1/lib-1.jar': archive({'META-INF/NOTICE.txt': 'jar notice'}),
        'n/lib/1/lib-1.pom': pom('jar'),
        'n/lib/1/lib-1.jar': archive({'a.class': 'x'}),
    },
}
served[mirror] = served[central]
LOCK = ''.join(f'{c}=sideloadReleaseRuntimeClasspath\n'
               for c in ('b:bom:1', 'a:lib:1', 'j:lib:1', 'n:lib:1'))

class Body(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False

def refusal(code):
    return urllib.error.HTTPError('u', code, 'no', {}, io.BytesIO())

def network(busy=(), down=()):
    asked = []
    def urlopen(url, timeout):
        asked.append(url)
        for repository, files in served.items():
            if url.startswith(repository + '/'):
                if repository in busy: raise refusal(429)
                path = url[len(repository) + 1:]
                if repository in down or path not in files: raise refusal(404)
                return Body(files[path])
        raise AssertionError(url)
    return urlopen, asked

def gradle_cache(folder, entries):
    # Gradle's layout: group/artifact/version/<sha1 of the file>/name.
    for coordinate, kind, data in entries:
        group, artifact, version = coordinate.split(':')
        digest = hashlib.sha1(data).hexdigest()
        where = folder / group / artifact / version / digest
        where.mkdir(parents=True, exist_ok=True)
        (where / f'{artifact}-{version}.{kind}').write_bytes(data)

def run(urlopen, cache=(), lock=LOCK):
    folder = pathlib.Path(tempfile.mkdtemp())
    nf.HERE = folder
    nf.LOCKFILE = folder / 'gradle.lockfile'
    nf.LOCKFILE.write_text(lock)
    nf.OUT = folder / 'notice-files.json'
    nf.OUT.write_bytes(b'before')
    nf.CACHE = folder / 'cache'
    gradle_cache(nf.CACHE, cache)
    nf.urllib.request.urlopen = urlopen
    nf.time.sleep = lambda s: None
    try:
        nf.main()
        outcome = 'written'
    except nf.Unreachable as e:
        outcome = 'unreachable'
    except nf.Failed as e:
        outcome = f'failed: {e}'
    return outcome, nf.OUT.read_bytes()

result = {}
urlopen, asked = network()
outcome, plain = run(urlopen)
result['plain'] = {'outcome': outcome, 'out': json.loads(plain)}

# Central answers 429 to everything; the POMs are in Gradle's cache (the
# locks job has just resolved them), the jars too.
poms = [(c, 'pom', served[r][p]) for r, c, p in [
    (central, 'b:bom:1', 'b/bom/1/bom-1.pom'),
    (google, 'a:lib:1', 'a/lib/1/lib-1.pom'),
    (central, 'j:lib:1', 'j/lib/1/lib-1.pom'),
    (central, 'n:lib:1', 'n/lib/1/lib-1.pom'),
]]
jars = [('j:lib:1', 'jar', served[central]['j/lib/1/lib-1.jar']),
        ('n:lib:1', 'jar', served[central]['n/lib/1/lib-1.jar'])]
urlopen, asked = network(busy=(central, mirror))
outcome, out = run(urlopen, poms + jars)
result['cached'] = {'outcome': outcome, 'same': out == plain,
                    'central': [u for u in asked if u.startswith(central)]}

# Nothing cached, Central busy throughout: its mirror gives the files.
urlopen, asked = network(busy=(central,))
outcome, out = run(urlopen)
result['mirror'] = {'outcome': outcome, 'same': out == plain,
                    'mirror': sorted(u[len(mirror) + 1:] for u in asked
                                     if u.startswith(mirror))}

# A cached file whose bytes do not match its hash is not read.
folder = pathlib.Path(tempfile.mkdtemp())
gradle_cache(folder, [('b:bom:1', 'pom', pom('pom')), ('n:lib:1', 'pom', pom('jar'))])
spoiled = next(folder.glob('b/bom/1/*/bom-1.pom'))
spoiled.write_bytes(pom('jar'))
nf.CACHE = folder
result['spoiled'] = nf._cached_file('b:bom:1', 'pom')
result['sound'] = nf._cached_file('n:lib:1', 'pom').decode()

# Central busy and its mirror without the file: Central's failure
# stands, the file is not taken as missing.
urlopen, asked = network(busy=(central,), down=(mirror,))
outcome, out = run(urlopen)
result['mirror_lags'] = {'outcome': outcome, 'kept': out.decode()}

# A POM in no cache and on no repository fails the run, as before.
urlopen, asked = network()
outcome, out = run(urlopen, lock=LOCK + 'x:gone:1=playReleaseRuntimeClasspath\n')
result['gone'] = {'outcome': outcome, 'kept': out.decode()}

# google_notices.py reads Gradle's cache too, asking nothing then.
folder = pathlib.Path(tempfile.mkdtemp())
gradle_cache(folder, [('a:lib:1', 'aar', served[google]['a/lib/1/lib-1.aar'])])
nf.CACHE = folder
urlopen, asked = network(busy=(google,))
nf.urllib.request.urlopen = urlopen
result['google'] = {'same': gn.fetch('a:lib:1') == served[google]['a/lib/1/lib-1.aar'],
                    'asked': asked}
print(json.dumps(result))
""";
    final result = await Process.run('python3', ['-c', script]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    // main() prints a line per library; the findings are the last line.
    final lines = const LineSplitter().convert('${result.stdout}');
    final out = jsonDecode(lines.last) as Map<String, Object?>;
    Map<String, Object?> of(String key) => out[key]! as Map<String, Object?>;
    expect(of('plain'), {
      'outcome': 'written',
      'out': {
        'checked': ['a:lib:1', 'b:bom:1', 'j:lib:1', 'n:lib:1'],
        'notices': {'a:lib:1': 'aar notice', 'j:lib:1': 'jar notice'},
      },
    });
    // From the cache: the same bytes, and Central never asked.
    expect(of('cached'), {
      'outcome': 'written',
      'same': true,
      'central': <Object?>[],
    });
    // From the mirror: the same bytes.
    expect(of('mirror')['outcome'], 'written');
    expect(of('mirror')['same'], true);
    expect(of('mirror')['mirror'], [
      'b/bom/1/bom-1.pom',
      'j/lib/1/lib-1.jar',
      'j/lib/1/lib-1.pom',
      'n/lib/1/lib-1.jar',
      'n/lib/1/lib-1.pom',
    ]);
    expect(out['spoiled'], isNull);
    expect(out['sound'], '<project><packaging>jar</packaging></project>');
    expect(of('mirror_lags'), {'outcome': 'unreachable', 'kept': 'before'});
    expect(of('gone')['outcome'], startsWith('failed: x:gone:1: no pom'));
    expect(of('gone')['kept'], 'before');
    expect(of('google'), {'same': true, 'asked': <Object?>[]});
  });
}
