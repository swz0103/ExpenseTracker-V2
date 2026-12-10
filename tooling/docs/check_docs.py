#!/usr/bin/env python3
"""The repository's Markdown, checked without the network (TST-09).

    python3 tooling/docs/check_docs.py        # from the repository root

Checks, and names each failure as `file:line: why`:

- every relative link of every Markdown file kept in git leads to a file
  or folder that exists, and a `#anchor` on a Markdown file to one of its
  headings (GitHub's anchors: lower case, punctuation dropped, spaces as
  hyphens, a repeated heading numbered);
- every document under docs/ but an ADR opens with its `# ` title and a
  `> ` summary line (docs/conventions.md, 寫法);
- every ADR under docs/adr/ is in docs/README.md's table.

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
        if path.parts[0] != 'docs' or path.parts[:2] == ('docs', 'adr'):
            continue
        lines = [l for l in (root / path).read_text(encoding='utf-8').splitlines() if l.strip()]
        if not lines or not lines[0].startswith('# '):
            problems.append(f'{path}:1: a document opens with its `# ` title')
        elif len(lines) < 2 or not lines[1].startswith('> '):
            problems.append(f'{path}:1: the title is followed by a `> ` summary line')
    return problems


def check_adr_index(root, files):
    index = root / 'docs' / 'README.md'
    if not index.is_file():
        return []
    listed = {
        pathlib.Path('docs', urllib.parse.unquote(t.partition('#')[0]))
        for _, t in links(index.read_text(encoding='utf-8'))
        if not _external(t)
    }
    return [
        f'{path}:1: not in the ADR table of docs/README.md'
        for path in files
        if path.parts[:2] == ('docs', 'adr') and path not in listed
    ]


def check(root, files):
    files = [
        f for f in files
        if f.suffix == '.md' and not f.as_posix().startswith(VERBATIM)
    ]
    return check_links(root, files) + check_summaries(root, files) + check_adr_index(root, files)


def main():
    files = markdown_files(ROOT)
    problems = check(ROOT, files)
    for problem in problems:
        print(problem)
    if problems:
        sys.exit(f'{len(problems)} problems in {len(files)} Markdown files')
    print(f'{len(files)} Markdown files: every link leads somewhere, every document opens with its summary.')


if __name__ == '__main__':
    main()
