import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/media/presentation/image_context_menu.dart';
import 'package:flas_/features/media/presentation/image_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../helpers/pump_app.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==';
const _phone = Size(400, 800);
const _tall = Size(800, 3000);
const _missing = 'Add text or an image';

class _FakePicker extends ImagePickerPlatform {
  final sources = <ImageSource>[];
  String? path;
  Object? error;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    if (error != null) throw error!;
    return path == null ? null : XFile(path!);
  }
}

class _Host extends StatefulWidget {
  const _Host({required this.initial, required this.changes});

  final String? initial;
  final List<String?> changes;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String? hash = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ImageField(
      hash: hash,
      heroTag: 'image',
      onChanged: (value) {
        widget.changes.add(value);
        setState(() => hash = value);
      },
    ),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
  await tester.pumpAndSettle();
}

// Saving needs real time for file work, and closing a page needs the test
// clock to advance.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await settle(tester, frames: 1);
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: 'timed out');
  await tester.pumpAndSettle();
}

Future<List<MediaFile>> _rows(WidgetTester tester, AppDatabase db) =>
    tester.runReal(() => db.select(db.mediaFiles).get());

Future<void> _openField(
  WidgetTester tester,
  AppDatabase db, {
  String? hash,
  List<String?>? changes,
}) async {
  await _rows(tester, db);
  await pumpApp(
    tester,
    _Host(initial: hash, changes: changes ?? []),
    db: db,
    surfaceSize: _phone,
  );
  await settle(tester);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory root;
  late _FakePicker picker;
  late ImagePickerPlatform originalPicker;

  final pickedBytes = base64Decode(_png);
  final pickedHash = sha256.convert(pickedBytes).toString();

  setUp(() {
    root = Directory.systemTemp.createTempSync('image_field_test_');
    final picked = File(p.join(root.path, 'picked.png'))
      ..writeAsBytesSync(pickedBytes);

    originalPicker = ImagePickerPlatform.instance;
    picker = _FakePicker()..path = picked.path;
    ImagePickerPlatform.instance = picker;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
  });

  tearDown(() {
    ImagePickerPlatform.instance = originalPicker;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    root.deleteSync(recursive: true);
  });

  Future<File> seedImage(
    WidgetTester tester,
    AppDatabase db, [
    List<int>? bytes,
  ]) async {
    final file = File(p.join(root.path, 'old.png'))
      ..writeAsBytesSync(bytes ?? pickedBytes);
    await tester.runReal(
      () => db
          .into(db.mediaFiles)
          .insert(MediaFilesCompanion.insert(hash: 'old', path: file.path)),
    );
    return file;
  }

  group('adding an image', () {
    for (final (label, source) in [
      ('Choose from library', ImageSource.gallery),
      ('Take photo', ImageSource.camera),
    ]) {
      testApp('$label stores it locally as pending', (tester, db) async {
        final changes = <String?>[];
        await _openField(tester, db, changes: changes);

        await _tap(tester, find.text('Add image'));
        await tester.tap(find.text(label));
        await _until(tester, () => changes.isNotEmpty);

        expect(picker.sources, [source]);
        expect(changes, [pickedHash]);
        final row = (await _rows(tester, db)).single;
        expect(row.hash, pickedHash);
        expect(row.uploaded, isFalse);
      });
    }

    testApp('cancelling the picker changes nothing', (tester, db) async {
      picker.path = null;
      final changes = <String?>[];
      await _openField(tester, db, changes: changes);

      await _tap(tester, find.text('Add image'));
      await _tap(tester, find.text('Choose from library'));

      expect(picker.sources, hasLength(1));
      expect(changes, isEmpty);
      expect(await _rows(tester, db), isEmpty);
    });

    testApp('dismissing the sheet does not open the picker', (
      tester,
      db,
    ) async {
      await _openField(tester, db);
      await _tap(tester, find.text('Add image'));

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.text('Take photo'), findsNothing);
      expect(picker.sources, isEmpty);
    });

    testApp('a denied permission shows a message', (tester, db) async {
      picker.error = PlatformException(code: 'camera_access_denied');
      final changes = <String?>[];
      await _openField(tester, db, changes: changes);

      await _tap(tester, find.text('Add image'));
      await _tap(tester, find.text('Take photo'));

      expect(find.byType(SnackBar), findsOneWidget);
      expect(changes, isEmpty);
    });
  });

  group('an existing image', () {
    for (final label in ['Choose from library', 'Take photo']) {
      testApp('$label replaces it', (tester, db) async {
        await seedImage(tester, db);
        final changes = <String?>[];
        await _openField(tester, db, hash: 'old', changes: changes);

        await _tap(tester, find.byType(Image));
        await tester.tap(find.text(label));
        await _until(tester, () => changes.isNotEmpty);

        expect(changes, [pickedHash]);
      });
    }

    testApp('Remove photo clears it without opening the picker', (
      tester,
      db,
    ) async {
      await seedImage(tester, db);
      final changes = <String?>[];
      await _openField(tester, db, hash: 'old', changes: changes);

      await _tap(tester, find.byType(Image));
      await _tap(tester, find.text('Remove photo'));

      expect(changes, [null]);
      expect(picker.sources, isEmpty);
      expect(find.text('Add image'), findsOneWidget);
    });

    testApp('tapping outside the menu keeps it', (tester, db) async {
      await seedImage(tester, db);
      final changes = <String?>[];
      await _openField(tester, db, hash: 'old', changes: changes);
      await _tap(tester, find.byType(Image));

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(ImageContextMenu), findsNothing);
      expect(changes, isEmpty);
    });

    testApp('cancelling a replacement keeps it', (tester, db) async {
      await seedImage(tester, db);
      picker.path = null;
      final changes = <String?>[];
      await _openField(tester, db, hash: 'old', changes: changes);

      await _tap(tester, find.byType(Image));
      await _tap(tester, find.text('Choose from library'));

      expect(changes, isEmpty);
      expect(find.byType(Image), findsOneWidget);
    });

    // A pulled card can be opened offline before its image has downloaded.
    testApp('a missing image shows a placeholder that does nothing', (
      tester,
      db,
    ) async {
      await _openField(tester, db, hash: 'not-downloaded');

      await tester.tap(find.byType(ImageField), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNothing);
      expect(find.byType(ImageContextMenu), findsNothing);
      expect(find.text('Add image'), findsNothing);
    });

    testApp('the menu fits with a tall image', (tester, db) async {
      final bytes = await tester.runReal(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(Colors.red, BlendMode.src);
        final image = await recorder.endRecording().toImage(100, 400);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      final file = await seedImage(tester, db, bytes);

      // Decoded up front so the menu lays out with the real image size.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.runAsync(
        () => precacheImage(
          FileImage(file),
          tester.element(find.byType(SizedBox)),
        ),
      );
      await _openField(tester, db, hash: 'old');

      await _tap(tester, find.byType(Image));

      expect(find.text('Remove photo').hitTestable(), findsOneWidget);
    });
  });

  group('in the deck builder', () {
    testApp('an added image clears the error and saves offline', (
      tester,
      db,
    ) async {
      await _rows(tester, db);
      await pumpApp(
        tester,
        const DeckBuilderPage(deckId: null),
        db: db,
        surfaceSize: _tall,
        asPushedRoute: true,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Pets',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Definition'),
        'a cat',
      );
      await _tap(tester, find.byIcon(AppIcons.rounded.save));
      expect(find.text(_missing), findsOneWidget);

      await _tap(tester, find.text('Add image').first);
      await tester.tap(find.text('Choose from library'));
      await _until(tester, () => find.text('Add image').evaluate().length == 1);
      expect(find.text(_missing), findsNothing);

      await tester.tap(find.byIcon(AppIcons.rounded.save));
      await _until(
        tester,
        () => find.byType(DeckBuilderPage).evaluate().isEmpty,
      );

      final card = await tester.runReal(() => db.select(db.cards).getSingle());
      expect(card.termImage, pickedHash);
      expect(card.termText, isNull);
    });

    testApp('removing the only content of a side blocks saving', (
      tester,
      db,
    ) async {
      await seedImage(tester, db);
      final deckId = await tester.runReal(() async {
        final id = await DeckRepository(db: db).createDeck('Pets', null);
        await CardRepository(db: db).createCard(
          id,
          position: 0,
          termImage: 'old',
          definitionText: 'a cat',
        );
        return id;
      });
      await pumpApp(
        tester,
        DeckBuilderPage(deckId: deckId),
        db: db,
        surfaceSize: _tall,
        asPushedRoute: true,
      );
      await pumpUntilFound(tester, find.byType(Image));
      await tester.pumpAndSettle();

      await _tap(tester, find.byType(Image));
      await _tap(tester, find.text('Remove photo'));
      await _tap(tester, find.byIcon(AppIcons.rounded.save));

      expect(find.text(_missing), findsOneWidget);
      final card = await tester.runReal(() => db.select(db.cards).getSingle());
      expect(card.termImage, 'old');
    });
  });
}
