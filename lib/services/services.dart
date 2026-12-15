import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/place.dart';
import 'android.dart';

/// An error whose message is safe to show to the user.
class PlacesException implements Exception {
  const PlacesException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PlacesApi {
  PlacesApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const types = [
    'bank',
    'pharmacy',
    'clinic',
    'restaurant',
    'post_office',
  ];

  static const endpoints = [
    'https://ovp.dresel.systems/api-af/interpreter',
    'https://overpass-api.de/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  static const _timeout = Duration(seconds: 12);

  /// Searches [radius] first and widens the search once if nothing is found.
  Future<List<Place>> nearby(
    double lat,
    double lng,
    int radius,
    String? type,
  ) async {
    final filter = types.contains(type) ? type! : types.join('|');

    final places = await _search(lat, lng, radius, filter);
    if (places.isNotEmpty || radius >= 10000) return places;

    return _search(lat, lng, 10000, filter);
  }

  Future<List<Place>> _search(
    double lat,
    double lng,
    int radius,
    String filter,
  ) async {
    final query =
        '[out:json][timeout:10];'
        'nwr(around:$radius,$lat,$lng)'
        '[amenity~"^($filter)\$"];'
        'out center 80;';

    return _post(query);
  }

  /// Looks up places by id, such as `node_123`, wherever they are.
  Future<List<Place>> byIds(Iterable<String> ids) async {
    final groups = <String, List<String>>{};
    for (final id in ids) {
      final match = RegExp(r'^(node|way|relation)_(\d+)$').firstMatch(id);
      if (match != null) {
        groups.putIfAbsent(match[1]!, () => []).add(match[2]!);
      }
    }
    if (groups.isEmpty) return [];

    final parts = [
      for (final g in groups.entries) '${g.key}(id:${g.value.join(',')});',
    ].join();

    return _post('[out:json][timeout:10];($parts);out center;');
  }

  Future<List<Place>> _post(String query) async {
    var timedOut = false;
    var serverReached = false;

    for (final endpoint in endpoints) {
      try {
        final res = await _client
            .post(
              Uri.parse(endpoint),
              headers: {
                // Browsers set their own; sending it can fail the CORS check.
                if (!kIsWeb) 'User-Agent': 'QueueZero-StudentProject/1.0',
                'Accept': 'application/json',
              },
              body: {'data': query},
            )
            .timeout(_timeout);

        serverReached = true;

        if (res.statusCode == 200) {
          return _parse(utf8.decode(res.bodyBytes));
        }
        debugPrint('HTTP ${res.statusCode} from $endpoint');
      } on TimeoutException {
        timedOut = true;
      } catch (e) {
        // Connection error or a non-JSON reply: try the next server.
        debugPrint('Places API error from $endpoint: $e');
      }
    }

    if (serverReached) {
      throw const PlacesException(
        'The places service is busy right now. Please try again in a moment.',
      );
    }
    if (timedOut) {
      throw const PlacesException(
        'The connection is too slow. Please try again.',
      );
    }
    throw const PlacesException(
      'You appear to be offline. Check your internet connection and try again.',
    );
  }

  static List<Place> _parse(String body) {
    final decoded = jsonDecode(body);

    if (decoded is! Map || decoded['elements'] is! List) {
      throw const FormatException('Unexpected response');
    }

    final places = <Place>[];

    for (final element in decoded['elements'] as List) {
      try {
        places.add(Place.fromJson(Map<String, dynamic>.from(element as Map)));
      } catch (_) {
        // Skip a single broken element, keep the rest.
      }
    }

    return places;
  }
}

class Db {
  static SupabaseClient get _db => Supabase.instance.client;

  static Stream<List<Map<String, dynamic>>> tickets() =>
      _db.from('tickets').stream(primaryKey: ['place_id', 'user_id']);

  static Future<List<Map<String, dynamic>>> fetchTickets() =>
      _db.from('tickets').select();

  static Stream<List<Map<String, dynamic>>> places() =>
      _db.from('places').stream(primaryKey: ['id']);

  // joined_at is always set by the database, never by the app.
  static Future<void> join(String placeId, String uid) =>
      _db.from('tickets').insert({'place_id': placeId, 'user_id': uid});

  static Future<void> remove(String placeId, String uid) => _db
      .from('tickets')
      .delete()
      .eq('place_id', placeId)
      .eq('user_id', uid);

  static Future<void> claim(Place p, String uid) => _db
      .from('places')
      .insert({'id': p.id, 'name': p.name, 'owner_id': uid});

  static Future<void> setAvgMin(String placeId, int minutes) =>
      _db.from('places').update({'avg_min': minutes}).eq('id', placeId);

  static Future<void> uploadPhoto(String placeId, Uint8List bytes) async {
    final bucket = _db.storage.from('photos');
    final path = '$placeId/photo.jpg';
    final isPng = bytes.length > 1 && bytes[0] == 0x89 && bytes[1] == 0x50;

    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        contentType: isPng ? 'image/png' : 'image/jpeg',
        upsert: true,
      ),
    );

    // The version makes phones reload a replaced photo.
    final version = DateTime.now().millisecondsSinceEpoch;
    await _db.from('places').update({
      'photo_url': '${bucket.getPublicUrl(path)}?v=$version',
    }).eq('id', placeId);
  }
}

class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'queue',
            'Queue alerts',
            importance: Importance.max,
          ),
        );
  }

  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// [tag] matches the server's push, so the two replace each other instead
  /// of showing twice.
  static Future<void> show(String tag, String title, String body) =>
      _plugin.show(
        0,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'queue',
            'Queue alerts',
            importance: Importance.max,
            priority: Priority.high,
            tag: tag,
          ),
        ),
      );

  static const _liveId = 1;
  static bool _live = false;

  /// Shows [text] in a permanent notification and keeps the app running in
  /// the background. A null [text] ends it.
  static Future<void> live(String? text) async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (!isAndroid || android == null) return;

    const details = AndroidNotificationDetails(
      'live',
      'Live queue position',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
    );

    try {
      if (text == null) {
        if (!_live) return;
        _live = false;
        await android.stopForegroundService();
        await androidChannel.invokeMethod<void>('keepAwake', false);
      } else if (_live) {
        await android.show(_liveId, 'You are in the queue', text,
            notificationDetails: details);
      } else {
        // Android only allows this while the app is open.
        _live = true;
        await android.startForegroundService(
          _liveId,
          'You are in the queue',
          text,
          notificationDetails: details,
          foregroundServiceTypes: {
            AndroidServiceForegroundType.foregroundServiceTypeSpecialUse,
          },
        );
        await androidChannel.invokeMethod<void>('keepAwake', true);
      }
    } catch (e) {
      _live = false;
      debugPrint('Live queue notification failed: $e');
    }
  }
}
