#!/usr/bin/env python3
"""Tests of the action pin check, offline:

    python3 tooling/ci/test_verify_action_pins.py
"""

import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import verify_action_pins as v  # noqa: E402

A = 'a' * 40
B = 'b' * 40
TAG_OBJECT = 'c' * 40

WORKFLOW = f'''\
    steps:
      - uses: actions/checkout@{A}
      # Kept for later; v7.0.2.
      - uses: actions/upload-artifact@{B}
      - uses: actions/cache@{A} # v6.1.0
      - uses: google/osv-scanner-action/osv-scanner-action@{B}
      - uses: ./.github/actions/local
      - uses: actions/setup-node@v4
'''

LS_REMOTE = f'''\
{A}\trefs/tags/v4.2.2
{TAG_OBJECT}\trefs/tags/v7.0.2
{B}\trefs/tags/v7.0.2^{{}}
'''


class PinsTest(unittest.TestCase):
    def test_pins_and_the_versions_named_beside_them(self):
        self.assertEqual(v.pins(WORKFLOW), [
            (2, 'actions/checkout', A, None),
            (4, 'actions/upload-artifact', B, 'v7.0.2'),
            (5, 'actions/cache', A, 'v6.1.0'),
            (6, 'google/osv-scanner-action', B, None),
        ])

    def test_an_annotated_tag_is_read_by_its_commit(self):
        tags = v.tags_by_commit(LS_REMOTE)
        self.assertEqual(tags[A], {'v4.2.2'})
        self.assertEqual(tags[B], {'v7.0.2'})

    def test_a_pin_that_is_no_tag_or_not_its_version_is_found(self):
        tags = {'o/r': v.tags_by_commit(LS_REMOTE)}
        self.assertEqual(v.problems_of([
            ('w.yml', 1, 'o/r', A, None),
            ('w.yml', 2, 'o/r', B, 'v7.0.2'),
            ('w.yml', 3, 'o/r', A, 'v7.0.2'),
            ('w.yml', 4, 'o/r', 'd' * 40, None),
            ('w.yml', 5, 'o/gone', A, None),
        ], tags), [
            'w.yml:3: o/r@aaaaaaaaaaaa is v4.2.2, not the v7.0.2 named beside it',
            'w.yml:4: o/r@dddddddddddd is no release tag of o/r',
            'w.yml:5: o/gone@aaaaaaaaaaaa is no release tag of o/gone',
        ])


if __name__ == '__main__':
    unittest.main()
