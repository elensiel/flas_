import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/core/theme/app_theme.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Key of the placeholder page under a widget pumped with `asPushedRoute`.
const pumpAppRootKey = Key('pumpApp.root');

/// A fresh in-memory database. Close it with [disposeApp] or let [testApp]
/// do it.
AppDatabase createTestDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

/// Pumps [home] inside the same wrapper the real app uses: a [ProviderScope]
/// and a [MaterialApp] with [AppTheme], so `context.icons` works.
///
/// - [db] overrides `dbProvider`. Leave it null for widgets that don't touch
///   the database.
/// - [overrides] are applied after [db], so they can replace any provider.
/// - [asPushedRoute] pushes [home] on top of a placeholder page, so code that
///   calls `Navigator.pop` has somewhere to return to. The placeholder is
///   found with [pumpAppRootKey].
/// - [surfaceSize] changes the test window size and restores it afterwards.
Future<void> pumpApp(
  WidgetTester tester,
  Widget home, {
  AppDatabase? db,
  List<Override> overrides = const [],
  Brightness brightness = Brightness.light,
  AppIcons icons = AppIcons.rounded,
  List<NavigatorObserver> navigatorObservers = const [],
  bool asPushedRoute = false,
  Size? surfaceSize,
}) async {
  if (surfaceSize != null) {
    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (db != null) dbProvider.overrideWithValue(db),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.build(brightness: brightness, icons: icons),
        navigatorObservers: navigatorObservers,
        home: asPushedRoute ? _PushedHome(child: home) : home,
      ),
    ),
  );

  if (asPushedRoute) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Unmounts the widget tree, then closes [db].
///
/// Unmount first: drift schedules timers when its streams are cancelled, and
/// Flutter fails the test if timers are still pending when it finishes.
Future<void> disposeApp(WidgetTester tester, [AppDatabase? db]) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // Drift removes a cancelled stream on a zero-length timer created in fake
  // time, so pump once more to let it fire before the database closes.
  await tester.pump(const Duration(milliseconds: 100));
  if (db != null) {
    await tester.runAsync(() => db.close().timeout(const Duration(seconds: 5)));
  }
}

/// A `testWidgets` that creates an in-memory database, passes it to [body],
/// and always unmounts the tree and closes the database afterwards.
void testApp(
  String description,
  Future<void> Function(WidgetTester tester, AppDatabase db) body, {
  Timeout? timeout,
  Object? skip,
}) {
  testWidgets(
    description,
    (tester) async {
      final db = createTestDatabase();
      try {
        await body(tester, db);
      } finally {
        await disposeApp(tester, db);
      }
    },
    timeout: timeout,
    skip: skip != null,
  );
}

/// Pumps [frames] frames, giving real async work such as drift streams a
/// moment to deliver between them. Use it instead of `pumpAndSettle` on
/// screens with an endless spinner.
Future<void> settle(
  WidgetTester tester, {
  int frames = 3,
  Duration realDelay = const Duration(milliseconds: 20),
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(() => Future<void>.delayed(realDelay));
    await tester.pump();
  }
}

/// Pumps until [finder] matches something, or fails after [timeout].
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Timed out waiting for $finder');
    }
    await settle(tester, frames: 1);
  }
}

extension RealAsyncTester on WidgetTester {
  /// Runs [action] in real time. `testWidgets` uses fake time, so database
  /// and file work has to go through this. Fails instead of hanging.
  Future<T> runReal<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 10),
  }) async => (await runAsync<T>(() => action().timeout(timeout))) as T;

  /// `pumpAndSettle` that gives up after 5 seconds of fake time instead of 10
  /// minutes.
  Future<void> settleFast() => pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
}

class _PushedHome extends StatefulWidget {
  const _PushedHome({required this.child});

  final Widget child;

  @override
  State<_PushedHome> createState() => _PushedHomeState();
}

class _PushedHomeState extends State<_PushedHome> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => widget.child));
    });
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: SizedBox.shrink(key: pumpAppRootKey));
}
