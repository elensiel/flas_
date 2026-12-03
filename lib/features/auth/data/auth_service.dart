import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  SupabaseClient get client => Supabase.instance.client;
  GoTrueClient get auth => client.auth;

  Future<bool> register(String email, String password) async {
    final res = await auth.signUp(email: email.trim(), password: password);
    return res.session != null;
  }

  Future<void> signIn(String email, String password) async =>
      await auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() async => await auth.signOut();

  String? getCurrentUserEmail() => auth.currentSession?.user.email;
}
