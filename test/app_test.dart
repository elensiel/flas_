import 'dart:async';

import 'package:flas_/app.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flas_/main_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSession extends Mock implements Session {}

class _MockUser extends Mock implements User {}

// A sync waiting on a network that never answers.
class _StuckSync extends FakeSyncService {
  @override
  Future<void> trigger() {
    super.trigger();
    return Completer<void>().future;
  }
}

void main() {
  late _MockAuthService auth;
  late StreamController<Session?> sessions;
  late FakeSyncService sync;

  Session signedIn() {
    final user = _MockUser();
    when(() => user.email).thenReturn('me@x.com');
    final session = _MockSession();
    when(() => session.user).thenReturn(user);
    return session;
  }

  setUp(() {
    auth = _MockAuthService();
    sessions = StreamController<Session?>.broadcast();
    sync = FakeSyncService();
    when(() => auth.sessionChanges).thenAnswer((_) => sessions.stream);
    when(() => auth.currentSession).thenReturn(null);
  });

  tearDown(() {
    sessions.close();
  });

  Future<void> finish(WidgetTester tester) async {
    await settle(tester);
    await tester.pumpAndSettle();
  }

  Future<void> launch(
    WidgetTester tester,
    AppDatabase db, {
    AppearanceSettings appearance = const AppearanceSettings(),
  }) async {
    // Opens the database in real time, before the app subscribes to it.
    await tester.runReal(() => db.select(db.decks).get());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          syncServiceProvider.overrideWithValue(sync),
          authServiceProvider.overrideWithValue(auth),
          initialAppearanceProvider.overrideWithValue(appearance),
        ],
        child: const MainApp(),
      ),
    );
    await finish(tester);
  }

  Future<void> seedDeck(WidgetTester tester, AppDatabase db) =>
      tester.runReal(() => DeckRepository(db: db).createDeck('Spanish', null));

  ThemeData theme(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(MainShell)));

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MainShell)));

  testApp('an offline launch shows local decks while sync is stuck', (
    tester,
    db,
  ) async {
    final session = signedIn();
    when(() => auth.currentSession).thenReturn(session);
    sync = _StuckSync();
    await seedDeck(tester, db);

    await launch(tester, db);

    expect(find.text('Spanish'), findsOneWidget);
    expect(sync.triggers, 1);
  });

  testApp('a failed sync shows a message and keeps the decks', (
    tester,
    db,
  ) async {
    await seedDeck(tester, db);
    await launch(tester, db);

    container(tester)
        .read(syncFailureProvider.notifier)
        .report(TimeoutException('offline'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No connection.'), findsOneWidget);
    expect(find.text('Spanish'), findsOneWidget);
  });

  testApp('returning to the app syncs again', (tester, db) async {
    await launch(tester, db);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(sync.triggers, 1);

    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await finish(tester);

    expect(sync.triggers, 2);
  });

  testApp('signing in syncs and signing out does not', (tester, db) async {
    await launch(tester, db);

    sessions.add(signedIn());
    await finish(tester);
    expect(sync.triggers, 2);

    sessions.add(null);
    await finish(tester);
    expect(sync.triggers, 2);
  });

  testApp('saved appearance applies from the first screen', (tester, db) async {
    await launch(
      tester,
      db,
      appearance: const AppearanceSettings(
        themeMode: .dark,
        fontId: 'system',
        iconSet: .outlined,
      ),
    );

    expect(theme(tester).brightness, Brightness.dark);
    expect(theme(tester).textTheme.bodyMedium?.fontFamily, isNot('Fredoka'));
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(AppIcons.outlined.style),
      ),
      findsWidgets,
    );
  });

  testApp('an appearance change reaches the whole app', (tester, db) async {
    await launch(tester, db);
    expect(theme(tester).brightness, Brightness.light);

    container(tester)
        .read(appearanceProvider.notifier)
        .update((s) => s.copyWith(themeMode: .dark));
    await finish(tester);

    expect(theme(tester).brightness, Brightness.dark);
  });
}
