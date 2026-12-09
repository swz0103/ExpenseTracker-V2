#!/usr/bin/env python3
"""Collect the NOTICE files of the Android libraries a release packages.

Apache-2.0 section 4(d): a work that ships a NOTICE file has its notices
reproduced by whoever redistributes it. A library's NOTICE sits in its
jar (META-INF/NOTICE, META-INF/NOTICE.txt, ...) or, for an AAR, in the
AAR or the jars it packages (classes.jar, libs/*.jar); Android's build
leaves META-INF/NOTICE* out of the APK, so the license page
(lib/src/app/bundled_licenses.dart) shows them instead. This script reads every library of the release classpaths
(android/app/gradle.lockfile), from Gradle's cache when it is there and
otherwise from Google's Maven or Maven Central, and writes:

    assets/licenses/notice-files.json
      {"checked": ["group:artifact:version", ...],
       "notices": {"group:artifact:version": "<the NOTICE text>", ...}}

`checked` lists every library looked at, with a NOTICE or without (a
Kotlin Multiplatform root, which has no archive, among them), so a test
(test/app/bundled_licenses_test.dart) tells when the lockfile has moved
on and this must be run again. gradle-locks.yml runs it with the
lockfiles it writes.

    python3 tool/notice_files.py        # in apps/expense_tracker

Standard library only.
"""

import io
import json
import pathlib
import sys
import time
import urllib.error
import urllib.request
import zipfile

HERE = pathlib.Path(__file__).resolve().parent.parent
LOCKFILE = HERE / 'android' / 'app' / 'gradle.lockfile'
OUT = HERE / 'assets' / 'licenses' / 'notice-files.json'
REPOSITORIES = (
    'https://dl.google.com/android/maven2',
    'https://repo1.maven.org/maven2',
)
CACHE = pathlib.Path.home() / '.gradle' / 'caches' / 'modules-2' / 'files-2.1'
RELEASE = ('sideloadReleaseRuntimeClasspath', 'playReleaseRuntimeClasspath')


def release_libraries(lockfile):
    """`group:artifact:version` of each library a release packages."""
    found = set()
    for line in lockfile.read_text(encoding='utf-8').splitlines():
        if line.startswith('#') or '=' not in line:
            continue
        coordinate, classpaths = line.split('=', 1)
        if any(c in classpaths.split(',') for c in RELEASE):
            found.add(coordinate)
    return sorted(found)


def _cached(coordinate):
    group, artifact, version = coordinate.split(':')
    folder = CACHE / group / artifact / version
    if not folder.is_dir():
        return None
    for kind in ('aar', 'jar'):
        for path in folder.glob(f'*/{artifact}-{version}.{kind}'):
            return path.read_bytes()
    return None


def _get(url):
    """The file at [url]; None for none there (404). Asked again a few
    times, slower each, when the repository is busy (429, 5xx)."""
    for attempt in range(6):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if (e.code != 429 and e.code < 500) or attempt == 5:
                raise
        time.sleep(2 ** attempt)
    return None


def fetch(coordinate):
    """The library's aar or jar; None for one that has none (a Kotlin
    Multiplatform root, whose platform library is locked on its own, or a
    bill of materials)."""
    cached = _cached(coordinate)
    if cached is not None:
        return cached
    group, artifact, version = coordinate.split(':')
    path = f"{group.replace('.', '/')}/{artifact}/{version}/{artifact}-{version}"
    for repository in REPOSITORIES:
        for kind in ('aar', 'jar'):
            archive = _get(f'{repository}/{path}.{kind}')
            if archive is not None:
                return archive
    for repository in REPOSITORIES:
        if _get(f'{repository}/{path}.pom') is not None:
            return None
    sys.exit(f'{coordinate}: no aar, jar or pom on {REPOSITORIES}')


def is_notice(name):
    """A NOTICE file at the root or directly under META-INF, whatever its
    suffix (NOTICE, NOTICE.txt, NOTICE.md). Not a resource that merely
    starts so (res/raw/notice_*.xml is compiled XML, not a notice;
    review 124 LOW-7)."""
    folder, _, base = name.rpartition('/')
    return folder.upper() in ('', 'META-INF') and base.upper().startswith('NOTICE')


def is_inner_jar(name):
    """A jar an AAR packages: its classes.jar and each of libs/*.jar."""
    folder, _, base = name.rpartition('/')
    return base.endswith('.jar') and (
        (folder == '' and base == 'classes.jar') or folder == 'libs'
    )


def notices(archive, inner=False):
    """The NOTICE texts of one library: its own and those of the jars it
    packages (an AAR's classes.jar and libs/*.jar; not a jar's jars)."""
    found = []
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        for name in sorted(z.namelist()):
            if is_notice(name):
                found.append(z.read(name).decode('utf-8', 'replace').strip())
            elif not inner and is_inner_jar(name):
                found.extend(notices(z.read(name), inner=True))
    return [text for i, text in enumerate(found) if text and text not in found[:i]]


def main():
    checked = release_libraries(LOCKFILE)
    texts = {}
    for coordinate in checked:
        archive = fetch(coordinate)
        found = notices(archive) if archive is not None else []
        print(coordinate, f'{len(found)} NOTICE' if found else '', flush=True)
        if found:
            texts[coordinate] = '\n\n'.join(found)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(
        json.dumps(
            {'checked': checked, 'notices': texts},
            ensure_ascii=False,
            indent=1,
        ) + '\n',
        encoding='utf-8',
    )
    print(f'{len(checked)} libraries, {len(texts)} with a NOTICE -> {OUT.relative_to(HERE)}')


if __name__ == '__main__':
    main()
