
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import '../models/place.dart';
import '../services/push.dart';
import '../services/services.dart';

class AppState extends ChangeNotifier {
  AppState(this.uid);

  final String uid;
  final _api = PlacesApi();
  final _subs = <StreamSubscription>[];

  final Map<String, int> _lastPositions = {};
  bool _firstTicketsSnapshot = true;

  List<Place> places = [];
  Map<String, List<String>> queues = {};
  Map<String, Map<String, dynamic>> info = {};

  bool loading = false;
  int _request = 0;
  Timer? _poll;
  bool _polling = false;
  bool _disposed = false;
  String? error, type;

  int radius = 3000;
  double lat = 31.2001, lng = 29.9187;

  void start() {
    _subs.add(Db.tickets().listen(_onTickets, onError: _onError));

    _subs.add(
      Db.places().listen((rows) {
        info = {for (final r in rows) r['id'] as String: r};
        notifyListeners();
        if (registeredOnly) _loadRegistered();
      }, onError: _onError),
    );

    Push.register();
    load();
  }

  void _onError(Object e) {
    debugPrint('Queue sync error: $e');
    error = 'Could not sync the queues. Please try again.';
    notifyListeners();
  }

  void _onTickets(List<Map<String, dynamic>> rows) {
    if (_disposed) return;

    final docs = [...rows]
      ..sort((a, b) {
        final byTime = DateTime.parse(a['joined_at'] as String)
            .compareTo(DateTime.parse(b['joined_at'] as String));

        // Stable fallback when two tickets have the same timestamp.
        return byTime != 0
            ? byTime
            : (a['user_id'] as String).compareTo(b['user_id'] as String);
      });

    queues = {};

    for (final d in docs) {
      final placeId = d['place_id'] as String?;
      final userId = d['user_id'] as String?;

      if (placeId == null || userId == null) continue;

      queues.putIfAbsent(placeId, () => []).add(userId);
    }

    final currentPositions = <String, int>{};

    for (final placeId in queues.keys) {
      currentPositions[placeId] = position(placeId);
    }

    if (_firstTicketsSnapshot) {
      for (final entry in currentPositions.entries) {
        final pos = entry.value;

        if (pos >= 1 && pos <= 3) {
          final name = placeName(entry.key);

          _alert(
            entry.key,
            'Queue position',
            'You are number $pos at $name',
          );
        }
      }

      _firstTicketsSnapshot = false;
    } else {
      for (final entry in currentPositions.entries) {
        final placeId = entry.key;
        final newPosition = entry.value;
        final oldPosition = _lastPositions[placeId] ?? 0;

        final name = placeName(placeId);

        if (newPosition == 1 && oldPosition > 1) {
          _alert(
            placeId,
            'It\'s your turn!',
            'You are now number 1 at $name. Please proceed.',
          );
        } else if (newPosition > 1 &&
            newPosition <= 3 &&
            oldPosition > 3) {
          _alert(
            placeId,
            'Your turn is near',
            'You are number $newPosition at $name',
          );
        }
      }
    }

    for (final placeId in _lastPositions.keys.toList()) {
      if (!currentPositions.containsKey(placeId)) {
        _lastPositions[placeId] = 0;
      }
    }

    _lastPositions.addAll(currentPositions);
    _follow(currentPositions);

    notifyListeners();
  }

  void _alert(String placeId, String title, String body) =>
      Notifier.show(placeId, title, body);

  static bool get _open =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  String placeName(String id) =>
      info[id]?['name'] as String? ??
      places.where((p) => p.id == id).firstOrNull?.name ??
      'your place';

  /// While the user waits, shows the live position and keeps checking the
  /// queue in the background, where the live connection is paused.
  void _follow(Map<String, int> positions) {
    final mine = positions.entries.where((e) => e.value > 0);

    if (mine.isEmpty) {
      _poll?.cancel();
      _poll = null;
      Notifier.live(null);
      return;
    }

    Notifier.live(
      mine.map((e) => 'Number ${e.value} at ${placeName(e.key)}').join('\n'),
    );

    _poll ??= Timer.periodic(const Duration(seconds: 8), (_) async {
      if (_open || _polling) return;
      _polling = true;
      try {
        _onTickets(
          await Db.fetchTickets().timeout(const Duration(seconds: 15)),
        );
      } catch (e) {
        debugPrint('Background check failed: $e');
      } finally {
        _polling = false;
      }
    });
  }

  int waiting(String id) => queues[id]?.length ?? 0;

  int position(String id) =>
      (queues[id]?.indexOf(uid) ?? -1) + 1;

  int avgMin(String id) => info[id]?['avg_min'] ?? 5;

  int waitMin(String id) => waiting(id) * avgMin(id);

  int userWaitMin(String id) {
    final pos = position(id);

    if (pos <= 0) return waitMin(id);

    return (pos - 1) * avgMin(id);
  }

  double distance(Place p) =>
      Geolocator.distanceBetween(lat, lng, p.lat, p.lng);

  int totalMin(Place p) =>
      waitMin(p.id) + (distance(p) / 80).ceil();

  List<Place> get sorted => [...places]
    ..sort((a, b) => totalMin(a).compareTo(totalMin(b)));

  /// Claimed places found by search, even when they are far away.
  final Map<String, Place> _claimed = {};
  int _searchRequest = 0;

  /// When true, the list shows every registered business, wherever it is,
  /// instead of the places near the user.
  bool registeredOnly = false;
  bool _loadingRegistered = false;

  void toggleRegistered() {
    registeredOnly = !registeredOnly;
    notifyListeners();
    if (registeredOnly) _loadRegistered();
  }

  /// Fetches the location of registered places that are not known yet.
  Future<void> _loadRegistered() async {
    if (_loadingRegistered) return;
    final known = {...places.map((p) => p.id), ..._claimed.keys};
    final missing = info.keys.where((id) => !known.contains(id)).toList();
    if (missing.isEmpty) return;

    _loadingRegistered = true;
    try {
      for (var i = 0; i < missing.length; i += 50) {
        final found = await _api.byIds(missing.skip(i).take(50));
        if (_disposed) return;
        for (final p in found) {
          _claimed[p.id] = p;
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Registered places failed: $e');
    } finally {
      _loadingRegistered = false;
    }
  }

  /// The places to show: nearby or registered, filtered by [query].
  /// Searching also finds registered places that are far away.
  List<Place> search(String query) {
    final q = query.trim().toLowerCase();
    final byId = <String, Place>{
      for (final p in _claimed.values) p.id: p,
      for (final p in places) p.id: p,
    };

    final Iterable<Place> base;
    if (registeredOnly) {
      base = byId.values.where((p) => info.containsKey(p.id));
    } else if (q.isEmpty) {
      return sorted;
    } else {
      base = byId.values.where(
        (p) => places.contains(p) || info.containsKey(p.id),
      );
    }

    return base
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => totalMin(a).compareTo(totalMin(b)));
  }

  /// Fetches the location of claimed places that match [query] and are not
  /// in the nearby list yet.
  Future<void> findClaimed(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return;

    final request = ++_searchRequest;
    final nearby = places.map((p) => p.id).toSet();
    final missing = [
      for (final e in info.entries)
        if (((e.value['name'] as String?) ?? '').toLowerCase().contains(q) &&
            !nearby.contains(e.key) &&
            !_claimed.containsKey(e.key))
          e.key,
    ];
    if (missing.isEmpty) return;

    try {
      final found = await _api.byIds(missing.take(20));
      if (request != _searchRequest || _disposed) return;
      for (final p in found) {
        _claimed[p.id] = p;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Claimed place search failed: $e');
    }
  }

  Future<void> load() async {
    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();

    try {
      await _locate();
      final result = await _api.nearby(lat, lng, radius, type);
      // Ignore a slow reply when the user already picked another filter.
      if (request != _request) return;
      places = result;
    } catch (e) {
      if (request != _request) return;
      error = e is PlacesException
          ? e.message
          : 'Something went wrong. Please try again.';
    }

    loading = false;
    notifyListeners();
  }

  Future<void> _locate() async {
    try {
      var perm = await Geolocator.checkPermission();

      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }

      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }

      final p = await Geolocator.getCurrentPosition()
          .timeout(const Duration(seconds: 8));

      lat = p.latitude;
      lng = p.longitude;
    } catch (_) {
      // Keep the fallback location.
    }
  }

  void filter({String? newType, int? newRadius}) {
    type = newType;
    radius = newRadius ?? radius;
    load();
  }

  @override
  void notifyListeners() {
    if (hasListeners) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    Notifier.live(null);

    for (final s in _subs) {
      s.cancel();
    }

    super.dispose();
  }
}
