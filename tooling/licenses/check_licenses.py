#!/usr/bin/env python3
"""The license of every Dart package the lockfiles pin, read from the
package itself, held to an allow-list.

    python3 tooling/licenses/check_licenses.py [--root DIR] [--list]

For each package `source: hosted` in a committed pubspec.lock, the
LICENSE (or COPYING) file of that exact version is read from the pub
cache ($PUB_CACHE, else ~/.pub-cache), where `pub get` puts it: no
network, and the text the package ships rather than a registry's guess.
Each text is named by the license it is (MIT, BSD-3-Clause, ...);
`allowed.json` lists the ones the app may ship under GPL-3.0 (its own
license) and the packages whose text is read by hand.

Fails (exit 1) on a license not allowed, a text it cannot name that is
not read by hand, or a package missing from the cache (run `pub get`
first). Packages from the SDK (flutter, sky_engine) and the repository's
own (`source: path`) are not read here: the SDK's notices come with the
engine, and the repository is GPL-3.0.

Standard library only.
"""

import argparse
import json
import os
import pathlib
import re
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ALLOWED = HERE / 'allowed.json'

_ENTRY = re.compile(r'^  ([A-Za-z0-9_]+):\n((?:    .*\n)+)', re.MULTILINE)
_VERSION = re.compile(r'^    version: "([^"]+)"', re.MULTILINE)
_LICENSE_FILE = re.compile(r'^(LICEN[CS]E|COPYING)(\.(md|txt))?$', re.IGNORECASE)


def locked_packages(lock_text):
    """(name, version) of each hosted package of a pubspec.lock."""
    out = set()
    for match in _ENTRY.finditer(lock_text):
        body = match.group(2)
        if 'source: hosted' not in body:
            continue
        version = _VERSION.search(body)
        if version:
            out.add((match.group(1), version.group(1)))
    return out


def _words(text):
    return re.sub(r'\s+', ' ', text).strip().lower()


def name_license(text):
    """The SPDX names of the licenses [text] holds (a file may hold
    several, e.g. a package's own and one it bundles); empty when it
    names none it knows. A GPL family is read before the permissive
    texts, so a copyleft text quoted beside an MIT one is never missed."""
    t = _words(text)
    found = []
    if 'gnu affero general public license' in t:
        found.append('AGPL-3.0')
    if 'gnu lesser general public license' in t or \
            'gnu library general public license' in t:
        found.append('LGPL')
    elif 'gnu general public license' in t:
        if 'version 3' in t:
            found.append('GPL-3.0')
        elif 'version 2' in t:
            found.append('GPL-2.0')
        else:
            found.append('GPL')
    if 'mozilla public license' in t and '2.0' in t:
        found.append('MPL-2.0')
    if 'apache license' in t and 'version 2.0' in t:
        found.append('Apache-2.0')
    if 'permission is hereby granted, free of charge, to any person' in t:
        found.append('MIT')
    if 'redistribution and use in source and binary forms' in t:
        if 'neither the name' in t or 'names of its contributors' in t or \
                'name of the copyright holder' in t:
            found.append('BSD-3-Clause')
        else:
            found.append('BSD-2-Clause')
    if 'permission to use, copy, modify, and/or distribute this software' \
            in t or 'permission to use, copy, modify, and distribute this ' \
            'software for any purpose with or without fee' in t:
        found.append('ISC')
    if 'this software is provided \'as-is\', without any express or implied' \
            in t and 'altered source versions must be plainly marked' in t:
        found.append('Zlib')
    if 'this is free and unencumbered software released into the public ' \
            'domain' in t:
        found.append('Unlicense')
    return found


def license_text(package_dir):
    """The text of the first license file of [package_dir], or None."""
    if not package_dir.is_dir():
        return None
    for path in sorted(package_dir.iterdir()):
        if _LICENSE_FILE.match(path.name):
            return path.read_text(encoding='utf-8', errors='replace')
    return ''


def judge(packages, cache, allowed):
    """(rows, problems): each package with its licenses, and what fails."""
    permitted = set(allowed['licenses'])
    by_hand = allowed.get('read_by_hand', {})
    rows, problems = [], []
    for name, version in sorted(packages):
        key = f'{name} {version}'
        text = license_text(cache / f'{name}-{version}')
        if text is None:
            problems.append(f'{key}: not in the pub cache ({cache}); '
                            'run pub get for its lockfile first')
            continue
        if key in by_hand:
            names = by_hand[key]['licenses']
        elif name in by_hand and by_hand[name].get('any_version'):
            names = by_hand[name]['licenses']
        else:
            names = name_license(text)
        rows.append((key, names))
        if not names:
            problems.append(f'{key}: license text not recognised; read it and '
                            f'list it under read_by_hand in {ALLOWED.name}')
        for n in names:
            if n not in permitted:
                problems.append(f'{key}: {n} is not allowed')
    return rows, problems


def lockfiles(root):
    out = subprocess.run(['git', 'ls-files', '*pubspec.lock'], cwd=root,
                         capture_output=True, text=True, check=True).stdout
    return [root / line for line in out.split()]


def pub_cache():
    return pathlib.Path(os.environ.get(
        'PUB_CACHE', pathlib.Path.home() / '.pub-cache')) / 'hosted' / 'pub.dev'


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--root', type=pathlib.Path, default=ROOT)
    parser.add_argument('--list', action='store_true',
                        help='print every package and its licenses')
    args = parser.parse_args(argv)
    packages = set()
    for lock in lockfiles(args.root):
        packages |= locked_packages(lock.read_text(encoding='utf-8'))
    allowed = json.loads(ALLOWED.read_text(encoding='utf-8'))
    rows, problems = judge(packages, pub_cache(), allowed)
    if args.list:
        for key, names in rows:
            print(f'{key}: {", ".join(names) or "?"}')
    for problem in problems:
        print(f'::error::{problem}')
    if problems:
        return 1
    counts = {}
    for _, names in rows:
        for n in names:
            counts[n] = counts.get(n, 0) + 1
    summary = ', '.join(f'{n} {c}' for n, c in sorted(counts.items()))
    print(f'Licenses: ok ({len(rows)} packages: {summary}).')
    return 0


if __name__ == '__main__':
    sys.exit(main())
