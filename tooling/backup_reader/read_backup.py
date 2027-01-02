#!/usr/bin/env python3
"""Reads a backup of the app (.etbk) without the app, for the day the app
is gone or a backup is damaged. Needs Python 3 and nothing else; with the
`cryptography` package installed it is faster, and also opens a backup by
its passphrase (Argon2id). docs/architecture/backup-format.md is the
format.

    python3 tooling/backup_reader/read_backup.py 記帳本.etbk out/

It asks for the recovery code (or the backup passphrase), and writes to
the folder: `records.json` (every record, by kind), `entries.csv` (the
entries, for a spreadsheet) and the receipt photos. Those files are not
encrypted: keep them safe, and delete them when done.

A damaged part is left out and told; the rest is read.
"""

import argparse
import base64
import csv
import getpass
import gzip
import hashlib
import hmac
import json
import pathlib
import re
import struct
import sys
import unicodedata

MAGIC = b'ETV2BK3\n'
FILE_MAGIC = b'ETFB1\n'
READABLE = (3, 4, 5, 6)
LARGEST_FRAME = 64 * 1024 * 1024
# A nonce, no text and the tag.
SHORTEST_CHUNK = 12 + 16
HEADER_START = b'{"format":"ExpenseTracker-backup"'
LARGEST_HEADER = 1024 * 1024
DIGITS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'


class Damaged(Exception):
    """A part that is not what was written, or the wrong key for it."""


class CodeOnly(Exception):
    """A header only a recovery code opens, asked with a passphrase."""


# --- AES-256-GCM, by the standard library alone ---------------------------

def _tables():
    exp, log, x = [0] * 512, [0] * 256, 1
    for i in range(255):
        exp[i], log[x] = x, i
        x ^= (x << 1) ^ (0x11b if x & 0x80 else 0)
        x &= 0xff
    exp[255:510] = exp[:255]
    sbox = []
    for i in range(256):
        inverse = 0 if i == 0 else exp[255 - log[i]]
        value = 0x63
        for shift in range(5):
            value ^= ((inverse << shift) | (inverse >> (8 - shift))) & 0xff
        sbox.append(value)
    rounds = []
    for turn in range(4):
        table = []
        for s in sbox:
            double = (s << 1) ^ (0x11b if s & 0x80 else 0)
            column = bytes((double, s, s, double ^ s))
            table.append(int.from_bytes(column[-turn:] + column[:-turn]
                                        if turn else column, 'big'))
        rounds.append(table)
    return sbox, rounds


_SBOX, _ROUNDS = _tables()


def _expand(key):
    words = list(struct.unpack('>8I', key))
    power = 1
    for i in range(8, 60):
        t = words[-1]
        if i % 8 == 0:
            t = ((t << 8) | (t >> 24)) & 0xffffffff
        if i % 4 == 0:
            t = int.from_bytes(bytes(_SBOX[b] for b in t.to_bytes(4, 'big')),
                               'big')
        if i % 8 == 0:
            t ^= power << 24
            power <<= 1
        words.append(words[i - 8] ^ t)
    return words


def _block(words, block):
    a, b, c, d = (x ^ k for x, k in zip(struct.unpack('>4I', block), words))
    t0, t1, t2, t3 = _ROUNDS
    for i in range(4, 56, 4):
        a, b, c, d = (
            t0[a >> 24] ^ t1[b >> 16 & 255] ^ t2[c >> 8 & 255] ^ t3[d & 255]
            ^ words[i],
            t0[b >> 24] ^ t1[c >> 16 & 255] ^ t2[d >> 8 & 255] ^ t3[a & 255]
            ^ words[i + 1],
            t0[c >> 24] ^ t1[d >> 16 & 255] ^ t2[a >> 8 & 255] ^ t3[b & 255]
            ^ words[i + 2],
            t0[d >> 24] ^ t1[a >> 16 & 255] ^ t2[b >> 8 & 255] ^ t3[c & 255]
            ^ words[i + 3])
    out = bytearray()
    for (w, x, y, z), k in zip(((a, b, c, d), (b, c, d, a), (c, d, a, b),
                                (d, a, b, c)), words[56:]):
        out += (k ^ (_SBOX[w >> 24] << 24 | _SBOX[x >> 16 & 255] << 16
                     | _SBOX[y >> 8 & 255] << 8 | _SBOX[z & 255])
                ).to_bytes(4, 'big')
    return bytes(out)


def _ghash(h, data):
    # Multiplication by h of each byte in each place, worked out once.
    powers, v = [], int.from_bytes(h, 'big')
    for _ in range(128):
        powers.append(v)
        v = (v >> 1) ^ (0xe1 << 120 if v & 1 else 0)
    places = []
    for place in range(16):
        table = [0] * 256
        for bit in range(8):
            table[0x80 >> bit] = powers[place * 8 + bit]
        for i in range(256):
            low = i & -i
            if i != low:
                table[i] = table[i ^ low] ^ table[low]
        places.append(table)
    y = 0
    for at in range(0, len(data), 16):
        y ^= int.from_bytes(data[at:at + 16].ljust(16, b'\0'), 'big')
        total = 0
        for table, byte in zip(places, y.to_bytes(16, 'big')):
            total ^= table[byte]
        y = total
    return y


def _open_slowly(key, nonce, sealed, aad):
    words, text, tag = _expand(key), sealed[:-16], sealed[-16:]
    pad = lambda b: b.ljust(-(-len(b) // 16) * 16, b'\0')  # noqa: E731
    lengths = struct.pack('>QQ', len(aad) * 8, len(text) * 8)
    y = _ghash(_block(words, bytes(16)), pad(aad) + pad(text) + lengths)
    counter = lambda n: nonce + struct.pack('>I', n)  # noqa: E731
    mine = y ^ int.from_bytes(_block(words, counter(1)), 'big')
    if not hmac.compare_digest(mine.to_bytes(16, 'big'), tag):
        raise Damaged('not opened')
    stream = b''.join(_block(words, counter(n + 2))
                      for n in range(-(-len(text) // 16)))
    return (int.from_bytes(text, 'big')
            ^ int.from_bytes(stream[:len(text)], 'big')
            ).to_bytes(len(text), 'big')


def open_sealed(key, sealed, aad):
    """[sealed]: the 12-byte nonce, the text, the 16-byte tag."""
    if len(sealed) < 28:
        raise Damaged('too short')
    nonce, body = sealed[:12], sealed[12:]
    try:
        from cryptography.exceptions import InvalidTag
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError:
        return _open_slowly(key, nonce, body, aad)
    try:
        return AESGCM(key).decrypt(nonce, body, aad)
    except InvalidTag:
        raise Damaged('not opened') from None


# --- The keys --------------------------------------------------------------

def letters(typed):
    """What was typed, without its spaces and dashes."""
    return ''.join(c for c in typed.upper() if not c.isspace() and c != '-')


def recovery_key(code):
    """The 32 bytes of a recovery code as typed: ETR1-XXXX-…"""
    text = letters(code)[4:].replace('O', '0').replace('I', '1').replace('L', '1')
    if len(text) != 56 or any(c not in DIGITS for c in text):
        raise SystemExit('救援碼的格式不對，請檢查是否少打或打錯字')
    value = 0
    for c in text:
        value = value << 5 | DIGITS.index(c)
    raw = value.to_bytes(35, 'big')
    if hashlib.sha256(raw[:32]).digest()[:3] != raw[32:]:
        raise SystemExit('救援碼的格式不對，請檢查是否少打或打錯字')
    return raw[:32]


def stretched(secret, slot, kdf):
    """The key of a passphrase, or of the app password (version 3)."""
    try:
        from cryptography.hazmat.primitives.kdf.argon2 import Argon2id
    except ImportError:
        raise SystemExit('用密碼打開需要 cryptography 44 以上：'
                         'pip install cryptography；或改用救援碼') from None
    # argon2id-v19-m65536-t2-p1-k32
    memory, passes = (int(p[1:]) for p in kdf.split('-')[2:4])
    return Argon2id(salt=base64.b64decode(slot['salt']), length=32,
                    iterations=passes, lanes=1, memory_cost=memory).derive(
                        unicodedata.normalize('NFC', secret).encode())


class Keys:
    """What the keyring in a header holds, once [secret] opens it."""

    def __init__(self, header, secret):
        ring = json.loads(header['keyring'])

        def box(key, slot, purpose):
            sealed = b''.join(base64.b64decode(slot[k])
                              for k in ('nonce', 'box'))
            aad = f"{ring['format']}/1/{ring['id']}/{purpose}".encode()
            return open_sealed(key, sealed, aad)

        # A passphrase may start as a code does; a code has 56 letters
        # more, and one with a few left out is told as such.
        typed = letters(secret)
        if typed.startswith('ETR1') and (
                len(typed) >= 4 + 40 or not ring.get('passphrase')):
            master = box(recovery_key(secret), ring['recovery'], 'recovery')
        elif ring.get('passphrase'):
            slot = ring['passphrase']
            master = box(stretched(secret, slot, slot['kdf']), slot,
                         'passphrase')
        elif ring.get('password'):
            slot = ring['password']
            master = box(stretched(secret, slot, ring['kdf']), slot,
                         'password')
        else:
            raise CodeOnly('no slot for a passphrase')
        epoch = header['backupEpoch']
        slot = next(k for k in ring['backupKeys'] if k['epoch'] == epoch)
        self.backup = box(master, slot, f'backup:{epoch}')
        database = box(master, ring['database'], 'database')
        # HKDF-SHA256 of one block, for the files beside the records.
        pseudo = hmac.digest(b'ExpenseTracker file box', database, 'sha256')
        self.receipts = hmac.digest(pseudo, b'receipts\x01', 'sha256')


# --- The file --------------------------------------------------------------

def frames_from(data, at):
    """The frames from [at] on, with what is left of one cut short as the
    last; each as (its bytes, whether it is whole)."""
    while at < len(data):
        length = int.from_bytes(data[at:at + 4], 'big')
        frame = data[at + 4:at + 4 + length]
        if (at + 4 > len(data) or length > LARGEST_FRAME
                or len(frame) < length):
            yield frame, False
            return
        yield frame, True
        at += 4 + length


def headers_of(data):
    """Each header that can be read, the first one and its spare copy after
    the last chunk: (its bytes, what it says). Found by how one starts and
    by where its JSON ends, so neither the first bytes of the file nor the
    length before a header need be whole."""
    found, newer = [], False
    at = data.find(HEADER_START)
    while at >= 0:
        try:
            # One character a byte, so the end is counted in bytes.
            _, end = json.JSONDecoder().raw_decode(
                data[at:at + LARGEST_HEADER].decode('latin-1'))
            text = data[at:at + end]
            header = json.loads(text)
            json.loads(header['keyring'])
            if header['version'] not in READABLE:
                newer = True
            elif all(text != other for other, _ in found):
                found.append((text, header))
        except (ValueError, LookupError, TypeError):
            pass
        at = data.find(HEADER_START, at + 1)
    if found:
        return found
    if newer:
        raise SystemExit('這份備份是較新版本的 App 做的，請用較新的這支程式')
    if data[:8] != MAGIC:
        raise SystemExit('這個檔案不是 Extra 記帳的備份')
    raise SystemExit('標頭讀不出來，備份沒有別的地方記著它的鑰匙')


def open_file(keys, name, sealed):
    if not sealed.startswith(FILE_MAGIC):
        raise Damaged('not a sealed file')
    return open_sealed(keys.receipts, sealed[len(FILE_MAGIC):],
                       FILE_MAGIC + name.encode())


class Backup:
    """A backup read with [secret]: `records` ({kind: {id: value}}), the
    `files` as kept in the app, opened, and what was `lost`, in words."""

    def __init__(self, data, secret):
        code_only = False
        for text, header in headers_of(data):
            self.records, self.files, self.lost = {}, {}, []
            try:
                keys = Keys(header, secret)
            except CodeOnly:
                code_only = True
                continue
            except (Damaged, LookupError, ValueError, TypeError,
                    AttributeError, StopIteration):
                # The wrong code, or a header damaged where it still reads
                # as one: its spare copy tells.
                continue
            if self._read(data, text, header, keys):
                return
        if code_only:
            raise SystemExit('這份備份要用救援碼打開（ETR1- 開頭）')
        raise SystemExit('救援碼或密碼不對，或整份都損壞了')

    def _read(self, data, text, header, keys):
        """Reads the chunks sealed under the header [text], and the photos
        after them; false when none of them opens."""
        digest = hashlib.sha256(text).digest()
        frames = frames_from(data, len(MAGIC) + 4 + len(text))
        opened, rows, end, sealed, pieces = 0, 0, None, {}, {}
        for i, (frame, whole) in enumerate(frames, 1):
            if not whole:
                self.lost.append('檔案的最後一段不完整')
                break
            if frame == text:
                # The spare copy, where a chunk was: the last is damaged.
                break
            if len(frame) < SHORTEST_CHUNK:
                # No chunk is this short, and the next cannot be found.
                self.lost.append(f'第 {i} 段起都讀不出來')
                break
            aad = b'ETV2BK/3/' + digest + struct.pack('>I', i)
            try:
                chunk = json.loads(gzip.decompress(
                    open_sealed(keys.backup, frame, aad)))
            except (Damaged, OSError, ValueError, EOFError):
                self.lost.append(f'第 {i} 段打不開')
                continue
            opened += 1
            if chunk['type'] == 'rows':
                for kind, name, body in chunk['items']:
                    rows += 1
                    self.records.setdefault(kind, {})[name] = _value(body)
            elif chunk['type'] == 'file':
                # Up to version 5: in chunks, a large one in pieces.
                name = chunk['name']
                pieces[name] = (pieces.get(name, b'')
                                + base64.b64decode(chunk['data']))
                if not chunk.get('more'):
                    sealed[name] = pieces.pop(name)
            elif chunk['type'] == 'end':
                end = chunk
                break
        if not opened:
            return False
        if rows < header['rows']:
            self.lost.append(f"少了 {header['rows'] - rows} 筆資料")
        if end is None:
            self.lost.append('最後一段不在，少了幾張照片不知道')
        elif isinstance(end.get('files'), list):
            # From version 6: after the spare header, one frame each.
            next(frames, None)
            for name, _ in end['files']:
                frame, whole = next(frames, (b'', True))
                sealed[name] = frame if whole else b''
                if not whole:
                    self.lost.append('檔案的最後一段不完整')
        for name, photo in sealed.items():
            try:
                self.files[name] = open_file(keys, name, photo)
            except Damaged:
                self.lost.append(f'照片 {name} 打不開')
        return True


def _value(body):
    try:
        return json.loads(body)
    except ValueError:
        return body


# --- What is written -------------------------------------------------------

KINDS = {'expense': '支出', 'income': '收入', 'transfer': '轉帳', 'buy': '買進',
         'sell': '賣出', 'dividend': '股息'}


# The app writes these without decimals, every other with two (`Currency`).
WHOLE = ('TWD', 'JPY', 'KRW')

# The account of the trades made before the book began: in no list.
PAST = 'past-investments'

# A word a spreadsheet would run as a formula, as `writeCsv` tells one.
RISKY = re.compile(r"'*[=+\-@\t\r]")
NUMBER = re.compile(r'[+-]?[0-9]+(\.[0-9]+)?')


def money(amount, currency):
    """[amount], kept in the smallest unit of [currency], as it is written:
    1234 of USD is 12.34. As kept when the currency is not known."""
    if not isinstance(amount, int) or currency is None or currency in WHOLE:
        return amount
    whole, cents = divmod(abs(amount), 100)
    return f"{'-' if amount < 0 else ''}{whole}.{cents:02}"


def _shown(value):
    """[value] as a spreadsheet shows it and never runs it: words that
    start as a formula does get a `'` before them."""
    if (isinstance(value, str) and RISKY.match(value)
            and not NUMBER.fullmatch(value)):
        return "'" + value
    return value


def entry_rows(records):
    """The entries as a table, the oldest first: each amount in its
    account's own currency, which stands beside it."""
    def names(kind):
        return {k: v.get('name', k) for k, v in records.get(kind, {}).items()
                if isinstance(v, dict)}
    accounts, categories = names('account'), names('category')
    # An account names its currency only where it is not TWD.
    currencies = {PAST: 'TWD'} | {
        k: v.get('currency', 'TWD')
        for k, v in records.get('account', {}).items() if isinstance(v, dict)}
    entries = [e for e in records.get('entry', {}).values()
               if isinstance(e, dict)]
    for e in sorted(entries, key=lambda e: str(e.get('date'))):
        # None: the account's record is lost, and its currency with it.
        currency = currencies.get(e.get('account'))
        into = currencies.get(e.get('to'))
        # Kept only where it is not the amount sent.
        received = e.get('received',
                         e.get('amount') if into == currency else None)
        known = into is not None and received is not None
        parts = ';'.join(
            f"{categories.get(p.get('categoryId'), p.get('name'))}"
            f"={money(p.get('amount'), currency)}"
            for p in e.get('parts') or [])
        row = {
            '日期': e.get('date'),
            '類型': KINDS.get(e.get('type'), e.get('type')),
            '金額': money(e.get('amount'), currency),
            '幣別': currency or '不明（最小單位）',
            '帳戶': accounts.get(e.get('account'), e.get('account')),
            '轉入': accounts.get(e.get('to'), e.get('to')),
            '轉入金額': money(received, into) if known else None,
            '轉入幣別': into if known else None,
            '分類': categories.get(e.get('categoryId'), e.get('category')),
            '拆帳': parts,
            '店家': e.get('merchant'),
            '備註': e.get('note'),
            '標籤': ' '.join(map(str, e.get('tags') or [])),
            '股票': e.get('holding'),
            '股數': e.get('shares'),
        }
        yield {column: _shown(value) for column, value in row.items()}


def picture(data):
    """The ending of a photo's name, by how its bytes start."""
    for start, ending in ((b'\xff\xd8', '.jpg'), (b'\x89PNG', '.png'),
                          (b'RIFF', '.webp')):
        if data.startswith(start):
            return ending
    return '.bin'


def write(backup, out):
    out.mkdir(parents=True, exist_ok=True)
    (out / 'records.json').write_text(
        json.dumps(backup.records, ensure_ascii=False, indent=1), 'utf-8')
    rows = list(entry_rows(backup.records))
    if rows:
        with open(out / 'entries.csv', 'w', encoding='utf-8-sig',
                  newline='') as f:
            table = csv.DictWriter(f, rows[0].keys())
            table.writeheader()
            table.writerows(rows)
    for name, data in backup.files.items():
        # The name alone: never a path out of the folder.
        safe = pathlib.PurePath(name.replace('\\', '/')).name or 'file'
        (out / (safe.removesuffix('.etr') + picture(data))).write_bytes(data)
    return len(rows)


def main():
    parser = argparse.ArgumentParser(
        description='不靠 App 讀出 Extra 記帳的加密備份（.etbk）')
    parser.add_argument('backup', type=pathlib.Path)
    parser.add_argument('out', type=pathlib.Path, help='寫到哪個資料夾')
    args = parser.parse_args()
    secret = getpass.getpass('救援碼（ETR1-…）或備份密碼：')
    backup = Backup(args.backup.read_bytes(), secret.strip())
    entries = write(backup, args.out)
    total = sum(map(len, backup.records.values()))
    print(f'讀出 {total} 筆資料（{entries} 筆紀錄）、'
          f'{len(backup.files)} 張照片，寫在 {args.out}')
    for lost in backup.lost:
        print(f'損壞：{lost}')
    print('寫出的檔案沒有加密，用完請刪掉')
    return 1 if backup.lost else 0


if __name__ == '__main__':
    sys.exit(main())
