#!/usr/bin/env python3
"""Fetch package:sqlite3's prebuilt libraries with retries, verify them, and
pre-warm the build hook's own download directory with them.

Why: CI runners have been getting truncated downloads of the release assets,
and the hook (sqlite3 hook/build.dart) downloads each file once, with no
retry, then fails on the hash check. This script does the same download with
retries and backoff, checks every file against the sha256 the package itself
ships (lib/src/hook/asset_hashes.dart, read here at run time, never copied),
and only then places it where the hook looks first:

    <package>/.dart_tool/hooks_runner/shared/sqlite3/build/download-<hash[:8]>/lib<type>.so

(the directory doc/hook.md names; see downloadIntoOutputDirectoryShared in
lib/src/hook/compile/description.dart). The hook re-hashes that file itself
and uses it only if it matches; otherwise it downloads and checks as usual.
Nothing here skips, relaxes or overrides the hook's check: the pubspec's
user_defines are left alone.

sqlite3 3.8.0 has no supported user-define for a local directory of
binaries: `url_pattern` takes an HTTP URL only, and `directory` belongs to
the package's internal `test-*` sources. Hence the pre-warm.

Usage:
    prefetch.py --print-version --project apps/expense_tracker
    prefetch.py --cache-dir DIR --targets android-arm64,linux-x64 \
        --project apps/expense_tracker [--project infrastructure/vault ...]

Standard library only. Exit status is non-zero if any file cannot be
fetched with the expected hash.
"""

import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import sys
import time
import urllib.request

DEFAULT_URL = ('https://github.com/simolus3/sqlite3.dart/releases/download/'
               '$RELEASE_TAG/$FILENAME')
ATTEMPTS = 6


def log(message):
    print(message, flush=True)


def locked_version(project):
    lock = (project / 'pubspec.lock').read_text(encoding='utf-8')
    match = re.search(r'^  sqlite3:\n(?:    .*\n|      .*\n)*?    version: "([^"]+)"',
                      lock, re.MULTILINE)
    if not match:
        sys.exit(f'{project}/pubspec.lock does not lock package:sqlite3')
    return match.group(1)


def package_root(project, version):
    """The sqlite3 package pub resolved for the project."""
    config = project / '.dart_tool' / 'package_config.json'
    if config.exists():
        for package in json.loads(config.read_text(encoding='utf-8'))['packages']:
            if package['name'] == 'sqlite3':
                uri = package['rootUri']
                if uri.startswith('file://'):
                    return pathlib.Path(urllib.request.url2pathname(uri[len('file://'):]))
                return (config.parent / uri).resolve()
    cache = pathlib.Path(os.environ.get('PUB_CACHE', pathlib.Path.home() / '.pub-cache'))
    root = cache / 'hosted' / 'pub.dev' / f'sqlite3-{version}'
    if not root.exists():
        sys.exit(f'package:sqlite3 {version} not found for {project}: run pub get first')
    return root


def expected_hashes(root):
    """releaseTag and assetNameToSha256Hash, read from the package itself."""
    source = (root / 'lib' / 'src' / 'hook' / 'asset_hashes.dart').read_text(encoding='utf-8')
    tag = re.search(r"releaseTag\s*=\s*'([^']+)'", source)
    hashes = dict(re.findall(r"'([^']+)':\s*'([0-9a-f]{64})'", source))
    if not tag or not hashes:
        sys.exit(f'Could not read the asset hashes in {root}')
    return tag.group(1), hashes


def library_type(project):
    """hooks: user_defines: sqlite3: source: of the project's pubspec."""
    pubspec = (project / 'pubspec.yaml').read_text(encoding='utf-8')
    match = re.search(r'^hooks:\n  user_defines:\n    sqlite3:\n(?:      .*\n)*?      source:\s*(\w+)',
                      pubspec, re.MULTILINE)
    source = match.group(1) if match else 'sqlite3'
    if source not in ('sqlite3', 'sqlite3mc', 'sqlcipher'):
        return None  # Not a prebuilt download: nothing to pre-warm.
    return source


def sha256(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as file:
        for chunk in iter(lambda: file.read(1 << 20), b''):
            digest.update(chunk)
    return digest.hexdigest()


def fetch(url, destination, expected):
    """Download url into destination; only a file with the expected hash stays."""
    if destination.exists() and sha256(destination) == expected:
        log(f'  cached   {destination.name} sha256 {expected} OK')
        return
    destination.unlink(missing_ok=True)  # A stale or damaged copy is never kept.
    partial = destination.with_name(destination.name + '.part')
    for attempt in range(1, ATTEMPTS + 1):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': 'ci-sqlite3-prefetch'})
            with urllib.request.urlopen(request, timeout=120) as response, \
                    open(partial, 'wb') as out:
                shutil.copyfileobj(response, out, 1 << 20)
            actual = sha256(partial)
            if actual == expected:
                os.replace(partial, destination)
                log(f'  fetched  {destination.name} sha256 {actual} OK (attempt {attempt})')
                return
            problem = f'sha256 {actual}, expected {expected} ({partial.stat().st_size} bytes)'
        except OSError as error:
            problem = str(error)
        partial.unlink(missing_ok=True)
        log(f'::warning::{destination.name}: attempt {attempt}/{ATTEMPTS} failed: {problem}')
        if attempt < ATTEMPTS:
            time.sleep(min(2 ** attempt, 60))
    sys.exit(f'::error::{destination.name}: no download matched sha256 {expected}')


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--project', action='append', required=True, type=pathlib.Path,
                        help='a package whose pubspec uses package:sqlite3 (repeatable)')
    parser.add_argument('--targets', default='',
                        help='comma-separated <os>-<arch>, e.g. android-arm64,linux-x64')
    parser.add_argument('--cache-dir', type=pathlib.Path,
                        help='where verified files are kept (cached by CI)')
    parser.add_argument('--print-version', action='store_true',
                        help="print the locked sqlite3 version of the first project and exit")
    args = parser.parse_args()

    if args.print_version:
        print(locked_version(args.project[0]))
        return
    if not args.cache_dir or not args.targets:
        parser.error('--cache-dir and --targets are required')

    url_pattern = os.environ.get('SQLITE3_URL_PATTERN', DEFAULT_URL)
    for project in args.project:
        type_ = library_type(project)
        if type_ is None:
            log(f'{project}: sqlite3 is not a prebuilt download, nothing to do')
            continue
        version = locked_version(project)
        tag, hashes = expected_hashes(package_root(project, version))
        store = args.cache_dir / tag
        store.mkdir(parents=True, exist_ok=True)
        shared = project / '.dart_tool' / 'hooks_runner' / 'shared' / 'sqlite3' / 'build'
        log(f'{project}: {tag}, source {type_}')
        for target in filter(None, (t.strip() for t in args.targets.split(','))):
            os_name, arch = target.split('-', 1)
            filename = f'lib{type_}.{arch}.{os_name}.so'
            expected = hashes.get(filename)
            if expected is None:
                sys.exit(f'::error::{tag} has no hash for {filename}')
            verified = store / filename
            fetch(url_pattern.replace('$RELEASE_TAG', tag).replace('$FILENAME', filename),
                  verified, expected)
            # The hook's own location for this file (dirname in assets.dart).
            warm = shared / f'download-{expected[:8]}' / f'lib{type_}.so'
            warm.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(verified, warm)
            if sha256(warm) != expected:
                sys.exit(f'::error::{warm} does not match after copying')
            log(f'  warmed   {warm}')


if __name__ == '__main__':
    main()
