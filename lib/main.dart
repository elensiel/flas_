import 'package:flas_/app.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/core/logging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase();

  initLogging();

  runApp(
    ProviderScope(
      overrides: [dbProvider.overrideWithValue(db)],
      child: MainApp(),
    ),
  );
}
