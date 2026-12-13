import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'android.dart';

/// Receives push notifications while the app is closed (Android only).
/// Supabase decides when to send; Firebase Cloud Messaging only delivers.
///
/// The phone is identified by its Firebase Installation ID, the replacement
/// for the older FCM token.
class Push {
  static bool _available = false;
  static bool _busy = false;
  static StreamSubscription<String>? _ids;

  /// True once the server can reach this phone.
  static final registered = ValueNotifier(false);

  /// Why the phone could not be registered, or null.
  static final problem = ValueNotifier<String?>(null);

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<void> init() async {
    if (!isAndroid) return;

    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      problem.value = '$e';
    }
  }

  static Future<void> register() async {
    if (!_available || _busy || registered.value) return;

    _busy = true;
    problem.value = null;

    try {
      final messaging = FirebaseMessaging.instance;

      await _ids?.cancel();
      _ids = messaging.onRegistered.listen(_save);

      for (final wait in const [0, 5, 15]) {
        await Future<void>.delayed(Duration(seconds: wait));
        if (registered.value || _db.auth.currentUser == null) return;

        try {
          await messaging.register().timeout(const Duration(seconds: 25));
          // The ID arrives through onRegistered; give it a moment.
          for (var i = 0; i < 20 && !registered.value; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
        } catch (e) {
          problem.value = '$e';
        }
      }

      if (!registered.value) {
        problem.value = await _failureReason() ??
            problem.value ??
            'No answer from Google. Please try again.';
      }
    } finally {
      _busy = false;
    }
  }

  static Future<void> _save(String id) async {
    if (_db.auth.currentUser == null) return;

    try {
      await _db.rpc('save_push_token', params: {'new_token': id});
      registered.value = true;
      problem.value = null;
    } catch (e) {
      problem.value = '$e';
    }
  }

  static Future<String?> _failureReason() async {
    try {
      return await androidChannel
          .invokeMethod<String>('failureReason')
          .timeout(const Duration(seconds: 40));
    } catch (_) {
      return null;
    }
  }

  /// Signs out. The phone is forgotten first, while the user is still known.
  static Future<void> signOut() async {
    if (_available) {
      await _ids?.cancel();
      registered.value = false;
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
