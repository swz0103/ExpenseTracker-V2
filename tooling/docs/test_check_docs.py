#!/usr/bin/env python3
"""Tests of check_docs.py on small trees made here.

    python3 tooling/docs/test_check_docs.py
"""

import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import check_docs  # noqa: E402


class CheckDocsTest(unittest.TestCase):
    def tree(self, files):
        folder = pathlib.Path(tempfile.mkdtemp())
        for name, text in files.items():
            path = folder / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding='utf-8')
        return folder, [pathlib.Path(n) for n in files if n.endswith('.md')]

    def problems(self, files):
        root, md = self.tree(files)
        return check_docs.check(root, md)

    def test_a_good_tree_passes(self):
        self.assertEqual(self.problems({
            'README.md': '# R\n\n[docs](docs/README.md) [web](https://x.y/z) '
                         '[mail](mailto:a@b.c) ![shot](docs/images/a.png)\n',
            'docs/README.md': '# 文件導覽\n\n> 要找什麼。\n\n'
                              '[頁](design/p.md) [架構](a.md#app-內部分層)\n',
            'docs/a.md': '# 架構\n\n> 摘要。\n\n## App 內部分層\n\n'
                         '[same](#app-內部分層) [up](../README.md#r)\n',
            'docs/design/p.md': '# P\n\n> s\n',
            'docs/images/a.png': 'png',
        }), [])

    def test_a_missing_file_or_heading_is_named_with_its_line(self):
        got = self.problems({
            'README.md': '# R\n\n> s\n\nfine\n[gone](docs/gone.md)\n',
            'docs/a.md': '# A\n\n> s\n\n[bad](#no-such) [b](../README.md#nope)\n',
        })
        self.assertEqual(got, [
            'README.md:6: docs/gone.md: no such file',
            'docs/a.md:5: #no-such: no heading #no-such in docs/a.md',
            'docs/a.md:5: ../README.md#nope: no heading #nope in README.md',
        ])

    def test_links_in_code_are_not_read(self):
        self.assertEqual(self.problems({
            'README.md': '# R\n\n`[x](gone.md)`\n\n```\n[y](gone.md)\n```\n',
        }), [])

    def test_a_reference_link_and_a_link_out_of_the_tree(self):
        got = self.problems({
            'README.md': '# R\n\n[r]: docs/gone.md\n[out](../../etc/passwd)\n',
        })
        self.assertEqual(got, [
            'README.md:3: docs/gone.md: no such file',
            'README.md:4: ../../etc/passwd leads out of the repository',
        ])

    def test_a_document_needs_its_title_and_summary(self):
        got = self.problems({
            'docs/a.md': 'no title\n',
            'docs/b.md': '# B\n\nno summary\n',
            'docs/README.md': '# I\n\n> s\n',
        })
        self.assertEqual(got, [
            'docs/a.md:1: a document opens with its `# ` title',
            'docs/b.md:1: the title is followed by a `> ` summary line',
        ])

    def test_repeated_headings_and_punctuation_as_github_makes_anchors(self):
        text = '# T\n\n## 四、文件\n\n## Same\n\n## Same\n\n## `code` and (more)!\n'
        self.assertEqual(
            check_docs.anchors(text),
            {'t', '四文件', 'same', 'same-1', 'code-and-more'},
        )

    def test_verbatim_copies_are_left_alone(self):
        self.assertEqual(self.problems({
            'apps/expense_tracker/assets/licenses/X.md': '[l](LICENSE)\n',
        }), [])

    def test_a_path_written_as_code_must_be_there(self):
        got = self.problems({
            'README.md': '# R\n\n'
                         '`docs/a.md` `test/rules/layers_test.dart` `layers_test` '
                         '`lib/src/x.dart:12` `docs/a.md#t` `./tool/move.py`\n'
                         '`test/rules/naming_test.dart` and `code_size_test`\n'
                         'and `gone.dart`, `tooling/gone/`\n',
            'docs/a.md': '# A\n\n> s\n',
            'apps/x/test/rules/layers_test.dart': '',
            'apps/x/lib/src/x.dart': '',
            'apps/x/tool/move.py': '',
        })
        self.assertEqual(got, [
            'README.md:4: `test/rules/naming_test.dart`: no such file in the repository',
            'README.md:4: `code_size_test`: no such file in the repository',
            'README.md:5: `gone.dart`: no such file in the repository',
            'README.md:5: `tooling/gone/`: no such file in the repository',
        ])

    def test_a_name_written_as_code_must_be_in_the_code(self):
        got = self.problems({
            'README.md': '# R\n\n'
                         '`OneLine` `Page.zoomOver` `SOME_SECRET` `_data_source`\n'
                         '`PageZoom.over(context)` and `goneName`, `GONE_TOO`,\n'
                         '`_gone_suffix`, `publish`, `Plain`, `USE_EXACT_ALARM`\n\n'
                         '```\nnotRead\n```\n',
            'docs/CHANGELOG.md': '# C\n\n> s\n\n`oldName` was here\n',
            'lib/a.dart': 'class OneLine { var zoomOver; }\n',
            'lib/sql_ledger_data_source.dart': '',
            '.github/workflows/b.yml': 'x: ${{ secrets.SOME_SECRET }}\n',
            'docs/b.md': '# B\n\n> goneName is no code here.\n',
        })
        self.assertEqual(got, [
            'README.md:4: `GONE_TOO`: no such name in the code',
            'README.md:4: `PageZoom`: no such name in the code',
            'README.md:4: `goneName`: no such name in the code',
            'README.md:5: `_gone_suffix`: no such name in the code',
        ])

    def test_a_path_from_the_top_is_not_found_deeper_down(self):
        self.assertEqual(self.problems({
            'README.md': '# R\n\n`modules/x/lib/a.dart` `lib/a.dart`\n',
            'apps/y/modules/x/lib/a.dart': '',
        }), [
            'README.md:3: `modules/x/lib/a.dart`: no such file in the repository',
        ])

    def test_what_is_not_a_repository_path_is_not_read(self):
        self.assertEqual(self.problems({
            'README.md': '# R\n\n'
                         '`files/cloud/` `update.json` `modules/<名稱>/lib/calc/` '
                         '`lib/*.dart` `package:flutter/foundation.dart` '
                         '`Ledger.today` `a b/c.dart` `../x/y.dart` `x_test()`\n\n'
                         '```\n`test/gone_test.dart`\n```\n',
        }), [])

    def test_a_path_from_the_document_folder_is_found(self):
        self.assertEqual(self.problems({
            'docs/README.md': '# I\n\n> s\n\n`design/p.md` `docs/design/`\n\n'
                              '[1](design/p.md)\n',
            'docs/design/p.md': '# P\n\n> s\n',
        }), [])

    def test_a_paragraph_a_list_item_or_a_cell_too_long(self):
        long = '字' * 401
        just = '字' * 400
        got = self.problems({
            'docs/a.md': '# A\n\n> s\n\n'
                         f'{just}\n\n'
                         f'{"字" * 200}\n{"字" * 200}\n\n'
                         f'- {just}\n- {long}\n'
                         f'| a | b |\n| --- | --- |\n| {long} | x |\n\n'
                         f'[{just}](https://x.y/{"z" * 50})\n\n'
                         f'```\n{long}\n```\n',
            'docs/CHANGELOG.md': f'# C\n\n> s\n\n{long}\n',
            'tooling/x/README.md': f'# X\n\n{long}\n',
            'apps/x/test/STATUS.md': f'# S\n\n{long}\n',
        })
        self.assertEqual(got, [
            'docs/a.md:7: a paragraph of 401 characters (at most 400): split it into a list',
            'docs/a.md:11: a paragraph of 401 characters (at most 400): split it into a list',
            'docs/a.md:14: a paragraph of 401 characters (at most 400): split it into a list',
            'tooling/x/README.md:3: a paragraph of 401 characters (at most 400): split it into a list',
        ])

    def test_a_decision_or_review_named_by_its_number(self):
        got = self.problems({
            'docs/a.md': '# A\n\n> s\n\n- 見評審 160 的理由\n- 修好了（R160-2）\n'
                         '- per review 54\n- R 幾、評審幾都不寫；`R12-3` 寫成程式碼也算\n',
            'docs/CHANGELOG.md': '# C\n\n> s\n\n- R160-2\n',
            'docs/b.md': '# B\n\n> s\n\n- 照 D142 與 ADR-0011\n- 見[D7x](a.md)、`D3-function-length`、#D12\n',
            'apps/x/test/STATUS.md': '# S\n\nreview 37\n',
        })
        self.assertEqual(got, [
            'docs/a.md:5: names a decision or review (評審 160): write the reason itself (docs/conventions.md)',
            'docs/a.md:6: names a decision or review (R160-2): write the reason itself (docs/conventions.md)',
            'docs/a.md:7: names a decision or review (review 54): write the reason itself (docs/conventions.md)',
            'docs/a.md:8: names a decision or review (R12-3): write the reason itself (docs/conventions.md)',
            'docs/CHANGELOG.md:5: names a decision or review (R160-2): write the reason itself (docs/conventions.md)',
            'docs/b.md:5: names a decision or review (D142): write the reason itself (docs/conventions.md)',
            'docs/b.md:5: names a decision or review (ADR-0011): write the reason itself (docs/conventions.md)',
            'apps/x/test/STATUS.md:3: names a decision or review (review 37): write the reason itself (docs/conventions.md)',
        ])

    def git(self, root, *args, date=None):
        env = dict(os.environ, GIT_AUTHOR_DATE=date or '2026-12-10T12:00:00+08:00',
                   GIT_COMMITTER_DATE=date or '2026-12-10T12:00:00+08:00',
                   GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@t',
                   GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@t')
        subprocess.run(['git', *args], cwd=root, env=env, check=True, capture_output=True)

    def privacy_tree(self, stated, committed):
        root, md = self.tree({
            'docs/privacy.md': f'# P\n\n> 最後更新：{stated}。\n',
        })
        self.git(root, 'init', '-q')
        self.git(root, 'add', '.')
        self.git(root, 'commit', '-qm', 'p', date=f'{committed}T12:00:00+08:00')
        return root, md

    def test_the_privacy_policy_dated_before_its_last_change(self):
        root, md = self.privacy_tree('2026-12-09', '2026-12-16')
        self.assertEqual(check_docs.check(root, md), [
            'docs/privacy.md:3: 最後更新 2026-12-09, but the policy was last '
            'changed 2026-12-16: update the date',
        ])
        root, md = self.privacy_tree('2026-12-16', '2026-12-16')
        self.assertEqual(check_docs.check(root, md), [])

    def test_the_privacy_date_is_not_read_without_its_history(self):
        root, md = self.tree({'docs/privacy.md': '# P\n\n> 最後更新：2026-01-01。\n'})
        self.assertEqual(check_docs.check(root, md), [])

    def test_the_repository_passes(self):
        files = check_docs.markdown_files(check_docs.ROOT)
        self.assertGreater(len(files), 10)
        self.assertEqual(check_docs.check(check_docs.ROOT, files), [])


if __name__ == '__main__':
    unittest.main()
