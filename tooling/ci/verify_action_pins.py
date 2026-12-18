#!/usr/bin/env python3
"""Every third-party action the workflows use is pinned to a full commit
SHA; this checks each SHA is the commit of a release tag of the action's
own repository, and of the version the comment beside it names.

    python3 tooling/ci/verify_action_pins.py [--root DIR]

A SHA pinned by hand can be a typo, or a commit of a fork pushed to look
like the action; GitHub runs it all the same. The tags are read with
`git ls-remote` (no token), so this needs the network: it runs weekly in
supply-chain.yml, not on every pull request. Local actions (`./...`) and
`docker://` images are not read.

Exit status 1 when a SHA is no tag's commit, or not the commit of the
version named beside it.
"""

import argparse
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent

_USES = re.compile(r'^\s*-?\s*uses:\s*([^\s@#]+)@([0-9a-f]{40})\b(.*)$')
_VERSION = re.compile(r'\bv\d+(?:\.\d+)*\b')


def pins(text):
    """(line, repository, sha, version or None) of each pinned action of
    a workflow's [text]. The version is the `vX.Y.Z` on the line, or in
    the comment lines right above it."""
    lines = text.split('\n')
    out = []
    for i, line in enumerate(lines):
        match = _USES.match(line)
        if not match:
            continue
        action, sha, rest = match.groups()
        if action.startswith('./') or action.startswith('docker://'):
            continue
        repository = '/'.join(action.split('/')[:2])
        named = _VERSION.findall(rest)
        j = i - 1
        while not named and j >= 0 and lines[j].strip().startswith('#'):
            named = _VERSION.findall(lines[j])
            j -= 1
        out.append((i + 1, repository, sha, named[-1] if named else None))
    return out


def tags_by_commit(ls_remote):
    """Commit SHA -> tag names, from `git ls-remote --tags`: an annotated
    tag's own line names the tag object, its `^{}` line the commit."""
    out = {}
    for line in ls_remote.splitlines():
        if '\t' not in line:
            continue
        sha, ref = line.split('\t', 1)
        if not ref.startswith('refs/tags/'):
            continue
        name = ref[len('refs/tags/'):]
        if name.endswith('^{}'):
            name = name[:-3]
        out.setdefault(sha, set()).add(name)
    return out


def problems_of(pinned, tags):
    """What is wrong with [pinned] ((file, line, repository, sha,
    version)) given [tags] (repository -> commit -> tag names)."""
    out = []
    for file, line, repository, sha, version in pinned:
        names = tags.get(repository, {}).get(sha, set())
        where = f'{file}:{line}: {repository}@{sha[:12]}'
        if not names:
            out.append(f'{where} is no release tag of {repository}')
        elif version is not None and version not in names:
            out.append(f'{where} is {", ".join(sorted(names))}, '
                       f'not the {version} named beside it')
    return out


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--root', type=pathlib.Path, default=ROOT)
    args = parser.parse_args(argv)
    pinned = []
    for path in sorted((args.root / '.github').rglob('*.yml')):
        rel = path.relative_to(args.root).as_posix()
        for line, repository, sha, version in pins(path.read_text(encoding='utf-8')):
            pinned.append((rel, line, repository, sha, version))
    tags = {}
    for repository in sorted({p[2] for p in pinned}):
        listed = subprocess.run(
            ['git', 'ls-remote', '--tags', f'https://github.com/{repository}'],
            capture_output=True, text=True, timeout=120)
        if listed.returncode != 0:
            print(f'::error::git ls-remote {repository} failed: {listed.stderr.strip()}')
            return 1
        tags[repository] = tags_by_commit(listed.stdout)
    problems = problems_of(pinned, tags)
    for problem in problems:
        print(f'::error::{problem}')
    if problems:
        return 1
    print(f'Action pins: ok ({len(pinned)} pins of {len(tags)} actions, '
          'each a release tag\'s commit).')
    return 0


if __name__ == '__main__':
    sys.exit(main())
