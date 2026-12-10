#!/usr/bin/env python3
"""Tests of the mutation runner: python3 tooling/mutation/test_mutate.py"""

import json
import os
import sys
import tempfile
import textwrap
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mutate  # noqa: E402

# A tiny "repository": calc.txt holds the code, and the area's test passes
# while it still says `a + b`; a mutant that breaks the syntax prints what
# a Dart compile error prints.
CATALOGUE = textwrap.dedent('''
    AREAS = {
        'calc': ('.', "grep -q 'a + b' calc.txt && ! grep -q 'oops' calc.txt"
                      " || { grep -q oops calc.txt && echo 'x.dart:1:2: Error: no' ;"
                      " exit 1; }"),
    }
    AREAS_WIDE = AREAS
    EQUIVALENT = {'calc-04': 'a comment only'}
    MUTANTS = [
        ('calc-01', 'calc', 'calc.txt', 'a + b', 'a - b'),
        ('calc-02', 'calc', 'calc.txt', 'x * 2', 'x * 3'),
        ('calc-03', 'calc', 'calc.txt', 'missing', 'gone'),
        ('calc-04', 'calc', 'calc.txt', '# note', '# other'),
        ('calc-05', 'calc', 'calc.txt', 'a + b', 'a + b oops'),
    ]
''')


class RunnerTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.root = os.path.join(self.dir, 'root')
        os.makedirs(self.root)
        with open(os.path.join(self.root, 'calc.txt'), 'w') as f:
            f.write('a + b\nx * 2\n# note\n')
        self.catalogue = os.path.join(self.dir, 'cat.py')
        with open(self.catalogue, 'w') as f:
            f.write(CATALOGUE)
        self.out = os.path.join(self.dir, 'out.tsv')
        self.baseline = os.path.join(self.dir, 'baseline.json')

    def run_tool(self, *extra):
        return mutate.main([
            '--root', self.root, '--catalogue', self.catalogue,
            '--out', self.out, '--baseline', self.baseline,
            '--no-pub-get', *extra])

    def results(self):
        return {k: v[1] for k, v in mutate.read_results(self.out).items()}

    def test_classifies_each_mutant_and_restores_the_file(self):
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.results(), {
            'calc-01': 'KILLED',
            'calc-02': 'SURVIVED',
            'calc-03': 'INVALID(old occurs 0x)',
            'calc-04': 'EQUIVALENT',
            'calc-05': 'INVALID(compile)',
        })
        with open(os.path.join(self.root, 'calc.txt')) as f:
            self.assertEqual(f.read(), 'a + b\nx * 2\n# note\n')

    def test_scores_leave_out_equivalent_and_invalid(self):
        self.run_tool()
        # 1 killed, 1 survived: 1 / 2 = 50%.
        self.assertEqual(mutate.scores(mutate.read_results(self.out)),
                         {'calc': (1, 1, 1, 2, 50)})

    def test_check_fails_below_the_baseline_and_update_only_raises(self):
        with open(self.baseline, 'w') as f:
            json.dump({'calc': 60}, f)
        self.assertEqual(self.run_tool('--check'), 1)
        self.assertEqual(self.run_tool('--update'), 0)
        # 50% found, 60% kept: the baseline never goes down.
        self.assertEqual(mutate.read_json(self.baseline), {'calc': 60})
        with open(self.baseline, 'w') as f:
            json.dump({'calc': 40}, f)
        # Without the stale calc-03, which fails --check on its own.
        self.assertEqual(self.run_tool(
            '--check', '--update', '--ids', 'calc-01,calc-02,calc-04,calc-05'), 0)
        self.assertEqual(mutate.read_json(self.baseline), {'calc': 50})

    def test_check_fails_on_a_stale_mutant(self):
        # calc-03's text is gone: the score alone (50%) would pass.
        with open(self.baseline, 'w') as f:
            json.dump({'calc': 50}, f)
        self.assertEqual(self.run_tool('--check'), 1)
        self.assertEqual(mutate.stale(mutate.read_results(self.out)),
                         ['calc-03'])

    def test_check_fails_on_an_area_left_with_no_score(self):
        # Every mutant of calc stale, as when its file moves.
        os.rename(os.path.join(self.root, 'calc.txt'),
                  os.path.join(self.root, 'moved.txt'))
        with open(os.path.join(self.root, 'calc.txt'), 'w') as f:
            f.write('a + b\n')
        with open(self.out, 'w') as f:
            for i in (1, 2, 3, 5):
                f.write(f'calc-0{i}\tcalc\tcalc.txt:?\tx\ty\t'
                        'INVALID(old occurs 0x)\t0s\n')
        found = mutate.scores(mutate.read_results(self.out))
        self.assertEqual(mutate.check(found, {'calc': 50, 'gone': 10}),
                         ([], [], ['calc', 'gone']))

    def test_stale_anchors_are_found_without_running_a_test(self):
        m = mutate.load_catalogue(self.catalogue)
        self.assertEqual(mutate.stale_anchors(m.MUTANTS, self.root),
                         [('calc-03', 'calc.txt', 0)])

    def test_rows_already_written_are_not_run_again(self):
        with open(self.out, 'w') as f:
            f.write('calc-02\tcalc\tcalc.txt:2\tx\ty\tKILLED\t0s\n')
        self.run_tool()
        self.assertEqual(self.results()['calc-02'], 'KILLED')

    def test_a_git_checkout_is_refused(self):
        os.makedirs(os.path.join(self.root, '.git'))
        with self.assertRaises(SystemExit):
            self.run_tool()

    def test_an_area_failing_before_any_mutant_stops_the_run(self):
        with open(os.path.join(self.root, 'calc.txt'), 'w') as f:
            f.write('a - b\nx * 2\n# note\n')
        with self.assertRaises(SystemExit):
            self.run_tool()


class CatalogueTest(unittest.TestCase):
    """The real catalogue against the code as it is now: a change that
    moves a mutant's text fails here, on its pull request, rather than
    at night (review 56)."""

    def test_every_anchor_occurs_exactly_once(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        self.assertEqual(
            mutate.stale_anchors(m.MUTANTS, mutate.DEFAULT_ROOT), [],
            'mutant text is stale: update mutants.py')

    def test_every_area_has_a_mutant_and_a_baseline(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        areas = {mu[1] for mu in m.MUTANTS}
        self.assertEqual(areas, set(m.AREAS))
        self.assertEqual(set(mutate.read_json(mutate.BASELINE)), areas)

    def test_the_nightly_run_runs_every_area(self):
        # An area left out of the workflow's matrix is never run, its
        # baseline never checked (reminders was, TST-03).
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        workflow = os.path.join(
            mutate.DEFAULT_ROOT, '.github', 'workflows', 'mutation.yml')
        with open(workflow, encoding='utf-8') as f:
            text = f.read()
        block = text.split('        area:\n', 1)[1]
        listed = set()
        for line in block.splitlines():
            stripped = line.strip()
            if not stripped.startswith('- '):
                break
            listed.add(stripped[2:].strip())
        self.assertEqual(listed, set(m.AREAS))


if __name__ == '__main__':
    unittest.main()
