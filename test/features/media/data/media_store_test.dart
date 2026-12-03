import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/media/data/media_store.dart';
import 'package:flutter/foundation.dart' show listEquals;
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

  // ---------------------------------------------------------------- helpers

  String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

  String storedPath(String hash) => p.join(docs.path, 'media', hash);

  Future<File> source(List<int> bytes, [String name = 'picked.jpg']) async {
    final file = File(p.join(incoming.path, name));
    await file.writeAsBytes(bytes);
    return file;
  }

  Future<List<MediaFile>> allRows() => db.select(db.mediaFiles).get();

  Future<MediaFile> row(String hash) =>
      (db.select(db.mediaFiles)..where((m) => m.hash.equals(hash))).getSingle();

  List<String> storedFileNames() {
    final dir = Directory(p.join(docs.path, 'media'));
    if (!dir.existsSync()) return [];
    return dir.listSync().map((e) => p.basename(e.path)).toList()..sort();
  }

  // -------------------------------------------------------------------- save

  group('save', () {
    test('returns the sha256 of the content', () async {
      final hash = await store.save(await source(utf8.encode('hello')));
      expect(
        hash,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
    });

    test(
      'copies the bytes to media/<hash> and records a pending row',
      () async {
        final bytes = List<int>.generate(1000, (i) => i % 256);
        final hash = await store.save(await source(bytes));

        expect(await File(storedPath(hash)).readAsBytes(), bytes);

        final saved = await row(hash);
        expect(saved.path, storedPath(hash));
        expect(saved.uploaded, isFalse);
      },
    );

    test('creates the media directory on first use and reuses it', () async {
      expect(Directory(p.join(docs.path, 'media')).existsSync(), isFalse);

      await store.save(await source([1, 2, 3], 'a.jpg'));
      await store.save(await source([4, 5, 6], 'b.jpg'));

      expect(Directory(p.join(docs.path, 'media')).existsSync(), isTrue);
      expect(storedFileNames(), hasLength(2));
    });

    test('saving identical content twice gives one file and one row', () async {
      final bytes = [10, 20, 30, 40];
      final first = await store.save(await source(bytes, 'one.jpg'));
      final second = await store.save(await source(bytes, 'two.jpg'));

      expect(second, first);
      expect(storedFileNames(), [first]);
      expect(await allRows(), hasLength(1));
    });

    test(
      'different content gets different hashes and separate files',
      () async {
        final a = await store.save(await source([1], 'a.jpg'));
        final b = await store.save(await source([2], 'b.jpg'));

        expect(a, isNot(b));
        expect(storedFileNames(), ([a, b]..sort()));
        expect(await allRows(), hasLength(2));
      },
    );

    test('handles a multi-megabyte image unchanged', () async {
      final bytes = Uint8List(5 * 1024 * 1024);
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = (i * 31) % 256;
      }

      final hash = await store.save(await source(bytes, 'big.jpg'));

      expect(hash, hashOf(bytes));
      final stored = await File(storedPath(hash)).readAsBytes();
      expect(listEquals(stored, bytes), isTrue);
    });

    test('a missing source file throws and leaves no row behind', () async {
      final missing = File(p.join(incoming.path, 'gone.jpg'));

      await expectLater(
        store.save(missing),
        throwsA(isA<FileSystemException>()),
      );

      expect(await allRows(), isEmpty);
      expect(storedFileNames(), isEmpty);
    });

    // Sync scenario: the image was already downloaded and marked uploaded.
    test(
      'saving content that was already synced keeps it marked uploaded',
      () async {
        final bytes = [7, 7, 7];
        final hash = hashOf(bytes);
        await store.saveBytes(hash, bytes);

        final saved = await store.save(await source(bytes));

        expect(saved, hash);
        expect((await row(hash)).uploaded, isTrue);
        expect(await allRows(), hasLength(1));
        expect(storedFileNames(), [hash]);
      },
    );
  });

  // --------------------------------------------------------------- saveBytes

  group('saveBytes', () {
    test('writes media/<hash> and records an uploaded row', () async {
      final bytes = [1, 2, 3, 4, 5];
      final hash = hashOf(bytes);

      await store.saveBytes(hash, bytes);

      expect(await File(storedPath(hash)).readAsBytes(), bytes);
      final saved = await row(hash);
      expect(saved.path, storedPath(hash));
      expect(saved.uploaded, isTrue);
    });

    test('calling it twice for the same hash keeps one row', () async {
      final bytes = [9, 9, 9];
      final hash = hashOf(bytes);

      await store.saveBytes(hash, bytes);
      await store.saveBytes(hash, bytes);

      expect(await allRows(), hasLength(1));
      expect(storedFileNames(), [hash]);
      expect(await File(storedPath(hash)).readAsBytes(), bytes);
    });

    test('does not appear in pendingUploads', () async {
      final bytes = [3, 3, 3];
      await store.saveBytes(hashOf(bytes), bytes);

      expect(await store.pendingUploads(), isEmpty);
    });

    test(
      'a download of content that is also pending locally leaves it pending',
      () async {
        // The local row wins (insertOrIgnore), so the next upload pass still
        // sends it. That is harmless but worth knowing.
        final bytes = [5, 5];
        final hash = await store.save(await source(bytes));

        await store.saveBytes(hash, bytes);

        expect((await row(hash)).uploaded, isFalse);
        expect(await allRows(), hasLength(1));
      },
    );
  });

  // -------------------------------------------------------------------- file

  group('file', () {
    test('returns the stored file for a known hash', () async {
      final bytes = [1, 1, 2, 3, 5, 8];
      final hash = await store.save(await source(bytes));

      final file = await store.file(hash);

      expect(file, isNotNull);
      expect(file!.path, storedPath(hash));
      expect(await file.readAsBytes(), bytes);
    });

    test('returns null for an unknown hash', () async {
      expect(await store.file('0' * 64), isNull);
    });
  });

  // --------------------------------------------------------------- watchFile

  group('watchFile', () {
    test('emits null for an unknown hash', () async {
      expect(await store.watchFile('0' * 64).first, isNull);
    });

    test('emits the file once the image is saved', () async {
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

  // ----------------------------------------------------------- pendingUploads

  group('pendingUploads', () {
    test('is empty when nothing was saved', () async {
      expect(await store.pendingUploads(), isEmpty);
    });

    test('lists every locally saved image that is not uploaded yet', () async {
      final a = await store.save(await source([1], 'a.jpg'));
      final b = await store.save(await source([2], 'b.jpg'));

      final pending = (await store.pendingUploads()).map((m) => m.hash);

      expect(pending.toList()..sort(), [a, b]..sort());
    });

    test('excludes images that were synced down', () async {
      final local = await store.save(await source([1]));
      await store.saveBytes(hashOf([2]), [2]);

      final pending = await store.pendingUploads();

      expect(pending.map((m) => m.hash), [local]);
    });
  });

  // ------------------------------------------------------------- markUploaded

  group('markUploaded', () {
    test('removes only that image from pendingUploads', () async {
      final a = await store.save(await source([1], 'a.jpg'));
      final b = await store.save(await source([2], 'b.jpg'));

      await store.markUploaded(a);

      expect((await store.pendingUploads()).map((m) => m.hash), [b]);
      expect((await row(a)).uploaded, isTrue);
      expect((await row(b)).uploaded, isFalse);
    });

    test('is idempotent', () async {
      final hash = await store.save(await source([1]));

      await store.markUploaded(hash);
      await store.markUploaded(hash);

      expect((await row(hash)).uploaded, isTrue);
      expect(await store.pendingUploads(), isEmpty);
    });

    test('an unknown hash does nothing and does not throw', () async {
      final hash = await store.save(await source([1]));

      await store.markUploaded('0' * 64);

      expect((await row(hash)).uploaded, isFalse);
      expect(await allRows(), hasLength(1));
    });

    test('does not touch the stored file or its path', () async {
      final bytes = [6, 6, 6];
      final hash = await store.save(await source(bytes));

      await store.markUploaded(hash);

      expect((await row(hash)).path, storedPath(hash));
      expect(await File(storedPath(hash)).readAsBytes(), bytes);
    });
  });
}
