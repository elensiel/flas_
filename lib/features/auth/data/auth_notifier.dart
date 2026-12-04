import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final authNotifierProvider = NotifierProvider<AuthNotifier, Session?>(
  AuthNotifier.new,
);

class AuthNotifier extends Notifier<Session?> {
  @override
  build() {
    final service = ref.watch(authServiceProvider);
    final subscription = service.sessionChanges.listen((s) => state = s);
    ref.onDispose(subscription.cancel);
    return service.currentSession;
  }
}
