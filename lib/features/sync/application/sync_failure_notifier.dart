import 'package:flutter_riverpod/flutter_riverpod.dart';

class SyncFailure {
  const SyncFailure(this.error);

  final Object error;
}

class SyncFailureNotifier extends Notifier<SyncFailure?> {
  @override
  build() => null;

  void report(Object error) => state = SyncFailure(error);
}
