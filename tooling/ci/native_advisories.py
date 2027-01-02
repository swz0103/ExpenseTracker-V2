#!/usr/bin/env python3
"""Tells, as an issue, of a weakness published in a library of the sqlite3
package:

    python3 tooling/ci/native_advisories.py [--tell]

The package brings SQLite, SQLCipher and OpenSSL built, so they are in no
lockfile and the vulnerability scan sees none of them. native_libraries.json
beside this holds the version of each in use (held to the libraries
themselves by infrastructure/storage's tests) and the weaknesses looked at
already, each with why it does not reach this app.

Asked of each library is what its own makers publish: OpenSSL's and
SQLite's lists. SQLCipher's keep none, so the national database is asked,
which has named it well so far; for the other two it is late or silent.
Only public addresses are read, the version in use is told to none.

Any other weakness of a version in use is told of in one issue, kept up to
date by pinned_versions.tell. A list that cannot be had, or no longer
reads as it did, fails the run: nothing found must mean nothing there.

Runs weekly in supply-chain.yml with GITHUB_TOKEN (issues: write).
Standard library and `gh` only.
"""

import argparse
import html
import json
import pathlib
import re
import sys
import time
import urllib.error

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pinned_versions  # noqa: E402

LIBRARIES = pathlib.Path(__file__).resolve().parent / 'native_libraries.json'
TITLE = 'A weakness is known in a library sqlite3 brings'

_OPENSSL = 'https://openssl-library.org/news/vulnerabilities/'
_SQLITE = 'https://www.sqlite.org/cves.html'
_SQLCIPHER = ('https://services.nvd.nist.gov/rest/json/cves/2.0'
              '?virtualMatchString=cpe:2.3:a:zetetic:sqlcipher')

_CVE = r'CVE-\d{4}-\d+'
# What a weakness no version mends yet is said to be fixed in.
NO_FIX = 'none yet'


def key(version):
    """[version] to compare by: 4.0.3, or 1.1.1zk, whose letters go on
    after z."""
    found = re.fullmatch(r'(\d+)\.(\d+)(?:\.(\d+))?([a-z]*)', version)
    if not found:
        raise ValueError(f'{version!r} is no version')
    letters = found[4]
    return (*(int(n or 0) for n in found.groups()[:3]), len(letters), letters)


def _words(markup):
    return ' '.join(html.unescape(re.sub(r'<[^>]*>', ' ', markup)).split())


def openssl(page, version):
    """The weaknesses of OpenSSL [version] on its makers' page of all: the
    version each is fixed in, by its CVE number."""
    parts = re.split(rf'<h\d[^>]* id="({_CVE})"[^>]*>', page)
    if len(parts) < 3:
        raise ValueError('OpenSSL\'s page lists no weakness: not the page expected')
    line = '.'.join(version.split('.')[:2])
    found = {}
    for cve, part in zip(parts[1::2], parts[2::2]):
        affected = re.search(r'>Affected</span>(.*?)</ul>', part, re.S)
        if not affected:
            raise ValueError(f'{cve} names no version affected')
        for item in re.findall(r'<li>(.*?)</li>', affected[1], re.S):
            words = _words(item)
            span = re.fullmatch(r'from (\d[\w.]*) before ?(\d[\w.]*)?', words)
            # Each line has a range of its own: one of another line, such as
            # the few old ones written otherwise, is not this version's.
            if not re.search(rf'(?<![\w.]){re.escape(line)}(?![\d])', words):
                continue
            if not span:
                raise ValueError(f'{cve}: {words!r} does not read as versions')
            if key(span[1]) <= key(version) and (not span[2] or key(version) < key(span[2])):
                found[cve] = span[2] or NO_FIX
    return found


def sqlite(page, version):
    """The same of SQLite's page, whose rows name one or more and where
    they are fixed, or say they are no bug of SQLite's."""
    rows = [(re.findall(rf"<a id='({_CVE})'", cells[0]), _words(cells[1]))
            for row in page.split('<tr>')[1:]
            if len(cells := row.split('</td>')) > 2]
    if not rows or sum(len(cves) for cves, _ in rows) != len(re.findall(r"<a id='CVE-", page)):
        raise ValueError('SQLite\'s page does not read as a list of weaknesses')
    found = {}
    for cves, words in rows:
        if words.startswith('Not a bug'):
            continue
        fixed = re.match(r'\d+\.\d+(?:\.\d+)?\b', words)
        if not fixed or key(version) < key(fixed[0]):
            found.update(dict.fromkeys(cves, fixed[0] if fixed else NO_FIX))
    return found


def sqlcipher(text, version):
    """The same of the national database's answer on SQLCipher."""
    answer = json.loads(text)
    listed = answer['vulnerabilities']
    if not listed or len(listed) != answer['totalResults']:
        raise ValueError('The answer on SQLCipher is not whole: it has had weaknesses')
    found = {}
    for cve in (item['cve'] for item in listed):
        spans = [match for part in cve.get('configurations', [])
                 for node in part['nodes'] for match in node['cpeMatch']
                 if match['vulnerable'] and ':zetetic:sqlcipher:' in match['criteria']]
        for span in spans:
            only = span['criteria'].split(':')[5]
            if only not in ('*', '-') and key(only) != key(version):
                continue
            if (key(span.get('versionStartIncluding', '0.0')) <= key(version)
                    and key(span.get('versionStartExcluding', '0.0')) < key(version)
                    and key(version) < key(span.get('versionEndExcluding', '9999.0'))
                    and key(version) <= key(span.get('versionEndIncluding', '9999.0'))):
                found[cve['id']] = span.get('versionEndExcluding', NO_FIX)
    return found


def unseen(libraries, pages):
    """What none has looked at yet: the library, its version and where it
    is fixed, by CVE number. [pages] is what was read on each library."""
    readers = {'OpenSSL': openssl, 'SQLCipher': sqlcipher, 'SQLite': sqlite}
    seen = {cve for why in libraries['reviewed'] for cve in why['cves']}
    return {
        cve: (name, version, fixed)
        for name, version in libraries['versions'].items()
        for cve, fixed in readers[name](pages[name], version).items()
        if cve not in seen
    }


def body(found):
    rows = [f'| [{cve}](https://www.cve.org/CVERecord?id={cve}) | {name} | {version} | {fixed} |'
            for cve, (name, version, fixed) in sorted(found.items())]
    return '\n'.join([
        'Published in the libraries the sqlite3 package brings, and not looked at yet.',
        '',
        '| | library | in use | fixed in |',
        '| --- | --- | --- | --- |',
        *rows,
        '',
        'What to do with each: docs/development.md, 套件升級. One that does '
        'not reach the app goes into tooling/ci/native_libraries.json with '
        'why; this closes by itself once none is left.',
    ])


def read(url, pause=time.sleep):
    """[url]'s text, asked for three times before it is given up."""
    for wait in (10, 30, None):
        try:
            return pinned_versions.read(url)
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if wait is None:
                raise
            pause(wait)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--tell', action='store_true', help='keep the issue up to date')
    options = parser.parse_args()
    libraries = json.loads(LIBRARIES.read_text(encoding='utf-8'))
    found = unseen(libraries, {
        'OpenSSL': read(_OPENSSL),
        'SQLCipher': read(_SQLCIPHER),
        'SQLite': read(_SQLITE),
    })
    print(body(found) if found else 'Every weakness known of the libraries in use was looked at.')
    if options.tell:
        pinned_versions.tell(TITLE, set(found), body(found), pinned_versions.gh)


if __name__ == '__main__':
    sys.exit(main())
