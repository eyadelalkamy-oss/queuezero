import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Receives push notifications while the app is closed (Android only).
/// Supabase decides when to send; Firebase Cloud Messaging only delivers.
class Push {
  static bool _available = false;
  static StreamSubscription<String>? _refresh;

  /// True once the server can reach this phone.
  static bool registered = false;

  /// Why the phone could not be registered, or null.
  static final problem = ValueNotifier<String?>(null);

  static bool _busy = false;

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      _report(e);
    }
  }

  /// Saves this phone's token. Google's service often needs a second try on
  /// a fresh install, so failures are retried before the user is told.
  static Future<void> register() async {
    if (!_available || _busy || registered) return;

    _busy = true;
    problem.value = null;

    try {
      final messaging = FirebaseMessaging.instance;

      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = messaging.onTokenRefresh.listen(
        (token) => _save(token).catchError(_report),
      );

      for (var attempt = 1;
          !registered && _db.auth.currentUser != null;
          attempt++) {
        try {
          // ignore: deprecated_member_use
          final token = await messaging.getToken().timeout(
                const Duration(seconds: 20),
              );
          if (token == null) throw Exception('No token received');
          await _save(token);
        } catch (_) {
          if (attempt == 3) rethrow;
          await Future<void>.delayed(Duration(seconds: 4 * attempt));
        }
      }
    } catch (e) {
      _report(await _failureReason() ?? e);
    } finally {
      _busy = false;
    }
  }

  static Future<void> _save(String token) async {
    // Signed out while waiting for Google.
    if (_db.auth.currentUser == null) return;

    await _db.rpc('save_push_token', params: {'new_token': token});
    registered = true;
    problem.value = null;
  }

  static Future<String?> _failureReason() async {
    try {
      return await const MethodChannel('queuezero/push')
          .invokeMethod<String>('failureReason')
          .timeout(const Duration(seconds: 40));
    } catch (_) {
      return null;
    }
  }

  static void _report(Object e) {
    debugPrint('Could not register for push: $e');
    if (!registered) problem.value = '$e';
  }

  /// Signs out. The token is removed first, while the user is still known.
  static Future<void> signOut() async {
    if (_available) {
      await _refresh?.cancel();
      registered = false;
      problem.value = null;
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
