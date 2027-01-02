#!/usr/bin/env python3
"""Tells, as an issue, when a version no bot moves has fallen behind:

    python3 tooling/ci/pinned_versions.py [--tell]

Two versions are moved by hand alone: the Flutter SDK (the workflows'
`flutter-version`, which Dependabot does not read) and the sqlite3
package, which brings SQLite, SQLCipher and OpenSSL (.github/dependabot.yml
says why it is held). The vulnerability scan reads neither, so a fix in
one shows only as a newer version; what is published of the libraries
sqlite3 brings is asked for beside it (native_advisories.py).

A version counts once it has been out for [SETTLED] days, so the first
fixes of a new line are in. One issue, [TITLE], is kept up to date; closed
by hand ("not now"), it stays closed until a newer line (3.50 after 3.47)
settles. Without --tell it only prints.

Runs weekly in supply-chain.yml with GITHUB_TOKEN (issues: write). A list
that cannot be read fails the run. Standard library and `gh` only.
"""

import argparse
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
TITLE = 'A version moved by hand has a newer one'
SETTLED = datetime.timedelta(days=30)

_FLUTTER = 'https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json'
_SQLITE3 = 'https://pub.dev/api/packages/sqlite3'
_PLAIN = re.compile(r'\d+\.\d+\.\d+')


def pinned(root):
    """The version of each in use, by name."""
    workflow = (root / '.github/workflows/android.yml').read_text(encoding='utf-8')
    lock = (root / 'apps/expense_tracker/pubspec.lock').read_text(encoding='utf-8')
    return {
        'Flutter': re.search(r"flutter-version: '([\d.]+)'", workflow)[1],
        'sqlite3': re.search(r'^  sqlite3:\n(?:    .*\n)*?    version: "([\d.]+)"', lock, re.M)[1],
    }


def _day(text):
    return datetime.date.fromisoformat(text[:10])


def flutter_releases(text):
    """(version, day) of each stable release in Flutter's own list."""
    return [(r['version'], _day(r['release_date'])) for r in json.loads(text)['releases']
            if r['channel'] == 'stable' and _PLAIN.fullmatch(r['version'])]


def pub_releases(text):
    """(version, day) of each version of a package, those taken back and
    those before a release left out."""
    return [(v['version'], _day(v['published'])) for v in json.loads(text)['versions']
            if not v.get('retracted') and _PLAIN.fullmatch(v['version'])]


def _key(version):
    return [int(part) for part in version.split('.')]


def behind(version, releases, today):
    """What [version] is behind, or None: the newest version out for
    [SETTLED] days, the newest of all, and since when there is a newer one
    (the first still listed)."""
    if version not in [v for v, _ in releases]:
        raise ValueError(f'{version} is not in the list read: not the list expected')
    newer = [(v, day) for v, day in releases if _key(v) > _key(version)]
    settled = [v for v, day in newer if day <= today - SETTLED]
    if not settled:
        return None
    return {
        'settled': max(settled, key=_key),
        'newest': max((v for v, _ in newer), key=_key),
        'since': min(day for _, day in newer).isoformat(),
    }


def lines(report):
    """The line of each version [report] tells of, such as Flutter 3.50."""
    return {f"{name} {r['settled'].rsplit('.', 1)[0]}" for name, r in report.items()}


def body(report):
    rows = [f"| {name} | {r['pinned']} | {r['newest']} | {r['since']} |" for name, r in sorted(report.items())]
    return '\n'.join([
        'No bot moves these, and no vulnerability scan reads them.',
        '',
        '| | in use | newest | a newer one since |',
        '| --- | --- | --- | --- |',
        *rows,
        '',
        'What to read and how to move each: docs/development.md, 套件升級. '
        'To leave it for now, write why and close this; it opens again when '
        'the next line (the middle number) has been out for 30 days.',
    ])


_TOLD = re.compile(r'<!-- told of: (.*?) -->')


def tell(title, told, text, gh):
    """Opens, updates or closes the one issue [title], by [gh](method,
    path, fields): [text] on what [told] names, closed when that is
    nothing. What it told of is kept in it, so one closed by hand is opened
    again only for something none has told of."""
    ours = [i for i in gh('GET', 'issues?state=all&per_page=100')
            if i['title'] == title and 'pull_request' not in i]
    open_now = next((i for i in ours if i['state'] == 'open'), None)
    if not told:
        if open_now:
            gh('PATCH', f"issues/{open_now['number']}", {'state': 'closed'})
        return
    text = f"{text}\n\n<!-- told of: {', '.join(sorted(told))} -->"
    before = {name for i in ours for found in _TOLD.findall(i['body'] or '') for name in found.split(', ')}
    if open_now:
        if (open_now['body'] or '').strip() != text.strip():
            gh('PATCH', f"issues/{open_now['number']}", {'body': text})
    elif told - before:
        gh('POST', 'issues', {'title': title, 'body': text})


def gh(method, path, fields=None):
    """The repository's [path] through `gh api`, decoded."""
    command = ['gh', 'api', '-X', method, f"repos/{os.environ['GITHUB_REPOSITORY']}/{path}"]
    if method == 'GET':
        command += ['--paginate', '--slurp']
    for name, value in (fields or {}).items():
        command += ['-f', f'{name}={value}']
    answer = json.loads(subprocess.run(command, check=True, capture_output=True, text=True).stdout)
    return [item for page in answer for item in page] if method == 'GET' else answer


def read(url):
    with urllib.request.urlopen(url, timeout=60) as answer:
        return answer.read().decode('utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--tell', action='store_true', help='keep the issue up to date')
    options = parser.parse_args()
    releases = {
        'Flutter': flutter_releases(read(_FLUTTER)),
        'sqlite3': pub_releases(read(_SQLITE3)),
    }
    today = datetime.datetime.now(datetime.timezone.utc).date()
    report = {}
    for name, version in pinned(ROOT).items():
        if found := behind(version, releases[name], today):
            report[name] = {'pinned': version, **found}
    print(body(report) if report else 'Every version moved by hand is up to date.')
    if options.tell:
        tell(TITLE, lines(report), body(report), gh)


if __name__ == '__main__':
    sys.exit(main())
