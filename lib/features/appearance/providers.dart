import 'package:flas_/core/database/provider.dart';
import 'package:flas_/features/appearance/data/appearance_store.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final _logger = Logger("AppearanceNotifier");

final appearanceStoreProvider = Provider(
  (ref) => AppearanceStore(ref.watch(dbProvider)),
);

final initialAppearanceProvider = Provider<AppearanceSettings>(
  (_) => throw UnimplementedError(),
);

final appearanceProvider =
    NotifierProvider<AppearanceNotifier, AppearanceSettings>(
      AppearanceNotifier.new,
    );

class AppearanceNotifier extends Notifier<AppearanceSettings> {
  @override
  AppearanceSettings build() => ref.read(initialAppearanceProvider);

  void update(AppearanceSettings Function(AppearanceSettings) change) {
    state = change(state);
    _save(state);
  }

  Future<void> _save(AppearanceSettings settings) async {
    try {
      await ref.read(appearanceStoreProvider).save(settings);
    } catch (e, st) {
      _logger.warning('Could not save appearance.', e, st);
    }
  }
}
