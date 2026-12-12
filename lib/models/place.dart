class Place {
  final String id;
  final String name;
  final String type;
  final double lat;
  final double lng;

  Place({
    required this.id,
    required this.name,
    required this.type,
    required this.lat,
    required this.lng,
  });

  factory Place.fromJson(Map<String, dynamic> j) {
    final tags = j['tags'] is Map
        ? Map<String, dynamic>.from(j['tags'] as Map)
        : <String, dynamic>{};

    // Nodes have direct coordinates.
    // Ways and relations usually have coordinates inside "center".
    final coordinates = j['center'] is Map
        ? Map<String, dynamic>.from(j['center'] as Map)
        : j;

    final latitude = coordinates['lat'];
    final longitude = coordinates['lon'];

    if (latitude == null || longitude == null) {
      throw const FormatException('Place has no coordinates.');
    }

    return Place(
      id: '${j['type']}_${j['id']}',
      name: tags['name'] as String? ?? 'Unnamed',
      type: tags['amenity'] as String? ?? 'place',
      lat: (latitude as num).toDouble(),
      lng: (longitude as num).toDouble(),
    );
  }
}