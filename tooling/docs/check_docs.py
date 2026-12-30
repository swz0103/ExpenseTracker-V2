#!/usr/bin/env python3
"""The repository's Markdown, checked without the network.

    python3 tooling/docs/check_docs.py        # from the repository root

Checks, and names each failure as `file:line: why`:

- every relative link of every Markdown file kept in git leads to a file
  or folder that exists, and a `#anchor` on a Markdown file to one of its
  headings (GitHub's anchors: lower case, punctuation dropped, spaces as
  hyphens, a repeated heading numbered);
- every document under docs/ opens with its `# ` title and a
  `> ` summary line (docs/conventions.md, 寫法);
- every repository path written as code (`docs/a.md`,
  `test/rules/layers_test.dart`, `layers_test`) names a file or folder
  that is there, so a document cannot keep naming a test that was
  deleted: see [code_paths] for what is read as a path;
- every name of the code written as one (`largeText`, `OneLine`,
  `coverage_floors`, `ANDROID_PREVIEW_KEY_ALIAS`) is somewhere in the
  code, so a document cannot keep naming what was renamed or removed:
  see [code_names]; the few of something not made yet, or left out on
  purpose, are in [NOT_IN_CODE];
- no paragraph, list item or table cell of a document read through
  (docs/, the READMEs) is longer than [PARAGRAPH_MOST] characters:
  a longer one is split into a list;
- no document names a decision or a review by its number (D142,
  ADR-0011, 評審 160, R160-2, review 54): docs/conventions.md has the
  reason written instead, since a reader has nowhere to look such a
  number up;
- the privacy policy's 「最後更新」 date is not older than the last
  commit that changed it (Play and its readers go by that date); not
  checked in a shallow clone, which does not know that commit.

Links to the web (http:, https:, mailto:) are not followed. Code spans
and fenced code are not read for links. Standard library only.
"""

import pathlib
import re
import subprocess
import sys
import unicodedata
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent

# Texts kept as they were written elsewhere, not documents of this
# repository: the license page's copies (their links lead where the
# original sits, at the root).
VERBATIM = ('apps/expense_tracker/assets/',)

_FENCE = re.compile(r'^\s*(```|~~~)')
_CODE_SPAN = re.compile(r'(`+)(?:(?!\1).)+?\1')
# [text](target) and ![alt](target), the target up to a space or ')'.
_INLINE = re.compile(r'!?\[(?:[^\[\]]|\[[^\]]*\])*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)')
# [label]: target
_REFERENCE = re.compile(r'^\s{0,3}\[[^\]]+\]:\s*<?(\S+?)>?(?:\s+.*)?$')
_HEADING = re.compile(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$')
_HTML_ANCHOR = re.compile(r'<a\s+(?:name|id)="([^"]+)"', re.IGNORECASE)

# The longest a paragraph, a list item or a table cell may be, in
# characters of its text (a link's target not counted): about five lines
# on a phone, three sentences of this repository's Chinese.
PARAGRAPH_MOST = 400

# The documents the paragraph limit holds: the pages under docs/ and
# every README, CONTRIBUTING and SECURITY, written to be read through.
# Left out: the release notes (history, kept as written) and the records
# a test keeps beside itself (known_defects/STATUS.md, thresholds.md).
HISTORY = 'docs/CHANGELOG.md'
_READ_THROUGH = ('README.md', 'CONTRIBUTING.md', 'SECURITY.md')


def _read_through(path):
    if path.as_posix() == HISTORY:
        return False
    return path.parts[0] == 'docs' or path.name in _READ_THROUGH

# Files of a known kind, named as code: each must be in the repository.
_FILE_KINDS = (
    '.dart', '.py', '.kt', '.kts', '.md', '.yml', '.yaml', '.sh', '.ps1',
)
# The folders a path names first that make it a repository path: the
# repository's own, and a package's (`lib/`, `test/`), the app's
# (`core/`, `features/`, `app/`) and Android's.
_PATH_ROOTS = {
    'apps', 'packages', 'infrastructure', 'modules', 'tooling', 'docs',
    '.github', 'lib', 'test', 'tool', 'bin', 'android', 'core',
    'features', 'app',
}
# The folders at the top of the repository: a path that begins with one
# is read from there.
_TOP_FOLDERS = {
    'apps', 'packages', 'infrastructure', 'modules', 'tooling', 'docs',
    '.github',
}
_PATH_TEXT = re.compile(r'^[A-Za-z0-9_.][A-Za-z0-9_./-]*$')
_TEST_NAME = re.compile(r'^[a-z0-9_]+_test$')
_LIST_ITEM = re.compile(r'^\s*(?:[-*+]|\d+[.)])\s+')


def markdown_files(root):
    """The Markdown files git keeps, relative to [root]."""
    out = subprocess.run(
        ['git', 'ls-files', '-z', '--', '*.md'],
        cwd=root, capture_output=True, check=True,
    ).stdout.decode('utf-8')
    return sorted(pathlib.Path(p) for p in out.split('\0') if p)


def prose_lines(text, blank_code=True):
    """(line number, line) of [text] outside fenced code, code spans
    blanked (unless not [blank_code]) so a link written as code is not
    read as one."""
    fenced = None
    for number, line in enumerate(text.splitlines(), 1):
        fence = _FENCE.match(line)
        if fence:
            if fenced is None:
                fenced = fence.group(1)
            elif fence.group(1) == fenced:
                fenced = None
            continue
        if fenced is None and blank_code:
            yield number, _CODE_SPAN.sub(lambda m: ' ' * len(m.group(0)), line)
        elif fenced is None:
            yield number, line


def links(text):
    """(line number, target) of each link of [text]."""
    for number, line in prose_lines(text):
        reference = _REFERENCE.match(line)
        if reference:
            yield number, reference.group(1)
            continue
        for match in _INLINE.finditer(line):
            yield number, match.group(1)


def slug(heading):
    """GitHub's anchor for a heading's text."""
    text = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', heading)  # a link's text
    text = re.sub(r'<[^>]+>', '', text)  # inline HTML
    text = text.replace('`', '').lower()
    kept = []
    for ch in text:
        if ch in ' -_':
            kept.append(ch)
        elif unicodedata.category(ch)[0] in 'LNM':
            kept.append(ch)
    return ''.join(kept).replace(' ', '-')


def anchors(text):
    """Every anchor a Markdown file answers to."""
    seen = {}
    found = set()
    for _, line in prose_lines(text, blank_code=False):
        for name in _HTML_ANCHOR.findall(line):
            found.add(name)
        heading = _HEADING.match(line)
        if not heading:
            continue
        base = slug(heading.group(2))
        count = seen.get(base, 0)
        seen[base] = count + 1
        found.add(base if count == 0 else f'{base}-{count}')
    return found


def _external(target):
    return re.match(r'^[a-zA-Z][a-zA-Z0-9+.-]*:', target) is not None


def check_links(root, files):
    problems = []
    texts = {}

    def text_of(path):
        if path not in texts:
            texts[path] = (root / path).read_text(encoding='utf-8')
        return texts[path]

    for path in files:
        for number, target in links(text_of(path)):
            if _external(target):
                continue
            where, _, anchor = target.partition('#')
            where = urllib.parse.unquote(where)
            anchor = urllib.parse.unquote(anchor)
            if where:
                if where.startswith('/'):
                    goal = pathlib.Path(where.lstrip('/'))
                else:
                    goal = pathlib.Path(
                        *(path.parent / where).parts
                    )
                resolved = (root / goal).resolve()
                try:
                    goal = resolved.relative_to(root.resolve())
                except ValueError:
                    problems.append(f'{path}:{number}: {target} leads out of the repository')
                    continue
                if not resolved.exists():
                    problems.append(f'{path}:{number}: {target}: no such file')
                    continue
            else:
                goal = path
            if anchor and goal.suffix == '.md' and (root / goal).is_file():
                if anchor not in anchors(text_of(goal)):
                    problems.append(f'{path}:{number}: {target}: no heading #{anchor} in {goal}')
    return problems


def check_summaries(root, files):
    problems = []
    for path in files:
        if path.parts[0] != 'docs':
            continue
        lines = [l for l in (root / path).read_text(encoding='utf-8').splitlines() if l.strip()]
        if not lines or not lines[0].startswith('# '):
            problems.append(f'{path}:1: a document opens with its `# ` title')
        elif len(lines) < 2 or not lines[1].startswith('> '):
            problems.append(f'{path}:1: the title is followed by a `> ` summary line')
    return problems


def repository_paths(root):
    """Every file the repository keeps and every folder holding one, as
    posix paths from [root]: git's list in a checkout, else what is on
    disk (the tests' small trees)."""
    try:
        out = subprocess.run(
            ['git', 'ls-files', '-z'], cwd=root, capture_output=True, check=True,
        ).stdout.decode('utf-8')
        names = [n for n in out.split('\0') if n]
    except (subprocess.CalledProcessError, FileNotFoundError):
        names = []
    if not names:
        names = [
            p.relative_to(root).as_posix()
            for p in root.rglob('*')
            if p.is_file() and '.git' not in p.parts
        ]
    paths = set()
    for name in names:
        paths.add(name)
        parts = name.split('/')
        for i in range(1, len(parts)):
            paths.add('/'.join(parts[:i]))
    return paths


def _ignored(root, path):
    """Whether git leaves [path] out on purpose (a file a person makes,
    such as key.properties, or one a build writes)."""
    try:
        return subprocess.run(
            ['git', 'check-ignore', '-q', '--no-index', path],
            cwd=root, capture_output=True,
        ).returncode == 0
    except FileNotFoundError:
        return False


def code_paths(text):
    """(line number, path) of each code span of [text] read as a path of
    the repository: one word of path characters (no space, no `<名稱>`,
    no `*`) that either begins with a folder of [_PATH_ROOTS] (`lib/src`,
    `docs/design/`), or ends in a file kind of [_FILE_KINDS], or names a
    test (`layers_test`). A `:line` or `#anchor` after it is dropped.
    A path the phone or a build makes (`files/cloud/`, `update.json`)
    begins with no such folder and is not read."""
    for number, line in prose_lines(text, blank_code=False):
        for match in _CODE_SPAN.finditer(line):
            span = match.group(0).strip('`').strip()
            span = re.sub(r'(:\d+(-\d+)?|#[^/]*)$', '', span)
            if span.startswith('./'):
                span = span[2:]
            if not _PATH_TEXT.match(span) or '..' in span:
                continue
            first = span.split('/')[0]
            if _TEST_NAME.match(span):
                yield number, span
            elif '/' in span and first in _PATH_ROOTS:
                yield number, span
            elif span.endswith(_FILE_KINDS) and '/' not in span:
                yield number, span


def check_code_paths(root, files):
    paths = repository_paths(root)
    names = {p.rsplit('/', 1)[-1] for p in paths}
    problems = []
    for path in files:
        text = (root / path).read_text(encoding='utf-8')
        for number, span in code_paths(text):
            bare = span.rstrip('/')
            if _TEST_NAME.match(bare):
                found = any(f'{bare}{kind}' in names for kind in ('.dart', '.py'))
            elif '/' not in bare:
                found = bare in names
            else:
                here = (path.parent / bare).as_posix()
                found = bare in paths or here in paths
                # A path from inside a package (`lib/src/x.dart`) may be
                # any package's; one from a folder at the top of the
                # repository is that folder's, not a file of the same name
                # deeper down.
                if not found and bare.split('/')[0] not in _TOP_FOLDERS:
                    found = any(p.endswith('/' + bare) for p in paths)
            if not found and not _ignored(root, bare):
                problems.append(f'{path}:{number}: `{span}`: no such file in the repository')
    return problems


# Names the documents give of what is not in the code, on purpose: the
# secrets a Google Play release will need, and a permission the app does
# not ask for.
NOT_IN_CODE = {
    'ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64',
    'ANDROID_PLAY_UPLOAD_KEY_ALIAS',
    'ANDROID_PLAY_UPLOAD_KEY_PASSWORD',
    'ANDROID_PLAY_UPLOAD_STORE_PASSWORD',
    'USE_EXACT_ALARM',
}
# What a name is looked for in: the kinds of file that hold code, and
# the names of every file.
_CODE_KINDS = _FILE_KINDS[:4] + _FILE_KINDS[5:] + (
    '.xml', '.json', '.pro', '.properties', '.lock', '.lockfile', '.sql',
)
_NAME = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')
# Two words run together (camelCase, PascalCase) or joined by a _, or a
# suffix (_data_source).
_MADE_NAME = re.compile(r'[a-z][A-Z]|[A-Za-z0-9]{2}_[A-Za-z0-9]{2}')


def code_names(text):
    """(line number, name) of each name in a code span of [text] that
    only code would hold: of two words or more, run together or joined
    by a `_`. A plain word (`publish`, `Unbroken`) may be anything; a
    path or a test is [code_paths]' to look for."""
    for number, line in prose_lines(text, blank_code=False):
        for match in _CODE_SPAN.finditer(line):
            if '/' in match.group(0):
                continue
            for name in _NAME.findall(match.group(0)):
                if _MADE_NAME.search(name) and not _TEST_NAME.match(name):
                    yield number, name


def check_code_names(root, files):
    wanted = {
        (path, number, name)
        for path in files if _read_through(path)
        for number, name in code_names((root / path).read_text(encoding='utf-8'))
        if name not in NOT_IN_CODE
    }
    if not wanted:
        return []
    paths = repository_paths(root)
    known = {name for path in paths for name in _NAME.findall(path)}
    for path in paths:
        if path.endswith(_CODE_KINDS) and (root / path).is_file():
            known.update(_NAME.findall(
                (root / path).read_text(encoding='utf-8', errors='replace')
            ))
    return [
        f'{path}:{number}: `{name}`: no such name in the code'
        for path, number, name in sorted(wanted)
        # A suffix, as `_data_source`, is what some name ends with.
        if name not in known and not (
            name.startswith('_') and any(k.endswith(name) for k in known)
        )
    ]


def paragraphs(text):
    """(line number, text) of each paragraph, list item and table cell
    of [text] outside fenced code; headings, quotes' marks and links'
    brackets and targets left out (a link counts as its words)."""
    current = None
    out = []
    for number, line in prose_lines(text, blank_code=False):
        stripped = line.strip()
        if not stripped or _HEADING.match(line) or stripped.startswith('|') \
                or _LIST_ITEM.match(line) or stripped.startswith('<'):
            if current:
                out.append((current[0], ' '.join(current[1])))
                current = None
        if not stripped or _HEADING.match(line) or stripped.startswith('<'):
            continue
        if stripped.startswith('|'):
            for cell in stripped.strip('|').split('|'):
                out.append((number, cell.strip()))
            continue
        stripped = _LIST_ITEM.sub('', stripped).lstrip('> ').strip()
        if current is None:
            current = (number, [stripped])
        else:
            current[1].append(stripped)
    if current:
        out.append((current[0], ' '.join(current[1])))
    for number, para in out:
        yield number, re.sub(r'!?\[([^\]]*)\]\([^)]*\)', r'\1', para)


def check_paragraphs(root, files):
    problems = []
    for path in files:
        if not _read_through(path):
            continue
        for number, para in paragraphs((root / path).read_text(encoding='utf-8')):
            if len(para) > PARAGRAPH_MOST:
                problems.append(
                    f'{path}:{number}: a paragraph of {len(para)} characters '
                    f'(at most {PARAGRAPH_MOST}): split it into a list'
                )
    return problems


# A decision (D142, ADR-0011) or a review (評審 160) named by its number.
# Not a rule's own name (`D3-function-length`) nor a colour (#D12A3B).
_NUMBERED = re.compile(
    r'(?<![A-Za-z0-9#])(?:D\d{2,3}(?![A-Za-z0-9-])|ADR-\d+|R\d+-\d+|[Rr]eview \d+)'
    r'|評審\s*\d+'
)


def check_numbers(root, files):
    problems = []
    for path in files:
        text = (root / path).read_text(encoding='utf-8')
        for number, line in prose_lines(text, blank_code=False):
            for match in _NUMBERED.finditer(line):
                problems.append(
                    f'{path}:{number}: names a decision or review ({match.group(0)}): '
                    'write the reason itself (docs/conventions.md)'
                )
    return problems


PRIVACY = pathlib.Path('docs', 'privacy.md')
_UPDATED = re.compile(r'最後更新：(\d{4}-\d{2}-\d{2})')


def _git(root, *args):
    try:
        done = subprocess.run(
            ['git', *args], cwd=root, capture_output=True, check=True,
        )
    except (OSError, subprocess.CalledProcessError):
        return None
    return done.stdout.decode('utf-8').strip()


def check_privacy_date(root, files):
    if PRIVACY not in files or _git(root, 'rev-parse', '--is-shallow-repository') != 'false':
        return []
    changed = _git(
        root, 'log', '-1', '--format=%ad', '--date=format:%Y-%m-%d', '--',
        PRIVACY.as_posix(),
    )
    if not changed:
        return []
    for number, line in enumerate((root / PRIVACY).read_text(encoding='utf-8').splitlines(), 1):
        stated = _UPDATED.search(line)
        if stated:
            if stated.group(1) < changed:
                return [
                    f'{PRIVACY}:{number}: 最後更新 {stated.group(1)}, but the '
                    f'policy was last changed {changed}: update the date'
                ]
            return []
    return [f'{PRIVACY}:1: no 「最後更新：YYYY-MM-DD」 line']


def check(root, files):
    files = [
        f for f in files
        if f.suffix == '.md' and not f.as_posix().startswith(VERBATIM)
    ]
    return (
        check_links(root, files) + check_summaries(root, files)
        + check_code_paths(root, files)
        + check_code_names(root, files) + check_paragraphs(root, files)
        + check_numbers(root, files)
        + check_privacy_date(root, files)
    )


def main():
    files = markdown_files(ROOT)
    problems = check(ROOT, files)
    for problem in problems:
        print(problem)
    if problems:
        sys.exit(f'{len(problems)} problems in {len(files)} Markdown files')
    print(f'{len(files)} Markdown files: every link, path and name of the code leads somewhere, every document opens with its summary, no paragraph is too long, no decision or review is named by its number, the privacy policy is dated.')


if __name__ == '__main__':
    main()
