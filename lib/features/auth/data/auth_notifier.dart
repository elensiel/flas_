import 'package:flas_/features/auth/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthNotifier extends Notifier<Session?> {
  @override
  build() {
    final service = ref.watch(authServiceProvider);

    final subscription = service.auth.onAuthStateChange.listen((event) async {
      final session = event.session;
      state = session;
    });
    ref.onDispose(subscription.cancel);

    return service.auth.currentSession;
  }
}
