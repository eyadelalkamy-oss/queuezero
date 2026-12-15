import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:queue_zero_app/models/place.dart';
import 'package:queue_zero_app/services/services.dart';

final _bank = {
  'type': 'node',
  'id': 1,
  'lat': 31.2,
  'lon': 29.9,
  'tags': {'amenity': 'bank', 'name': 'بنك مصر'},
};

http.Response _ok(List<Object> elements) => http.Response.bytes(
      utf8.encode(jsonEncode({'elements': elements})),
      200,
    );

PlacesApi _api(Future<http.Response> Function(http.Request) handler) =>
    PlacesApi(client: MockClient(handler));

void main() {
  test('Place.fromJson reads nodes and ways', () {
    expect(Place.fromJson(_bank).id, 'node_1');

    final way = Place.fromJson({
      'type': 'way',
      'id': 2,
      'center': {'lat': 30, 'lon': 29},
    });
    expect((way.lat, way.name), (30.0, 'Unnamed'));
  });

  test('parses places and skips broken elements', () async {
    final places = await _api((_) async => _ok([_bank, {'type': 'node'}]))
        .nearby(31.2, 29.9, 3000, 'bank');
    expect(places.single.name, 'بنك مصر');
  });

  test('uses the next server when one fails', () async {
    var calls = 0;
    final places = await _api((_) async {
      calls++;
      return calls == 1 ? http.Response('<html>', 200) : _ok([_bank]);
    }).nearby(31.2, 29.9, 3000, null);
    expect((calls, places.length), (2, 1));
  });

  test('widens the search once when empty', () async {
    var calls = 0;
    final places = await _api((_) async {
      calls++;
      return _ok([]);
    }).nearby(31.2, 29.9, 3000, null);
    expect(calls, 2);
    expect(places, isEmpty);
  });

  test('offline and busy errors are readable', () async {
    expect(
      _api((_) async => throw http.ClientException('no network'))
          .nearby(31.2, 29.9, 3000, null),
      throwsA(isA<PlacesException>()
          .having((e) => e.message, 'message', contains('offline'))),
    );
    expect(
      _api((_) async => http.Response('busy', 504))
          .nearby(31.2, 29.9, 3000, null),
      throwsA(isA<PlacesException>()
          .having((e) => e.message, 'message', contains('busy'))),
    );
  });

  test('byIds asks for each id and reads the places', () async {
    String? sent;
    final places = await _api((req) async {
      sent = req.bodyFields['data'];
      return _ok([_bank]);
    }).byIds(['node_1', 'way_2', 'node_3', 'bad']);

    expect(sent, contains('node(id:1,3);'));
    expect(sent, contains('way(id:2);'));
    expect(places.single.id, 'node_1');
  });
}
