import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';

/// Worked out with another X25519, HKDF and AES-GCM (Python's
/// `cryptography`), and checked on the Android side too
/// (InboxWriterTest.kt): the same item opens on both.
const _inboxPrivate = 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=';
const _inboxPublic = 'B6N8vBQgk8i3VdwbEOhstCY3StFqqFPtC9/AsrhtHHw=';
const _itemPrivate = 'ZWZnaGlqa2xtbm9wcXJzdHV2d3h5ent8fX5/gIGCg4Q=';
const _itemPublic = 'VxR2nRFr92Q2rnS8eT0sMK0ZA8WaxSc4BcfiaYtBDDY=';
const _nonce = 'ycrLzM3Oz9DR0tPU';
const _sealed =
    'HtcnNKNt1m7fmuETvVKWVJ3vZ/vHeIkMg/P2uPSSG9B9+le7i4vK/y4ynueKJGtErAxwnhvKL8EPCyzdLwQ5gAkm+vGCSw==';
const _plain = '{"kind":"confirm","recurring":"r1","day":"2026-10-05"}';

void main() {
  final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('inbox-'));
  tearDown(() => directory.deleteSync(recursive: true));

  Future<SimpleKeyPair> pair(String seed) =>
      X25519().newKeyPairFromSeed(base64.decode(seed));

  test('the worked example seals and opens the same', () async {
    final inbox = await pair(_inboxPrivate);
    expect(base64.encode((await inbox.extractPublicKey()).bytes), _inboxPublic);
    final item = await InboxSeal.seal(
      base64.decode(_inboxPublic),
      utf8.encode(_plain),
      itemKeys: await pair(_itemPrivate),
      nonce: base64.decode(_nonce),
    );
    expect(jsonDecode(item), {
      'v': 1,
      'e': _itemPublic,
      'n': _nonce,
      'c': _sealed,
    });
    expect(utf8.decode(await InboxSeal.open(inbox, item)), _plain);
  });

  test('the names the inbox key and the photos are kept under', () {
    // Stored on the phone: a change here strands every kept key and photo.
    expect(LedgerInbox.keyName, 'inbox.key');
    expect(FileBox.inbox, 'inbox');
    expect(FileBox.receipts, 'receipts');
  });

  test('an item opens only with its inbox key, and unchanged', () async {
    final inbox = await pair(_inboxPrivate);
    final other = await X25519().newKeyPair();
    final item = await InboxSeal.seal(
      base64.decode(_inboxPublic),
      utf8.encode(_plain),
    );
    await expectLater(
      InboxSeal.open(other, item),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    final json = jsonDecode(item) as Map<String, Object?>;
    final bytes = base64.decode(json['c']! as String);
    bytes[0] ^= 1;
    final changed = jsonEncode({...json, 'c': base64.encode(bytes)});
    await expectLater(
      InboxSeal.open(inbox, changed),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    await expectLater(InboxSeal.open(inbox, '{"v":2}'), throwsFormatException);
  });

  test(
    'a writer posts with the public key; the ledger reads and removes',
    () async {
      final keys = (await codec.create('inbox password')).unlocked;
      final inbox = await LedgerInbox.open(directory, keys);
      await LedgerInbox.post(directory, utf8.encode('first'));
      await LedgerInbox.post(directory, utf8.encode('second'));
      File('${LedgerInbox.folder(directory).path}/0-junk.json')
          .writeAsStringSync('not an item');

      final items = await inbox.read();
      expect(items, hasLength(3));
      expect(items.first.plain, isNull, reason: 'the junk sorts first');
      expect(
        [for (final i in items.skip(1)) utf8.decode(i.plain!)],
        ['first', 'second'],
      );
      for (final i in items) {
        await inbox.remove(i.name);
      }
      expect(await inbox.read(), isEmpty);
    },
  );

  test('a file that is no item, of any bytes, is told as one and keeps '
      'none of the others back', () async {
    final keys = (await codec.create('inbox password')).unlocked;
    final inbox = await LedgerInbox.open(directory, keys);
    await LedgerInbox.post(directory, utf8.encode('good'));
    final folder = LedgerInbox.folder(directory);
    for (final (i, bytes) in [
      [0xff, 0xfe, 0x00],
      List.filled(64, 0),
      <int>[],
      'nonsense'.codeUnits,
    ].indexed) {
      File('${folder.path}/0-$i.json').writeAsBytesSync(bytes);
    }
    expect(
      [
        for (final item in await inbox.read())
          if (item.plain case final plain?) utf8.decode(plain) else null,
      ],
      [null, null, null, null, 'good'],
    );
  });

  test('the same ledger keeps its key; another ledger makes its own', () async {
    final keys = (await codec.create('inbox password')).unlocked;
    await LedgerInbox.open(directory, keys);
    final public = File('${directory.path}/inbox.pub').readAsStringSync();
    await LedgerInbox.post(directory, utf8.encode('kept'));

    final again = await LedgerInbox.open(directory, keys);
    expect(File('${directory.path}/inbox.pub').readAsStringSync(), public);
    expect(utf8.decode((await again.read()).single.plain!), 'kept');

    // Another ledger restored here: its own pair; the old item no longer
    // opens and is left to be cleared.
    final other = (await codec.create('other password')).unlocked;
    final theirs = await LedgerInbox.open(directory, other);
    expect(
      File('${directory.path}/inbox.pub').readAsStringSync(),
      isNot(public),
    );
    expect((await theirs.read()).single.plain, isNull);
  });

  test('a kept key that cannot be read is not replaced: the error is '
      'thrown, and the items sealed to it still open later', () async {
    final keys = (await codec.create('inbox password')).unlocked;
    await LedgerInbox.open(directory, keys);
    await LedgerInbox.post(directory, utf8.encode('waiting'));
    final public = File('${directory.path}/inbox.pub').readAsStringSync();
    final keyFile = File('${directory.path}/${LedgerInbox.keyName}');
    final kept = keyFile.readAsBytesSync();

    // A read that fails as I/O does (EIO), whoever runs the test: the key
    // file stands for a file that exists but cannot be read.
    keyFile.deleteSync();
    Link(keyFile.path).createSync('/proc/self/mem');
    await expectLater(
      LedgerInbox.open(directory, keys),
      throwsA(isA<FileSystemException>()),
    );
    expect(Link(keyFile.path).existsSync(), isTrue, reason: 'not replaced');
    expect(File('${directory.path}/inbox.pub').readAsStringSync(), public);

    // Once it reads again, the same key opens what was waiting.
    Link(keyFile.path).deleteSync();
    keyFile.writeAsBytesSync(kept);
    final again = await LedgerInbox.open(directory, keys);
    expect(utf8.decode((await again.read()).single.plain!), 'waiting');
  }, testOn: 'linux');

  test('a kept key that is not a sealed file is made again', () async {
    final keys = (await codec.create('inbox password')).unlocked;
    await LedgerInbox.open(directory, keys);
    final public = File('${directory.path}/inbox.pub').readAsStringSync();
    File('${directory.path}/${LedgerInbox.keyName}').writeAsStringSync('x');
    await LedgerInbox.open(directory, keys);
    expect(
      File('${directory.path}/inbox.pub').readAsStringSync(),
      isNot(public),
    );
  });

  test('the copies a stop part way left are cleared once old, and only '
      'they', () async {
    final keys = (await codec.create('inbox password')).unlocked;
    final inbox = await LedgerInbox.open(directory, keys);
    await LedgerInbox.post(directory, utf8.encode('kept'));
    final items = LedgerInbox.folder(directory);
    final now = DateTime.now();
    final old = now.subtract(LedgerInbox.writing * 2);
    File touch(String path, DateTime at) => File(path)
      ..writeAsStringSync('half')
      ..setLastModifiedSync(at);
    // This side's names, and InboxWriter.kt's, stopped before the rename.
    touch('${directory.path}/inbox.pub.123.new', old);
    touch('${directory.path}/inbox.key.456.new', old);
    touch('${items.path}/1-2.json.789.new', old);
    touch('${items.path}/3-4.json.new', old);
    // Still being written by a writer without the ledger.
    touch('${items.path}/5-6.json.new', now);
    // Another's: the keyring's pending copy is not the inbox's to clear.
    touch('${directory.path}/keyring.json.new', old);

    final deleted = await LedgerInbox.clearHalfWritten(directory, now: now);
    expect(deleted..sort(), [
      '1-2.json.789.new',
      '3-4.json.new',
      'inbox.key.456.new',
      'inbox.pub.123.new',
    ]);
    expect(File('${items.path}/5-6.json.new').existsSync(), isTrue);
    expect(File('${directory.path}/keyring.json.new').existsSync(), isTrue);
    expect(utf8.decode((await inbox.read()).single.plain!), 'kept');
  });
}
