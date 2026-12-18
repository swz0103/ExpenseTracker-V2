#!/usr/bin/env python3
"""Tests of the SQLite prebuilt fetcher, offline (file:// URLs only):

    python3 tooling/sqlite3_prebuilt/test_prefetch.py
"""

import hashlib
import os
import pathlib
import sys
import tempfile
import textwrap
import unittest
from unittest import mock

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import prefetch  # noqa: E402

ROOT = HERE.parent.parent

LOCK = textwrap.dedent('''\
    packages:
      sqflite:
        dependency: "direct main"
        version: "9.9.9"
      sqlite3:
        dependency: transitive
        description:
          name: sqlite3
          sha256: "abc"
          url: "https://pub.dev"
        source: hosted
        version: "3.8.0"
    sdks:
      dart: ">=3.0.0"
''')


class FetcherTest(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp())
        self.source = self.dir / 'source.so'
        self.source.write_bytes(b'the library')
        self.good = hashlib.sha256(b'the library').hexdigest()
        self.url = self.source.as_uri()
        # No waiting between attempts, and only two of them.
        patches = [mock.patch.object(prefetch.time, 'sleep'),
                   mock.patch.object(prefetch, 'ATTEMPTS', 2),
                   mock.patch.object(prefetch, 'log')]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def test_a_file_with_the_expected_hash_is_kept(self):
        out = self.dir / 'kept.so'
        prefetch.fetch(self.url, out, self.good)
        self.assertEqual(out.read_bytes(), b'the library')
        self.assertFalse(out.with_name('kept.so.part').exists())

    def test_a_hash_that_does_not_match_fails_and_keeps_nothing(self):
        out = self.dir / 'bad.so'
        with self.assertRaises(SystemExit) as stop:
            prefetch.fetch(self.url, out, '0' * 64)
        self.assertIn('no download matched', str(stop.exception))
        self.assertFalse(out.exists())
        self.assertFalse(out.with_name('bad.so.part').exists())

    def test_a_damaged_copy_is_replaced_and_a_good_one_reused(self):
        out = self.dir / 'cached.so'
        out.write_bytes(b'truncated')
        prefetch.fetch(self.url, out, self.good)
        self.assertEqual(out.read_bytes(), b'the library')
        # Offline now: the good copy is used without fetching.
        self.source.unlink()
        prefetch.fetch(self.url, out, self.good)
        self.assertEqual(out.read_bytes(), b'the library')

    def test_no_network_fails_after_its_attempts(self):
        self.source.unlink()
        with self.assertRaises(SystemExit):
            prefetch.fetch(self.url, self.dir / 'none.so', self.good)


class ReadingTest(unittest.TestCase):
    def setUp(self):
        self.project = pathlib.Path(tempfile.mkdtemp())

    def test_the_locked_version_is_sqlite3s_not_a_neighbours(self):
        (self.project / 'pubspec.lock').write_text(LOCK, encoding='utf-8')
        self.assertEqual(prefetch.locked_version(self.project), '3.8.0')

    def test_a_lock_without_sqlite3_stops(self):
        (self.project / 'pubspec.lock').write_text(
            'packages:\n  path:\n    version: "1.0.0"\n', encoding='utf-8')
        with self.assertRaises(SystemExit):
            prefetch.locked_version(self.project)

    def test_the_library_type_comes_from_the_hook_defines(self):
        spec = self.project / 'pubspec.yaml'
        spec.write_text('name: x\n', encoding='utf-8')
        self.assertEqual(prefetch.library_type(self.project), 'sqlite3')
        spec.write_text(
            'name: x\nhooks:\n  user_defines:\n    sqlite3:\n'
            '      source: sqlcipher\n', encoding='utf-8')
        self.assertEqual(prefetch.library_type(self.project), 'sqlcipher')
        spec.write_text(
            'name: x\nhooks:\n  user_defines:\n    sqlite3:\n'
            '      source: system\n', encoding='utf-8')
        self.assertIsNone(prefetch.library_type(self.project))

    def test_the_hashes_are_read_from_the_package(self):
        hook = self.project / 'lib' / 'src' / 'hook'
        hook.mkdir(parents=True)
        (hook / 'asset_hashes.dart').write_text(
            "const releaseTag = 'sqlite3-3.8.0';\n"
            "const assetNameToSha256Hash = {\n"
            f"  'libsqlcipher.arm64.android.so': '{'a' * 64}',\n"
            "};\n", encoding='utf-8')
        self.assertEqual(prefetch.expected_hashes(self.project), (
            'sqlite3-3.8.0', {'libsqlcipher.arm64.android.so': 'a' * 64}))
        (hook / 'asset_hashes.dart').write_text('// nothing\n', encoding='utf-8')
        with self.assertRaises(SystemExit):
            prefetch.expected_hashes(self.project)


class RepositoryTest(unittest.TestCase):
    """The projects CI hands the fetcher, as they are now."""

    def test_every_project_locks_one_sqlite3_version(self):
        projects = ['apps/expense_tracker', 'infrastructure/storage',
                    'infrastructure/vault']
        versions = {prefetch.locked_version(ROOT / p) for p in projects
                    if os.path.exists(ROOT / p / 'pubspec.lock')}
        self.assertEqual(len(versions), 1, versions)


if __name__ == '__main__':
    unittest.main()
