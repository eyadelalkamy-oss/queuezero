import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Receives push notifications while the app is closed (Android only).
/// Supabase decides when to send; Firebase Cloud Messaging only delivers.
class Push {
  static bool _available = false;
  static StreamSubscription<String>? _refresh;

  /// True once the server can reach this phone.
  static bool registered = false;

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      // For example a phone without Google Play services.
      debugPrint('Push is not available: $e');
    }
  }

  static Future<void> register() async {
    if (!_available) return;

    try {
      final messaging = FirebaseMessaging.instance;

      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = messaging.onTokenRefresh.listen(_save);

      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _save(token);
    } catch (e) {
      debugPrint('Could not register for push: $e');
    }
  }

  static Future<void> _save(String token) async {
    try {
      await _db.rpc('save_push_token', params: {'new_token': token});
      registered = true;
    } catch (e) {
      debugPrint('Could not save the push token: $e');
    }
  }

  /// Signs out. The token is removed first, while the user is still known.
  static Future<void> signOut() async {
    if (_available) {
      await _refresh?.cancel();
      registered = false;
      try {
        await _db.rpc('clear_push_token').timeout(const Duration(seconds: 4));
      } catch (e) {
        debugPrint('Could not clear the push token: $e');
      }
    }

    // Local scope also works offline.
    await _db.auth.signOut(scope: SignOutScope.local);
  }
}
