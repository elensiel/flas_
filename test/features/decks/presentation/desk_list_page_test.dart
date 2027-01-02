import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/decks/presentation/deck_list_page.dart';
import 'package:flas_/features/study/presentation/study_session_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

const _empty = 'No decks yet.';
const _noMatch = 'No matching decks.';

Finder get _confirmDelete => find.widgetWithText(TextButton, 'Delete');

Future<String> _seed(
  WidgetTester tester,
  AppDatabase db,
  String name, {
  String? description,
  int cards = 0,
}) => tester.runReal(() async {
  final id = await DeckRepository(db: db).createDeck(name, description);
  for (var i = 0; i < cards; i++) {
    await CardRepository(db: db).createCard(
      id,
      position: i,
      termText: 'term $i',
      definitionText: 'definition $i',
    );
  }
  return id;
});

Future<void> _finish(WidgetTester tester) async {
  await settle(tester);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  AppDatabase db, {
  FakeSyncService? sync,
  Size? size,
}) async {
  // Opens the database in real time, before the page subscribes to it.
  await tester.runReal(() => db.select(db.decks).get());
  await pumpApp(
    tester,
    const DeckListPage(),
    db: db,
    sync: sync,
    surfaceSize: size,
  );
  await _finish(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _finish(tester);
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

// Stands in for a pulled tombstone removing the only deck on screen.
Future<void> _removeBySync(
  WidgetTester tester,
  AppDatabase db,
  String id,
) async {
  await tester.runReal(() => DeckRepository(db: db).deleteDeck(id));
  await pumpUntilFound(tester, find.text(_empty));
}

void main() {
  group('list', () {
    testApp('shows the empty state with no decks', (tester, db) async {
      await _open(tester, db);

      expect(find.text(_empty), findsOneWidget);
    });

    testApp('both create buttons open a new deck offline', (tester, db) async {
      await _open(tester, db);

      for (final button in [
        find.text('Create'),
        find.byIcon(AppIcons.rounded.create),
      ]) {
        await _tap(tester, button);
        expect(find.byType(DeckBuilderPage), findsOneWidget);

        await _tap(tester, find.byTooltip('Back'));
      }
    });

    testApp('shows each deck with its card count', (tester, db) async {
      await _seed(tester, db, 'None');
      await _seed(tester, db, 'One', cards: 1);
      await _seed(tester, db, 'Two', description: 'About two', cards: 2);

      await _open(tester, db);

      expect(find.text('0 cards'), findsOneWidget);
      expect(find.text('1 card'), findsOneWidget);
      expect(find.text('2 cards'), findsOneWidget);
      expect(find.text('About two'), findsOneWidget);
    });

    testApp('long text fits on a narrow screen', (tester, db) async {
      await _seed(
        tester,
        db,
        'A very long deck name ' * 10,
        description: 'A very long description ' * 20,
        cards: 1,
      );

      await _open(tester, db, size: const Size(320, 640));

      expect(find.text('1 card'), findsOneWidget);
    });

    testApp('shows changes written by a sync', (tester, db) async {
      final id = await _seed(tester, db, 'Old name');
      await _open(tester, db);

      await tester.runReal(
        () => db.transaction(() async {
          final repo = DeckRepository(db: db);
          await repo.updateDeck(id, 'New name', null);
          await repo.createDeck('From another device', null);
        }),
      );
      await _finish(tester);

      expect(find.text('New name'), findsOneWidget);
      expect(find.text('From another device'), findsOneWidget);
      expect(find.text('Old name'), findsNothing);
    });

    testApp('pull to refresh syncs, with or without decks', (tester, db) async {
      final sync = FakeSyncService();
      await _open(tester, db, sync: sync);

      await tester.fling(find.text(_empty), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(sync.triggers, 1);

      await _seed(tester, db, 'Spanish');
      await _finish(tester);
      await tester.fling(find.text('Spanish'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(sync.triggers, 2);
    });
  });

  group('search', () {
    Future<void> openSearch(WidgetTester tester, AppDatabase db) async {
      await _seed(tester, db, 'Spanish');
      await _seed(tester, db, 'Biology', description: 'Cells and DNA');
      await _seed(tester, db, 'C++ (basics)');
      await _open(tester, db);
      await _tap(tester, find.byIcon(AppIcons.rounded.search));
    }

    testApp('matches the name or the description', (tester, db) async {
      await openSearch(tester, db);

      await _search(tester, 'span');
      expect(find.text('Spanish'), findsOneWidget);
      expect(find.text('Biology'), findsNothing);

      await _search(tester, 'dna');
      expect(find.text('Biology'), findsOneWidget);
      expect(find.text('Spanish'), findsNothing);
    });

    testApp('treats special characters as plain text', (tester, db) async {
      await openSearch(tester, db);

      await _search(tester, 'c++ (');

      expect(find.text('C++ (basics)'), findsOneWidget);
      expect(find.text('Spanish'), findsNothing);
    });

    testApp('says when nothing matches', (tester, db) async {
      await openSearch(tester, db);

      await _search(tester, 'zzz');

      expect(find.text(_noMatch), findsOneWidget);
      expect(find.text(_empty), findsNothing);
    });

    testApp('clearing or closing shows every deck again', (tester, db) async {
      await openSearch(tester, db);

      await _search(tester, 'span');
      await _tap(tester, find.byIcon(AppIcons.rounded.clear));
      expect(find.text('Biology'), findsOneWidget);

      await _search(tester, 'span');
      await _tap(tester, find.byIcon(AppIcons.rounded.arrowBack));
      expect(find.text('Biology'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('tile actions', () {
    testApp('Study opens the deck offline', (tester, db) async {
      await _seed(tester, db, 'Spanish', cards: 1);
      await _open(tester, db);

      await _tap(tester, find.text('Spanish'));
      await _tap(tester, find.text('Study'));

      expect(find.byType(StudySessionPage), findsOneWidget);
      expect(find.text('term 0'), findsOneWidget);
    });

    testApp('Edit opens the deck offline', (tester, db) async {
      await _seed(tester, db, 'Spanish', cards: 1);
      await _open(tester, db);

      await _tap(tester, find.text('Spanish'));
      await _tap(tester, find.text('Edit'));

      expect(find.byType(DeckBuilderPage), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Spanish'), findsOneWidget);
    });

    testApp('cancelling a delete keeps the deck', (tester, db) async {
      await _seed(tester, db, 'Spanish', cards: 1);
      final sync = FakeSyncService();
      await _open(tester, db, sync: sync);

      await _tap(tester, find.text('Spanish'));
      await _tap(tester, find.text('Delete'));
      await _tap(tester, find.text('Cancel'));

      expect(find.text('Spanish'), findsOneWidget);
      final deck = await tester.runReal(() => db.select(db.decks).getSingle());
      expect(deck.deletedAt, isNull);
      expect(sync.triggers, 0);
    });

    testApp('confirming tombstones only that deck and its cards', (
      tester,
      db,
    ) async {
      final id = await _seed(tester, db, 'Spanish', cards: 2);
      await _seed(tester, db, 'Biology');
      final sync = FakeSyncService();
      await _open(tester, db, sync: sync);

      await _tap(tester, find.text('Spanish'));
      await _tap(tester, find.text('Delete'));
      await _tap(tester, _confirmDelete);

      expect(find.text('Spanish'), findsNothing);
      expect(find.text('Biology'), findsOneWidget);
      final decks = await tester.runReal(() => db.select(db.decks).get());
      for (final deck in decks) {
        expect(deck.deletedAt != null, deck.id == id, reason: deck.name);
      }
      final cards = await tester.runReal(() => db.select(db.cards).get());
      expect(cards.every((c) => c.deletedAt != null && c.dirty), isTrue);
      expect(sync.triggers, 1);
    });
  });

  group('a sync removes the deck while it is in use', () {
    for (final action in ['Study', 'Edit', 'Delete']) {
      testApp('$action from the open sheet just closes it', (tester, db) async {
        final id = await _seed(tester, db, 'Spanish', cards: 1);
        await _open(tester, db);
        await _tap(tester, find.text('Spanish'));
        await _removeBySync(tester, db, id);

        await _tap(tester, find.text(action));

        expect(find.text(action), findsNothing);
        expect(find.byType(StudySessionPage), findsNothing);
        expect(find.byType(DeckBuilderPage), findsNothing);
        expect(find.text('Delete deck?'), findsNothing);
      });
    }

    testApp('confirming the open delete dialog closes it', (tester, db) async {
      final id = await _seed(tester, db, 'Spanish');
      await _open(tester, db);
      await _tap(tester, find.text('Spanish'));
      await _tap(tester, find.text('Delete'));
      await _removeBySync(tester, db, id);

      await _tap(tester, _confirmDelete);

      expect(find.text('Delete deck?'), findsNothing);
    });
  });
}
