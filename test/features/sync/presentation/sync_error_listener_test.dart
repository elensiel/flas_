import 'package:flas_/features/sync/presentation/sync_error_listener.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

void main() {
  Future<ProviderContainer> pumpListener(WidgetTester tester) async {
    await pumpApp(
      tester,
      const SyncErrorListener(child: Scaffold(body: SizedBox())),
    );
    return ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
  }

  testWidgets('shows a snackbar when a sync fails', (tester) async {
    final container = await pumpListener(tester);

    container.read(syncFailureProvider.notifier).report(StateError('boom'));
    await tester.pump();

    expect(find.textContaining('Sync failed: '), findsOneWidget);
  });

  testWidgets('a newer failure replaces the one on screen', (tester) async {
    final container = await pumpListener(tester);
    final notifier = container.read(syncFailureProvider.notifier);

    notifier.report(StateError('first'));
    await tester.pump();
    notifier.report(StateError('second'));
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('second'), findsOneWidget);
    expect(find.textContaining('first'), findsNothing);
  });

  testWidgets('shows nothing before any failure', (tester) async {
    await pumpListener(tester);

    expect(find.byType(SnackBar), findsNothing);
  });
}
