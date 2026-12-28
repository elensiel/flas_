import 'package:flas_/app.dart';
import 'package:flas_/core/constants.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/core/logging.dart';
import 'package:flas_/features/appearance/data/appearance_store.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase();

  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    throw StateError(
      'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY.'
      'Pass them with --dart-define.',
    );
  }

  initLogging();
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  final appearance = await AppearanceStore(db).load();

  runApp(
    ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialAppearanceProvider.overrideWithValue(appearance),
      ],
      child: MainApp(),
    ),
  );
}
