#!/usr/bin/env python3
"""Collect the third-party notices Google's Android libraries carry.

Google Play services and ML Kit AARs ship `third_party_licenses.json` and
`third_party_licenses.txt` at their root: the notices of the open-source
code compiled into them (Protocol Buffers, Guava, Dagger...). Android's
build does not put those files in the APK, and Flutter's license page
does not know them, so this script reads them from every Google-hosted
library the release build packages (android/app/gradle.lockfile) and
writes one asset the app registers with LicenseRegistry
(lib/src/app/bundled_licenses.dart):

    assets/licenses/google-third-party.json
      {"checked": ["group:artifact:version", ...],
       "libraries": {"<name>": <index into texts>, ...},
       "texts": ["<notice>", ...]}

`checked` lists every library looked at, with notices or without, so a
test (test/app/bundled_licenses_test.dart) can tell when the lockfile has
moved on and this must be run again:

    python3 tool/google_notices.py        # in apps/expense_tracker

Standard library only. Reads Gradle's cache, and downloads from
dl.google.com (Google's Maven) what it does not hold.
"""

import io
import json
import pathlib
import sys
import zipfile

import notice_files  # its _get: the same retries on a busy repository

HERE = pathlib.Path(__file__).resolve().parent.parent
LOCKFILE = HERE / 'android' / 'app' / 'gradle.lockfile'
OUT = HERE / 'assets' / 'licenses' / 'google-third-party.json'
MAVEN = 'https://dl.google.com/android/maven2'

# The groups served from Google's Maven whose libraries are Google's own
# builds; the open-source ones elsewhere (AndroidX, Kotlin) carry no
# such files and are covered by Apache-2.0.txt.
GOOGLE_GROUPS = (
    'com.google.android.gms',
    'com.google.mlkit',
    'com.google.android.odml',
    'com.google.android.datatransport',
    'com.google.firebase',
)

RELEASE = ('sideloadReleaseRuntimeClasspath', 'playReleaseRuntimeClasspath')


def google_libraries(lockfile):
    """`group:artifact:version` of each Google library a release packages."""
    found = set()
    for line in lockfile.read_text(encoding='utf-8').splitlines():
        if line.startswith('#') or '=' not in line:
            continue
        coordinate, classpaths = line.split('=', 1)
        if not any(c in classpaths.split(',') for c in RELEASE):
            continue
        group = coordinate.split(':')[0]
        if group in GOOGLE_GROUPS:
            found.add(coordinate)
    return sorted(found)


def fetch(coordinate):
    # Gradle's cache first, as notice_files.py reads it (the same bytes,
    # their SHA-1 checked); the network for what it does not hold.
    cached = notice_files._cached(coordinate)
    if cached is not None:
        return cached
    group, artifact, version = coordinate.split(':')
    base = f"{MAVEN}/{group.replace('.', '/')}/{artifact}/{version}/{artifact}-{version}"
    for kind in ('aar', 'jar'):
        # Asked again when the repository is busy, as notice_files.py does.
        archive = notice_files._get(f'{base}.{kind}')
        if archive is not None:
            return archive
    sys.exit(f'{coordinate}: neither an aar nor a jar on {MAVEN}')


def notices(archive):
    """name -> notice text, from one library's own files; none for most."""
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        names = set(z.namelist())
        if not {'third_party_licenses.json', 'third_party_licenses.txt'} <= names:
            return {}
        index = json.loads(z.read('third_party_licenses.json'))
        text = z.read('third_party_licenses.txt')
    return {
        name: text[at['start']:at['start'] + at['length']].decode('utf-8').strip()
        for name, at in index.items()
    }


def main():
    checked = google_libraries(LOCKFILE)
    texts = []
    libraries = {}
    for coordinate in checked:
        print(coordinate, flush=True)
        for name, text in notices(fetch(coordinate)).items():
            # The same name with another text (another version of its
            # notice): the first one stays.
            if name in libraries:
                continue
            if text not in texts:
                texts.append(text)
            libraries[name] = texts.index(text)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(
        json.dumps(
            {
                'checked': checked,
                'libraries': dict(sorted(libraries.items())),
                'texts': texts,
            },
            ensure_ascii=False,
            indent=1,
        ) + '\n',
        encoding='utf-8',
    )
    print(f'{len(libraries)} libraries, {len(texts)} texts -> {OUT.relative_to(HERE)}')


if __name__ == '__main__':
    try:
        main()
    except notice_files.Unreachable as e:
        sys.exit(f'google_notices.py: {e}; google-third-party.json is not written')
