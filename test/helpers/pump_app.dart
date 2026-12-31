import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/core/theme/app_theme.dart';
import 'package:flas_/core/theme/motion.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flas_/features/sync/application/sync_service.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const pumpAppRootKey = Key('pumpApp.root');

// Stands in for an offline device: nothing is ever sent or received.
class FakeSyncService implements SyncService {
  int triggers = 0;

  @override
  Future<void> trigger() async {
    triggers++;
  }

  @override
  Future<void> sync() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppDatabase createTestDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

Future<void> pumpApp(
  WidgetTester tester,
  Widget home, {
  AppDatabase? db,
  SyncService? sync,
  AppearanceSettings appearance = const AppearanceSettings(),
  List<Override> overrides = const [],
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
        syncServiceProvider.overrideWithValue(sync ?? FakeSyncService()),
        initialAppearanceProvider.overrideWithValue(appearance),
        if (db != null) dbProvider.overrideWithValue(db),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.build(
          brightness: Brightness.light,
          icons: appearance.iconSet.icons,
          motion: AppMotion(scale: appearance.motion.scale),
        ),
        home: asPushedRoute ? _PushedHome(child: home) : home,
      ),
    ),
  );

  if (asPushedRoute) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
}

// The tree is unmounted before closing: drift schedules a zero-length timer
// when a stream is cancelled, and a pending timer fails the test.
Future<void> disposeApp(WidgetTester tester, [AppDatabase? db]) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 100));
  if (db != null) {
    await tester.runAsync(() => db.close().timeout(const Duration(seconds: 5)));
  }
}

void testApp(
  String description,
  Future<void> Function(WidgetTester tester, AppDatabase db) body, {
  Timeout? timeout,
}) {
  testWidgets(description, (tester) async {
    final db = createTestDatabase();
    try {
      await body(tester, db);
    } finally {
      await disposeApp(tester, db);
    }
  }, timeout: timeout);
}

// Gives real async work, such as drift streams, time to deliver between
// frames. Use it instead of pumpAndSettle on screens with an endless spinner.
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
  // testWidgets runs in fake time, so database and file work must go through
  // here. The timeout turns a hang into a failure.
  Future<T> runReal<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 10),
  }) async => (await runAsync<T>(() => action().timeout(timeout))) as T;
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
