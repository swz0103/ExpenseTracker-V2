#!/usr/bin/env python3
"""Tests of the watch over the libraries sqlite3 brings, offline:

    python3 tooling/ci/test_native_advisories.py
"""

import json
import pathlib
import sys
import unittest
import urllib.error

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import native_advisories as n  # noqa: E402


def openssl(**affected):
    """A page as OpenSSL's: the ranges of each weakness, by its number."""
    return '<h1>Vulnerabilities</h1>' + ''.join(
        f'<a href="#CVE-2026-{cve[1:]}"><h3 id="CVE-2026-{cve[1:]}">CVE-2026-{cve[1:]}</h3></a>'
        '<div><span class="font-semibold">Affected</span></div><div><ul>\n'
        + ''.join(f'  <li>{words} </li>\n' for words in ranges)
        + '</ul></div><div><span>References</span></div><ul><li>4.0.3 git commit</li></ul>'
        for cve, ranges in affected.items())


def sqlite(*rows):
    """A page as SQLite's: each row's numbers and where they are fixed."""
    return '<table><tr><th>CVE Number</th><th>Fix</th></tr>' + ''.join(
        "<tr><td valign='top'>"
        + '<br>'.join(f"<a id='CVE-2026-{cve}'></a>\n<a href='x'>CVE-2026-{cve}</a>" for cve in cves)
        + f"</td>\n<td valign='top'>{fix}</td>\n<td valign='top'>As in 3.1.0</td></tr>"
        for cves, fix in rows) + '</table>'


def sqlcipher(*cves, **more):
    return json.dumps({'totalResults': len(cves), 'vulnerabilities': [
        {'cve': {'id': f'CVE-2026-{number}', 'configurations': [{'nodes': [{'cpeMatch': [
            {'vulnerable': True, 'criteria': f'cpe:2.3:a:zetetic:sqlcipher:{only}:*:*:*:*:*:*:*', **span},
        ]}]}]}} for number, only, span in cves], **more})


class VersionTest(unittest.TestCase):
    def test_versions_are_compared_as_numbers_then_letters(self):
        versions = ['0.9.8', '1.1.1', '1.1.1b', '1.1.1z', '1.1.1za', '3.6', '3.6.1', '4.0.3', '4.0.10']
        self.assertEqual(sorted(versions[::-1], key=n.key), versions)
        with self.assertRaises(ValueError):
            n.key('4.0.0-beta1')


class OpensslTest(unittest.TestCase):
    page = openssl(
        _1001=['from 4.1.0 before 4.1.1', 'from 4.0.0 before 4.0.4', 'from 1.1.1 before 1.1.1zk'],
        _1002=['from 4.0.0 before 4.0.3'],
        _1003=['from 3.5.0 before 3.5.10'],
        _1004=['from 4.0.2 before '],
        _1005=['from 4.0.4 before 4.0.6'],
        _1006=['from fips-1.1.1 before fips-1.1.2', 'from 3.0.0 before'],
    )

    def test_those_of_the_version_in_use_with_where_each_is_fixed(self):
        self.assertEqual(n.openssl(self.page, '4.0.3'), {
            'CVE-2026-1001': '4.0.4', 'CVE-2026-1004': n.NO_FIX})
        self.assertEqual(n.openssl(self.page, '4.1.1'), {})
        self.assertEqual(list(n.openssl(self.page, '3.5.9')), ['CVE-2026-1003'])

    def test_a_page_that_reads_otherwise_is_not_taken_as_nothing_known(self):
        for page in ('<html>Moved</html>', openssl(_1001=['4.0.0 up to 4.0.5']),
                     self.page.replace('Affected', 'Versions')):
            with self.assertRaises(ValueError):
                n.openssl(page, '4.0.3')


class SqliteTest(unittest.TestCase):
    page = sqlite(
        (['1001', '1002'], '<a href="x">3.54.0</a><br>(2026-10-09)'),
        (['1003'], '<a href="x">3.53.4</a><br>(2026-08-01)'),
        (['1004'], 'Not a bug in the core SQLite library'),
        (['1005'], 'Not fixed yet'),
    )

    def test_every_number_of_a_row_not_fixed_in_the_version_in_use(self):
        self.assertEqual(n.sqlite(self.page, '3.53.4'), {
            'CVE-2026-1001': '3.54.0', 'CVE-2026-1002': '3.54.0', 'CVE-2026-1005': n.NO_FIX})
        self.assertEqual(list(n.sqlite(self.page, '3.55.0')), ['CVE-2026-1005'])

    def test_a_page_that_reads_otherwise_is_not_taken_as_nothing_known(self):
        loose = self.page.replace('</table>', "</table><a id='CVE-2026-1006'></a>")
        for page in ('<html>Moved</html>', loose):
            with self.assertRaises(ValueError):
                n.sqlite(page, '3.53.4')


class SqlcipherTest(unittest.TestCase):
    def test_those_whose_versions_hold_the_one_in_use(self):
        answer = sqlcipher(
            ('1001', '*', {'versionStartIncluding': '4.0', 'versionEndExcluding': '4.4.1'}),
            ('1002', '*', {'versionEndExcluding': '4.20.0'}),
            ('1003', '*', {'versionEndIncluding': '4.19.0'}),
            ('1004', '4.19.0', {}),
            ('1005', '4.18.0', {}),
            ('1006', '*', {'versionStartExcluding': '4.19.0'}),
        )
        self.assertEqual(n.sqlcipher(answer, '4.19.0'), {
            'CVE-2026-1002': '4.20.0', 'CVE-2026-1003': n.NO_FIX, 'CVE-2026-1004': n.NO_FIX})

    def test_an_answer_of_none_or_of_a_part_is_not_believed(self):
        for answer in (sqlcipher(), sqlcipher(('1001', '*', {}), totalResults=2)):
            with self.assertRaises(ValueError):
                n.sqlcipher(answer, '4.19.0')


class TellTest(unittest.TestCase):
    libraries = {
        'versions': {'OpenSSL': '4.0.3', 'SQLCipher': '4.19.0', 'SQLite': '3.53.4'},
        'reviewed': [{'on': '2027-01-02', 'why': 'Not used.', 'cves': ['CVE-2026-1001']}],
    }
    pages = {
        'OpenSSL': openssl(_1001=['from 4.0.0 before 4.0.4'], _1002=['from 4.0.0 before 4.0.5']),
        'SQLCipher': sqlcipher(('1003', '*', {'versionEndExcluding': '4.4.1'})),
        'SQLite': sqlite((['1004'], '3.54.0')),
    }

    def test_only_what_none_has_looked_at_is_told(self):
        found = n.unseen(self.libraries, self.pages)
        self.assertEqual(found, {
            'CVE-2026-1002': ('OpenSSL', '4.0.3', '4.0.5'),
            'CVE-2026-1004': ('SQLite', '3.53.4', '3.54.0')})
        text = n.body(found)
        self.assertIn('| OpenSSL | 4.0.3 | 4.0.5 |', text)
        self.assertIn('docs/development.md', text)
        self.assertNotIn('CVE-2026-1001', text)

    def test_what_was_looked_at_says_when_and_why(self):
        kept = json.loads(n.LIBRARIES.read_text(encoding='utf-8'))
        self.assertEqual(set(kept['versions']), {'OpenSSL', 'SQLCipher', 'SQLite'})
        for version in kept['versions'].values():
            n.key(version)
        listed = [cve for why in kept['reviewed'] for cve in why['cves']]
        self.assertEqual(len(listed), len(set(listed)))
        for why in kept['reviewed']:
            self.assertRegex(why['on'], r'^\d{4}-\d{2}-\d{2}$')
            self.assertGreater(len(why['why']), 30)
            for cve in why['cves']:
                self.assertRegex(cve, r'^CVE-\d{4}-\d+$')


class ReadTest(unittest.TestCase):
    def test_a_list_not_had_is_asked_for_again_then_fails_the_run(self):
        answers = [urllib.error.URLError('down'), TimeoutError(), 'page']
        waited = []

        def once(_):
            answer = answers.pop(0)
            if isinstance(answer, Exception):
                raise answer
            return answer

        before = n.pinned_versions.read
        n.pinned_versions.read = once
        try:
            self.assertEqual(n.read('x', waited.append), 'page')
            self.assertEqual(waited, [10, 30])
            answers.extend([TimeoutError()] * 3)
            with self.assertRaises(TimeoutError):
                n.read('x', waited.append)
        finally:
            n.pinned_versions.read = before


if __name__ == '__main__':
    unittest.main()
