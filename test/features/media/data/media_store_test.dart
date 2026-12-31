import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/media/data/media_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late AppDatabase db;
  late MediaStore store;
  late Directory root;
  late Directory docs;
  late Directory incoming;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = MediaStore(db);

    root = Directory.systemTemp.createTempSync('media_store_test_');
    docs = Directory(p.join(root.path, 'docs'))..createSync();
    incoming = Directory(p.join(root.path, 'incoming'))..createSync();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return docs.path;
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await db.close();
    root.deleteSync(recursive: true);
  });

  String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

  String storedPath(String hash) => p.join(docs.path, 'media', hash);

  Future<File> source(List<int> bytes, [String name = 'picked.jpg']) async {
    final file = File(p.join(incoming.path, name));
    await file.writeAsBytes(bytes);
    return file;
  }

  Future<void> leavePartialFile(String hash, List<int> bytes) async {
    final file = File(storedPath(hash));
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  Future<List<MediaFile>> allRows() => db.select(db.mediaFiles).get();

  Future<MediaFile> row(String hash) =>
      (db.select(db.mediaFiles)..where((m) => m.hash.equals(hash))).getSingle();

  List<String> storedFileNames() {
    final dir = Directory(p.join(docs.path, 'media'));
    if (!dir.existsSync()) return [];
    return dir.listSync().map((e) => p.basename(e.path)).toList()..sort();
  }

  group('save', () {
    // The picker's file is temporary, so this copy is the only one until upload.
    test('keeps its own pending copy under the sha256', () async {
      final bytes = utf8.encode('hello');
      final picked = await source(bytes);

      final hash = await store.save(picked);
      await picked.delete();

      expect(
        hash,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
      expect(await File(storedPath(hash)).readAsBytes(), bytes);
      final saved = await row(hash);
      expect(saved.path, storedPath(hash));
      expect(saved.uploaded, isFalse);
    });

    test('picking the same image twice gives one file and one row', () async {
      final bytes = [10, 20, 30, 40];

      final first = await store.save(await source(bytes, 'one.jpg'));
      final second = await store.save(await source(bytes, 'two.jpg'));

      expect(second, first);
      expect(storedFileNames(), [first]);
      expect((await allRows()).single.uploaded, isFalse);
    });

    test('different images get separate files and rows', () async {
      final a = await store.save(await source([1], 'a.jpg'));
      final b = await store.save(await source([2], 'b.jpg'));

      expect(a, isNot(b));
      expect(storedFileNames(), [a, b]..sort());
      expect(await allRows(), hasLength(2));
    });

    test('a missing source file throws and leaves nothing behind', () async {
      final missing = File(p.join(incoming.path, 'gone.jpg'));

      await expectLater(
        store.save(missing),
        throwsA(isA<FileSystemException>()),
      );

      expect(await allRows(), isEmpty);
      expect(storedFileNames(), isEmpty);
    });

    // The disk filled up or the app was killed during an earlier save.
    test('replaces a truncated file left by an interrupted save', () async {
      final bytes = [1, 2, 3, 4, 5, 6];
      final hash = hashOf(bytes);
      await leavePartialFile(hash, [1, 2]);

      await store.save(await source(bytes));

      expect(await File(storedPath(hash)).readAsBytes(), bytes);
    });

    test('an image that was already synced stays marked uploaded', () async {
      final bytes = [7, 7, 7];
      final hash = hashOf(bytes);
      await store.saveBytes(hash, bytes);

      final saved = await store.save(await source(bytes));

      expect(saved, hash);
      expect((await row(hash)).uploaded, isTrue);
      expect(await allRows(), hasLength(1));
    });
  });

  group('file and watchFile', () {
    test('returns the stored file, or null for an unknown hash', () async {
      final bytes = [1, 1, 2, 3, 5, 8];
      final hash = await store.save(await source(bytes));

      final file = await store.file(hash);

      expect(file!.path, storedPath(hash));
      expect(await file.readAsBytes(), bytes);
      expect(await store.file('0' * 64), isNull);
    });

    test('emits null, then the file once the image is saved', () async {
      final bytes = [4, 8, 15, 16, 23, 42];
      final hash = hashOf(bytes);
      final emissions = <String?>[];
      final sub = store
          .watchFile(hash)
          .map((f) => f?.path)
          .listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, isNull);

      await store.save(await source(bytes));
      await pumpEventQueue();
      expect(emissions.last, storedPath(hash));

      await sub.cancel();
    });

    // A pulled card can be on screen before its image has downloaded.
    test('emits the file once a synced image is downloaded', () async {
      final bytes = [2, 7, 1, 8];
      final hash = hashOf(bytes);
      final emissions = <String?>[];
      final sub = store
          .watchFile(hash)
          .map((f) => f?.path)
          .listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, isNull);

      await store.saveBytes(hash, bytes);
      await pumpEventQueue();
      expect(emissions.last, storedPath(hash));

      await sub.cancel();
    });
  });

  group('pendingUploads and markUploaded', () {
    test('lists picked images and leaves out downloaded ones', () async {
      final a = await store.save(await source([1], 'a.jpg'));
      final b = await store.save(await source([2], 'b.jpg'));
      await store.saveBytes(hashOf([3]), [3]);

      final pending = (await store.pendingUploads()).map((m) => m.hash);

      expect(pending.toList()..sort(), [a, b]..sort());
    });

    test('marking one image uploaded leaves the others pending', () async {
      final a = await store.save(await source([1], 'a.jpg'));
      final b = await store.save(await source([2], 'b.jpg'));

      await store.markUploaded(a);

      expect((await store.pendingUploads()).map((m) => m.hash), [b]);
      expect((await row(a)).uploaded, isTrue);
    });
  });

  group('saveBytes', () {
    test('stores the downloaded image and records it as uploaded', () async {
      final bytes = [1, 2, 3, 4, 5];
      final hash = hashOf(bytes);

      await store.saveBytes(hash, bytes);

      expect(await File(storedPath(hash)).readAsBytes(), bytes);
      final saved = await row(hash);
      expect(saved.path, storedPath(hash));
      expect(saved.uploaded, isTrue);
      expect(await store.pendingUploads(), isEmpty);
    });

    test('overwrites a partial file left by an interrupted download', () async {
      final bytes = [9, 9, 9, 9];
      final hash = hashOf(bytes);
      await leavePartialFile(hash, [9]);

      await store.saveBytes(hash, bytes);

      expect(await File(storedPath(hash)).readAsBytes(), bytes);
    });
  });
}
