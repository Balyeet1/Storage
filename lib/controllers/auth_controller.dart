import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Estado de autenticação da app (necessário para o RLS do Supabase).
class AuthController extends ChangeNotifier {
  AuthController() {
    _sub = _supabase.auth.onAuthStateChange.listen((data) {
      user = data.session?.user;
      initializing = false;
      notifyListeners();
    });
    user = _supabase.auth.currentUser;
    initializing = false;
  }

  final SupabaseClient _supabase = Supabase.instance.client;
  late StreamSubscription<AuthState> _sub;

  bool initializing = true;
  User? user;

  bool get isLoggedIn => user != null;

  Future<void> signIn(String email, String password) async {
    await _supabase.auth.signInWithPassword(email: email, password: password);
    user = _supabase.auth.currentUser;
    notifyListeners();
  }

  Future<void> signUp(String email, String password) async {
    await _supabase.auth.signUp(email: email, password: password);
  }

  Future<void> signOut() async {
    await _supabase.auth.signOut();
    user = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
