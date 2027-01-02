#!/usr/bin/env python3
"""Tests of the watch over the versions no bot moves, offline:

    python3 tooling/ci/test_pinned_versions.py
"""

import datetime
import json
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pinned_versions as p  # noqa: E402

TODAY = datetime.date(2027, 1, 4)


def flutter(*releases):
    return json.dumps({'releases': [
        {'channel': channel, 'version': version, 'release_date': f'{day}T22:22:01.5Z'}
        for channel, version, day in releases
    ]})


def pub(*versions):
    return json.dumps({'versions': [
        {'version': version, 'published': f'{day}T11:38:37.2Z', 'retracted': retracted}
        for version, day, retracted in versions
    ]})


class ReadTest(unittest.TestCase):
    def test_the_repository_names_both_pins(self):
        pinned = p.pinned(p.ROOT)
        self.assertEqual(set(pinned), {'Flutter', 'sqlite3'})
        for version in pinned.values():
            self.assertRegex(version, r'^\d+\.\d+\.\d+$')

    def test_only_stable_flutter_releases_count(self):
        self.assertEqual(p.flutter_releases(flutter(
            ('beta', '3.51.0', '2026-11-01'),
            ('stable', '3.50.0', '2026-11-11'),
            ('stable', 'v1.12.13+hotfix.9', '2026-11-12'),
        )), [('3.50.0', datetime.date(2026, 11, 11))])

    def test_a_retracted_or_early_package_version_does_not_count(self):
        self.assertEqual(p.pub_releases(pub(
            ('3.9.0', '2026-11-05', None),
            ('3.9.1', '2026-11-08', True),
            ('4.0.0-dev.1', '2026-11-09', None),
        )), [('3.9.0', datetime.date(2026, 11, 5))])


class BehindTest(unittest.TestCase):
    releases = [
        ('3.47.5', datetime.date(2026, 9, 18)),
        ('3.50.1', datetime.date(2026, 11, 20)),
        ('3.50.10', datetime.date(2026, 12, 1)),
        ('3.50.9', datetime.date(2026, 12, 21)),
    ]

    def test_behind_a_version_out_for_thirty_days(self):
        self.assertEqual(
            p.behind('3.47.5', self.releases, TODAY),
            {'settled': '3.50.10', 'newest': '3.50.10', 'since': '2026-11-20'},
        )

    def test_not_behind_one_that_is_still_new(self):
        new = [('3.47.5', datetime.date(2026, 9, 18)), ('3.50.0', datetime.date(2026, 12, 20))]
        self.assertIsNone(p.behind('3.47.5', new, TODAY))

    def test_not_behind_an_older_line_still_being_mended(self):
        mended = [('3.47.9', datetime.date(2026, 11, 1)), ('3.50.1', datetime.date(2026, 11, 20))]
        self.assertIsNone(p.behind('3.50.1', mended, TODAY))

    def test_a_list_without_the_version_pinned_is_not_believed(self):
        with self.assertRaises(ValueError):
            p.behind('3.46.0', self.releases, TODAY)


class FakeGh:
    def __init__(self, issues=()):
        self.issues = list(issues)
        self.sent = []

    def __call__(self, method, path, fields=None):
        if method == 'GET':
            return self.issues
        self.sent.append((method, path, fields))
        return {'number': 101}


REPORT = {'Flutter': {'pinned': '3.47.5', 'settled': '3.50.1', 'newest': '3.50.4', 'since': '2026-11-11'}}


def issue(number, state, body, title=p.TITLE, **more):
    return {'number': number, 'state': state, 'title': title, 'body': body, **more}


class IssueTest(unittest.TestCase):
    def tell(self, report, *issues):
        gh = FakeGh(issues)
        p.tell(p.TITLE, p.lines(report), p.body(report), gh)
        return gh.sent

    def test_behind_with_no_issue_opens_one_that_says_what_and_where(self):
        (method, path, fields), = self.tell(REPORT, issue(3, 'open', '', title='Else'))
        self.assertEqual((method, path, fields['title']), ('POST', 'issues', p.TITLE))
        for word in ('3.47.5', '3.50.4', '2026-11-11', 'docs/development.md'):
            self.assertIn(word, fields['body'])

    def test_an_open_issue_is_brought_up_to_date_without_a_comment(self):
        sent = self.tell(REPORT, issue(7, 'open', 'old'))
        self.assertEqual([(m, path) for m, path, _ in sent], [('PATCH', 'issues/7')])
        self.assertIn('3.50.4', sent[0][2]['body'])
        self.assertEqual(self.tell(REPORT, issue(7, 'open', sent[0][2]['body'])), [])

    def test_one_closed_by_hand_stays_closed_until_a_newer_line_comes(self):
        both = {**REPORT, 'sqlite3': {'pinned': '3.8.0', 'settled': '3.9.5', 'newest': '3.9.5', 'since': '2026-11-05'}}
        (_, _, told), = self.tell(both)
        closed = issue(7, 'closed', told['body'])
        self.assertEqual(self.tell(both, closed), [])
        # Nor for one of the two once the other is moved.
        self.assertEqual(self.tell(REPORT, closed), [])
        fix = {'Flutter': {**REPORT['Flutter'], 'settled': '3.50.4'}}
        self.assertEqual(self.tell(fix, closed), [])
        newer = {'Flutter': {**REPORT['Flutter'], 'settled': '3.53.1', 'newest': '3.53.2'}}
        self.assertEqual([path for _, path, _ in self.tell(newer, closed)], ['issues'])

    def test_nothing_behind_closes_the_open_issue(self):
        sent = self.tell({}, issue(7, 'open', 'old'))
        self.assertEqual(sent, [('PATCH', 'issues/7', {'state': 'closed'})])
        self.assertEqual(self.tell({}), [])

    def test_a_pull_request_of_the_same_title_is_not_the_issue(self):
        sent = self.tell(REPORT, issue(7, 'open', '', pull_request={'url': 'x'}))
        self.assertEqual([path for _, path, _ in sent], ['issues'])


if __name__ == '__main__':
    unittest.main()
