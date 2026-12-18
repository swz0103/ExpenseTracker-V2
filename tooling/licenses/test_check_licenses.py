#!/usr/bin/env python3
"""Tests of the license check, on small pub caches made here:

    python3 tooling/licenses/test_check_licenses.py
"""

import json
import pathlib
import sys
import tempfile
import textwrap
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import check_licenses  # noqa: E402

MIT = textwrap.dedent('''\
    Copyright (c) 2020 Someone

    Permission is hereby granted, free of charge, to any person obtaining a
    copy of this software ...
''')
BSD3 = textwrap.dedent('''\
    Redistribution and use in source and binary forms, with or without
    modification, are permitted provided that ...
      * Neither the name of Google Inc. nor the names of its
        contributors may be used ...
''')
GPL2 = 'GNU GENERAL PUBLIC LICENSE\n   Version 2, June 1991\n'
AGPL = 'GNU AFFERO GENERAL PUBLIC LICENSE\n   Version 3, 19 November 2007\n'
APACHE = 'Apache License\n   Version 2.0, January 2004\n'

LOCK = textwrap.dedent('''\
    packages:
      args:
        dependency: transitive
        description:
          name: args
          url: "https://pub.dev"
        source: hosted
        version: "2.7.0"
      core:
        dependency: "direct main"
        description:
          path: "../core"
          relative: true
        source: path
        version: "0.0.1"
      flutter:
        dependency: "direct main"
        description: flutter
        source: sdk
        version: "0.0.0"
    sdks:
      dart: ">=3.0.0"
''')


class NamingTest(unittest.TestCase):
    def test_the_permissive_texts(self):
        self.assertEqual(check_licenses.name_license(MIT), ['MIT'])
        self.assertEqual(check_licenses.name_license(BSD3), ['BSD-3-Clause'])
        self.assertEqual(check_licenses.name_license(APACHE), ['Apache-2.0'])
        self.assertEqual(check_licenses.name_license(
            'Redistribution and use in source and binary forms ...'),
            ['BSD-2-Clause'])

    def test_copyleft_is_seen_beside_a_permissive_text(self):
        self.assertEqual(check_licenses.name_license(MIT + GPL2),
                         ['GPL-2.0', 'MIT'])
        self.assertEqual(check_licenses.name_license(AGPL), ['AGPL-3.0'])

    def test_a_text_it_does_not_know_names_nothing(self):
        self.assertEqual(check_licenses.name_license('All rights reserved.'), [])

    def test_only_hosted_packages_are_read_from_a_lock(self):
        self.assertEqual(check_licenses.locked_packages(LOCK), {('args', '2.7.0')})


class JudgeTest(unittest.TestCase):
    def setUp(self):
        self.cache = pathlib.Path(tempfile.mkdtemp())
        self.allowed = {'licenses': ['MIT', 'BSD-3-Clause'], 'read_by_hand': {}}

    def package(self, name, version, text, file='LICENSE'):
        folder = self.cache / f'{name}-{version}'
        folder.mkdir()
        if text is not None:
            (folder / file).write_text(text, encoding='utf-8')

    def test_allowed_licenses_pass(self):
        self.package('a', '1.0.0', MIT)
        self.package('b', '2.0.0', BSD3, file='LICENSE.md')
        rows, problems = check_licenses.judge(
            {('a', '1.0.0'), ('b', '2.0.0')}, self.cache, self.allowed)
        self.assertEqual(problems, [])
        self.assertEqual(rows, [('a 1.0.0', ['MIT']), ('b 2.0.0', ['BSD-3-Clause'])])

    def test_a_license_not_allowed_fails(self):
        self.package('c', '1.0.0', GPL2)
        _, problems = check_licenses.judge({('c', '1.0.0')}, self.cache, self.allowed)
        self.assertEqual(problems, ['c 1.0.0: GPL-2.0 is not allowed'])

    def test_an_unknown_or_missing_license_fails(self):
        self.package('d', '1.0.0', 'Proprietary. All rights reserved.')
        self.package('e', '1.0.0', None)
        _, problems = check_licenses.judge(
            {('d', '1.0.0'), ('e', '1.0.0'), ('f', '1.0.0')}, self.cache,
            self.allowed)
        self.assertEqual(len(problems), 3)
        self.assertIn('d 1.0.0: license text not recognised', problems[0])
        self.assertIn('e 1.0.0: license text not recognised', problems[1])
        self.assertIn('f 1.0.0: not in the pub cache', problems[2])

    def test_a_text_read_by_hand_is_judged_by_what_was_read(self):
        self.package('g', '1.0.0', 'A custom grant.')
        self.allowed['read_by_hand'] = {
            'g 1.0.0': {'licenses': ['MIT'], 'why': 'MIT in other words'}}
        _, problems = check_licenses.judge({('g', '1.0.0')}, self.cache, self.allowed)
        self.assertEqual(problems, [])
        self.allowed['read_by_hand']['g 1.0.0']['licenses'] = ['GPL-2.0']
        _, problems = check_licenses.judge({('g', '1.0.0')}, self.cache, self.allowed)
        self.assertEqual(problems, ['g 1.0.0: GPL-2.0 is not allowed'])


class AllowListTest(unittest.TestCase):
    def test_every_hand_read_entry_says_why(self):
        allowed = json.loads(check_licenses.ALLOWED.read_text(encoding='utf-8'))
        for key, entry in allowed.get('read_by_hand', {}).items():
            self.assertTrue(entry.get('why', '').strip(), key)
            self.assertTrue(entry.get('licenses'), key)

    def test_no_copyleft_is_on_the_allow_list(self):
        allowed = json.loads(check_licenses.ALLOWED.read_text(encoding='utf-8'))
        self.assertFalse({'GPL', 'GPL-2.0', 'AGPL-3.0'} & set(allowed['licenses']))


if __name__ == '__main__':
    unittest.main()
