import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final authServiceProvider = Provider(
  (ref) => AuthService(Supabase.instance.client.auth),
);

class AuthService {
  AuthService(this._auth);

  final GoTrueClient _auth;

  Session? get currentSession => _auth.currentSession;
  Stream<Session?> get sessionChanges =>
      _auth.onAuthStateChange.map((s) => s.session);

  Future<bool> register(String email, String password) async {
    final res = await _auth.signUp(email: email.trim(), password: password);
    return res.session != null;
  }

  Future<void> signIn(String email, String password) async =>
      await _auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on AuthException {
      // The local session is cleared before the server call, so a failure
      // here only means the refresh token was not revoked remotely.
      if (_auth.currentSession != null) rethrow;
    }
  }

  Future<void> verifyPassword(String password) async {
    final email = _auth.currentUser?.email;
    if (email == null) throw AuthException('Not signed in');
    await _auth.signInWithPassword(email: email, password: password);
  }

  // Returns `true` if the new address must be confirmed before it applies.
  Future<bool> changeEmail(String newEmail) async {
    final res = await _auth.updateUser(UserAttributes(email: newEmail.trim()));
    return res.user?.newEmail != null;
  }

  Future<void> changePassword(String newPassword) async =>
      await _auth.updateUser(UserAttributes(password: newPassword));
}
