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
        # Without the stale calc-03 and the calc-05 that does not
        # compile, each of which fails --check on its own.
        self.assertEqual(self.run_tool(
            '--check', '--update', '--ids', 'calc-01,calc-02,calc-04'), 0)
        self.assertEqual(mutate.read_json(self.baseline), {'calc': 50})

    def test_check_fails_on_a_stale_mutant(self):
        # calc-03's text is gone: the score alone (50%) would pass.
        with open(self.baseline, 'w') as f:
            json.dump({'calc': 50}, f)
        self.assertEqual(self.run_tool('--check'), 1)
        self.assertEqual(mutate.stale(mutate.read_results(self.out)),
                         ['calc-03'])

    def test_check_fails_on_a_mutant_that_does_not_compile(self):
        # calc-05 tests nothing: the score of the rest (calc-01 killed,
        # 100%) would pass (domain-36).
        with open(self.baseline, 'w') as f:
            json.dump({'calc': 100}, f)
        self.assertEqual(self.run_tool('--check', '--ids', 'calc-01,calc-05'),
                         1)
        self.assertEqual(mutate.broken(mutate.read_results(self.out)),
                         ['calc-05'])
        self.assertEqual(self.run_tool('--check', '--ids', 'calc-01'), 0)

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

    def test_an_area_of_several_runs_fails_when_any_does(self):
        # cardsummary: the cards module's tests, then the app's.
        env = dict(os.environ)
        both = [('.', 'echo one >> ran.txt'), ('.', 'echo two >> ran.txt')]
        self.assertEqual(mutate.run_tests(self.root, both, env, 10)[0], 0)
        first_fails = [('.', 'echo one >> ran.txt; exit 3'),
                       ('.', 'echo two >> ran.txt')]
        self.assertEqual(
            mutate.run_tests(self.root, first_fails, env, 10)[0], 3)
        second_fails = [('.', 'true'), ('.', 'exit 4')]
        self.assertEqual(
            mutate.run_tests(self.root, second_fails, env, 10)[0], 4)
        with open(os.path.join(self.root, 'ran.txt')) as f:
            # The run after a failing one is not started.
            self.assertEqual(f.read().split(), ['one', 'two', 'one'])
        self.assertEqual(mutate.steps(('.', 'x')), [('.', 'x')])

    def test_an_area_failing_before_any_mutant_stops_the_run(self):
        with open(os.path.join(self.root, 'calc.txt'), 'w') as f:
            f.write('a - b\nx * 2\n# note\n')
        with self.assertRaises(SystemExit):
            self.run_tool()


DART = textwrap.dedent('''
    /// A comment with { a brace.
    final class Pace {
      int forecast(int spent, {int days = 30}) {
        final text = '{not code';
        if (spent > 0) {
          return spent * days;
        }
        return 0;
      }

      static int _roundsUp(int n) =>
          n < 0 ? -1 : 1;
    }
''')


class EquivalentPlacementTest(unittest.TestCase):
    """A mutant marked equivalent is left unrun: its reason must be about
    the code it changes (core-42/43 and domain-28/49 kept reasons
    written for other mutants, and theirs were never run)."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        with open(os.path.join(self.dir, 'pace.dart'), 'w') as f:
            f.write(DART)

    def test_the_names_around_an_offset(self):
        at = DART.index('spent * days')
        self.assertTrue({'Pace', 'forecast'} <= mutate.enclosing_names(DART, at))
        self.assertNotIn('roundsUp', mutate.enclosing_names(DART, at))
        at = DART.index('-1 : 1')
        names = mutate.enclosing_names(DART, at)
        self.assertTrue({'Pace', 'roundsUp'} <= names)
        self.assertNotIn('forecast', names)

    def test_a_change_listed_twice_is_found(self):
        mutants = [
            ('p-01', 'p', 'pace.dart', 'a', 'b'),
            ('p-02', 'p', 'pace.dart', 'a', 'c'),
            ('p-03', 'p', 'pace.dart', 'a', 'b'),
            ('p-04', 'p', 'other.dart', 'a', 'b'),
        ]
        self.assertEqual(mutate.duplicates(mutants), [('p-03', 'p-01')])

    def test_a_reason_naming_other_code_is_found(self):
        mutants = [
            ('p-01', 'p', 'pace.dart', 'return spent * days;', 'return 0;'),
            ('p-02', 'p', 'pace.dart', '-1 : 1', '1 : 1'),
            ('p-03', 'p', 'pace.dart', 'gone', 'x'),
        ]
        self.assertEqual(mutate.misplaced_equivalents(mutants, {
            'p-01': 'Pace.forecast: why',
            'p-02': "_roundsUp's sign: why",
            'p-03': 'stale: left to stale_anchors',
        }, self.dir), [])
        self.assertEqual(mutate.misplaced_equivalents(mutants, {
            'p-01': '_roundsUp: why',
            'p-09': 'forecast: no such mutant',
        }, self.dir), [
            ('p-01', '_roundsUp', ['Pace', 'days', 'forecast']),
            ('p-09', None, 'no such mutant'),
        ])


class CatalogueTest(unittest.TestCase):
    """The real catalogue against the code as it is now: a change that
    moves a mutant's text fails here, on its pull request, rather than
    at night."""

    def test_every_anchor_occurs_exactly_once(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        self.assertEqual(
            mutate.stale_anchors(m.MUTANTS, mutate.DEFAULT_ROOT), [],
            'mutant text is stale: update mutants.py')

    def test_no_mutant_is_listed_twice(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        self.assertEqual(mutate.duplicates(m.MUTANTS), [],
                         'the same change twice is scored twice')

    def test_every_equivalent_has_a_reason(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        self.assertEqual(
            [k for k, why in m.EQUIVALENT.items() if not why.strip()], [])

    def test_every_equivalent_reason_names_the_code_it_is_about(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        self.assertEqual(
            mutate.misplaced_equivalents(m.MUTANTS, m.EQUIVALENT,
                                         mutate.DEFAULT_ROOT), [],
            'an EQUIVALENT reason names other code than its mutant changes:'
            ' ids moved, or the code did')

    def test_every_area_has_a_mutant_and_a_baseline(self):
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        areas = {mu[1] for mu in m.MUTANTS}
        self.assertEqual(areas, set(m.AREAS))
        self.assertEqual(set(mutate.read_json(mutate.BASELINE)), areas)

    def test_every_package_has_a_mutant_or_a_reason_for_none(self):
        # A package left out is one whose tests nobody tries out, and
        # nothing else would say so.
        m = mutate.load_catalogue(os.path.join(mutate.HERE, 'mutants.py'))
        root = mutate.DEFAULT_ROOT
        packages = set()
        for top in ('apps', 'packages', 'modules', 'infrastructure'):
            for folder, below, files in os.walk(os.path.join(root, top)):
                if 'pubspec.yaml' in files:
                    packages.add(
                        os.path.relpath(folder, root).replace(os.sep, '/'))
                    # Nothing inside a package is one of its own.
                    below.clear()
        self.assertIn('infrastructure/vault', packages)
        mutated = {p for p in packages
                   if any(mu[2].startswith(p + '/') for mu in m.MUTANTS)}
        self.assertEqual(sorted(packages - mutated), sorted(m.NO_MUTANTS),
                         'give the package mutants, or say in NO_MUTANTS '
                         'why it has none')
        for package, why in m.NO_MUTANTS.items():
            self.assertTrue(why.strip(), package)

    def test_the_nightly_run_runs_every_area(self):
        # An area left out of the workflow's matrix is never run, its
        # baseline never checked (reminders was).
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
