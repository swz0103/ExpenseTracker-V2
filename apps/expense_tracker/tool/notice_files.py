#!/usr/bin/env python3
"""Collect the NOTICE files of the Android libraries a release packages.

Apache-2.0 section 4(d): a work that ships a NOTICE file has its notices
reproduced by whoever redistributes it. A library's NOTICE sits in its
jar (META-INF/NOTICE, META-INF/NOTICE.txt, ...) or, for an AAR, in the
AAR or the jars it packages (classes.jar, libs/*.jar); Android's build
leaves META-INF/NOTICE* out of the APK, so the license page
(lib/src/app/bundled_licenses.dart) shows them instead. This script reads every library of the release classpaths
(android/app/gradle.lockfile), from Gradle's cache when it is there and
otherwise from Google's Maven or Maven Central (its POM too: from the
cache first; Central's mirror when Central stays busy), and writes:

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

import email.utils
import hashlib
import http.client
import io
import json
import pathlib
import sys
import time
import traceback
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
# Maven Central's mirror on Google Cloud Storage, the same files: asked
# only when Central stays busy (429) past _get's bounds.
MIRRORS = {
    'https://repo1.maven.org/maven2':
        'https://maven-central.storage-download.googleapis.com/maven2',
}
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


def _cached_file(coordinate, kind):
    """The library's [kind] file (pom, aar, jar) from Gradle's cache, or
    None. Gradle keeps each file in a folder named for its SHA-1, so a
    file whose bytes do not match that name (cut short, altered) is not
    used: what is read here is byte for byte what the repository serves."""
    group, artifact, version = coordinate.split(':')
    folder = CACHE / group / artifact / version
    if not folder.is_dir():
        return None
    for path in sorted(folder.glob(f'*/{artifact}-{version}.{kind}')):
        data = path.read_bytes()
        # Gradle writes the hash without its leading zeros.
        if hashlib.sha1(data).hexdigest().lstrip('0') == path.parent.name.lstrip('0'):
            return data
    return None


def _cached(coordinate):
    """The library's aar or jar from Gradle's cache, or None."""
    for kind in ('aar', 'jar'):
        found = _cached_file(coordinate, kind)
        if found is not None:
            return found
    return None


# How a busy repository is asked again (Maven Central answers 429 when
# one runner asks too often): at most [ATTEMPTS] tries, waiting what its
# Retry-After asks or else twice as long each time, never more than
# [LONGEST_WAIT] at once nor [MOST_WAITED] in all for one file. Past that
# the run fails, naming the file: a notice is never left out unread.
ATTEMPTS = 8
LONGEST_WAIT = 120
MOST_WAITED = 600


class Unreachable(Exception):
    """A file the repository would not give within the bounds above."""


class Failed(Exception):
    """Why the run stops, said on stderr before it exits (a run that
    exits 1 and says nothing cannot be told from a crash; CI locks job on
    ee6040e, at error_prone_annotations)."""


def retry_after(error, now):
    """The seconds an HTTP error's Retry-After asks to wait (a number of
    seconds or an HTTP date), or None when it asks nothing readable."""
    value = error.headers.get('Retry-After') if error.headers else None
    if value is None:
        return None
    value = value.strip()
    if value.isdigit():
        return int(value)
    try:
        when = email.utils.parsedate_to_datetime(value)
    except (TypeError, ValueError):
        return None
    if when is None:
        return None
    return max(0, when.timestamp() - now())


def _get(url, urlopen=None, sleep=None, now=None):
    """The file at [url]; None for none there (404). Asked again, within
    the bounds above, when the repository is busy (429, 5xx) or the
    connection fails; [Unreachable] past them. Any other answer (403, ...)
    fails at once. A test gives [urlopen], [sleep] and [now]."""
    urlopen = urlopen or urllib.request.urlopen
    sleep = sleep or time.sleep
    now = now or time.time
    waited = 0
    for attempt in range(ATTEMPTS):
        try:
            with urlopen(url, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if e.code != 429 and e.code < 500:
                raise
            why = f'HTTP {e.code}'
            asked = retry_after(e, now)
        except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
            # http.client's errors (a body cut short, IncompleteRead) are
            # a connection that failed too, though not an OSError.
            why = f'{type(e).__name__}: {e}'
            asked = None
        if attempt == ATTEMPTS - 1:
            break
        wait = min(LONGEST_WAIT, max(asked or 0, 2 ** (attempt + 1)))
        if waited + wait > MOST_WAITED:
            break
        print(f'{url}: {why}; asking again in {wait:.0f} s', file=sys.stderr, flush=True)
        sleep(wait)
        waited += wait
    raise Unreachable(f'{url}: {why} after {attempt + 1} tries and {waited:.0f} s of waiting')


def packaging(pom):
    """What a POM says its artifact is packaged as: `jar` when it does not
    say (Maven's default); `pom` for a bill of materials or a Kotlin
    Multiplatform root."""
    text = pom.decode('utf-8', 'replace')
    start = text.find('<packaging>')
    if start < 0:
        return 'jar'
    end = text.find('</packaging>', start)
    return text[start + len('<packaging>'):end].strip() or 'jar'


def _ask(get, url):
    """[get] of [url]; when it is Maven Central's and Central stays busy
    past [_get]'s bounds, the same path on its Google-hosted mirror
    (MIRRORS). Only a file the mirror has is taken from it: when it has
    none, or is unreachable too, Central's failure stands, so a file is
    never taken as missing because the mirror lags."""
    try:
        return get(url)
    except Unreachable as busy:
        for repository, mirror in MIRRORS.items():
            if url.startswith(repository + '/'):
                print(f'{busy}; asking {mirror}', file=sys.stderr, flush=True)
                try:
                    found = get(mirror + url[len(repository):])
                except Unreachable as e:
                    raise Unreachable(f'{busy}; the mirror too: {e}') from e
                if found is not None:
                    return found
        raise


def fetch(coordinate, get=None):
    """The library's aar or jar; None for one that has none (a Kotlin
    Multiplatform root, whose platform library is locked on its own, or a
    bill of materials). The POM is read first and only the archive it
    names is asked for: asking for files that are not there is what Maven
    Central answers with 429 (CI locks job, 2026-12-10). The archive and
    the POM are read from Gradle's cache when they are there (the locks
    job has just resolved every POM into it): Maven Central answered 429
    for kotlinx-coroutines-bom-1.8.0.pom three times in two days."""
    get = get or _get
    cached = _cached(coordinate)
    if cached is not None:
        return cached
    group, artifact, version = coordinate.split(':')
    path = f"{group.replace('.', '/')}/{artifact}/{version}/{artifact}-{version}"
    # From the cache, the POM names no repository: the archive is asked
    # of each in turn. From the network, of the one that gave the POM.
    pom = _cached_file(coordinate, 'pom')
    repositories = REPOSITORIES
    if pom is None:
        for repository in REPOSITORIES:
            pom = _ask(get, f'{repository}/{path}.pom')
            if pom is not None:
                repositories = (repository,)
                break
        else:
            raise Failed(
                f"{coordinate}: no pom in Gradle's cache nor on {', '.join(REPOSITORIES)}"
            )
    kind = packaging(pom)
    if kind == 'pom':
        return None
    kinds = ('aar', 'jar') if kind == 'aar' else ('jar', 'aar')
    for repository in repositories:
        for k in kinds:
            archive = _ask(get, f'{repository}/{path}.{k}')
            if archive is not None:
                return archive
    return None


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


def library_notices(coordinate, fetch_archive=None):
    """The NOTICE texts of [coordinate], its archive fetched and read.
    A fetch that fails other than as [_get] answers (a busy repository,
    a refusal, a file not there) is tried once more: an archive cut short
    in transit is not a zip. One retry only, and only for this network
    fetch; failing again, the run stops, saying both reasons."""
    fetch_archive = fetch_archive or fetch

    def once():
        archive = fetch_archive(coordinate)
        return notices(archive) if archive is not None else []

    try:
        return once()
    except (Unreachable, Failed, urllib.error.HTTPError):
        raise
    except Exception as e:
        first = f'{type(e).__name__}: {e}'
    print(f'{coordinate}: {first}; fetching it once more', file=sys.stderr, flush=True)
    try:
        return once()
    except (Unreachable, Failed, urllib.error.HTTPError):
        raise
    except Exception as e:
        raise Failed(
            f'{coordinate}: {type(e).__name__}: {e} after one retry '
            f'(the first try: {first})'
        ) from e


def main():
    checked = release_libraries(LOCKFILE)
    texts = {}
    for coordinate in checked:
        found = library_notices(coordinate)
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


def fail(reason):
    """Says [reason] on stderr and exits 1: no failure exits silently."""
    print(f'notice_files.py: {reason}; notice-files.json is not written',
          file=sys.stderr, flush=True)
    sys.exit(1)


def run(entry=None):
    """Runs [entry] ([main]); any failure is said on stderr, its reason
    and, for one not foreseen, its traceback, then exits 1."""
    try:
        (entry or main)()
    except (Unreachable, Failed) as e:
        fail(str(e))
    except urllib.error.HTTPError as e:
        fail(f'{e.url}: HTTP {e.code} {e.reason}, not asked again')
    except Exception as e:
        traceback.print_exc()
        fail(f'{type(e).__name__}: {e}')


if __name__ == '__main__':
    run()
