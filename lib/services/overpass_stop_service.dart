import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class OsmBusStop {
  const OsmBusStop({
    required this.id,
    required this.name,
    required this.location,
    this.subtitle,
    this.lineRefs = const [],
  });

  final String id;
  final String name;
  final String? subtitle;
  final LatLng location;
  final List<String> lineRefs;
}

class OverpassException implements Exception {
  const OverpassException(this.message);
  final String message;

  @override
  String toString() => 'OverpassException: $message';
}

class OverpassStopService {
  OverpassStopService({http.Client? client, List<Uri>? endpoints})
    : _client = client ?? http.Client(),
      _endpoints = endpoints ?? defaultEndpoints;

  static final List<Uri> defaultEndpoints = [
    Uri.parse('https://overpass-api.de/api/interpreter'),
    Uri.parse('https://overpass.kumi.systems/api/interpreter'),
  ];

  static const Distance _distance = Distance();

  final http.Client _client;
  final List<Uri> _endpoints;

  Future<List<OsmBusStop>> fetchStops({
    required LatLng center,
    double radiusMeters = 750,
    int limit = 12,
  }) async {
    final radius = radiusMeters.round().clamp(200, 3000);
    final lat = center.latitude.toStringAsFixed(6);
    final lon = center.longitude.toStringAsFixed(6);
    final query =
        '''
[out:json][timeout:12];
(
  node["highway"="bus_stop"](around:$radius,$lat,$lon);
  node["public_transport"="platform"]["bus"="yes"](around:$radius,$lat,$lon);
);
out body 30;
''';

    Object? lastError;
    for (final endpoint in _endpoints) {
      try {
        final response = await _client
            .post(
              endpoint,
              headers: const {
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent':
                    'DeslotaApp/0.1 (Flutter; OpenStreetMap Overpass client)',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          return parseResponse(response.body, center: center, limit: limit);
        }
        lastError = OverpassException('HTTP ${response.statusCode}');
      } catch (error) {
        lastError = error;
      }
    }

    throw OverpassException(
      'Falha ao consultar OpenStreetMap Overpass: $lastError',
    );
  }

  static List<OsmBusStop> parseResponse(
    String responseBody, {
    required LatLng center,
    int limit = 12,
  }) {
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map<String, dynamic>) return const [];

    final elements = decoded['elements'];
    if (elements is! List) return const [];

    final seenIds = <String>{};
    final stops = <OsmBusStop>[];

    for (final item in elements) {
      if (item is! Map<String, dynamic>) continue;
      final lat = (item['lat'] as num?)?.toDouble();
      final lon = (item['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;

      final id = 'osm:${item['id']}';
      if (!seenIds.add(id)) continue;

      final location = LatLng(lat, lon);
      final isDuplicateNearby = stops.any(
        (existing) =>
            _distance.as(LengthUnit.Meter, existing.location, location) < 40,
      );
      if (isDuplicateNearby) continue;

      final rawTags = item['tags'];
      final tags = rawTags is Map<String, dynamic>
          ? rawTags
          : const <String, dynamic>{};

      final name = _pickName(tags);
      final subtitle = _pickSubtitle(tags, name);
      final lineRefs = _parseLineRefs(tags['route_ref']?.toString());

      stops.add(
        OsmBusStop(
          id: id,
          name: name,
          subtitle: subtitle,
          location: location,
          lineRefs: lineRefs,
        ),
      );
    }

    stops.sort(
      (a, b) => _distance
          .as(LengthUnit.Meter, center, a.location)
          .compareTo(_distance.as(LengthUnit.Meter, center, b.location)),
    );

    if (stops.length > limit) {
      return stops.sublist(0, limit);
    }
    return stops;
  }

  static String _pickName(Map<String, dynamic> tags) {
    final candidates = [
      tags['name']?.toString().trim(),
      tags['description']?.toString().trim(),
      if (tags['ref'] != null && tags['ref'].toString().trim().isNotEmpty)
        'Parada ${tags['ref'].toString().trim()}',
    ];
    for (final candidate in candidates) {
      if (candidate != null && candidate.isNotEmpty) return candidate;
    }
    return 'Parada de ônibus';
  }

  static String? _pickSubtitle(Map<String, dynamic> tags, String chosenName) {
    final candidates = [
      tags['addr:street']?.toString().trim(),
      tags['street']?.toString().trim(),
      tags['description']?.toString().trim(),
      tags['network']?.toString().trim(),
      tags['operator']?.toString().trim(),
    ];
    for (final candidate in candidates) {
      if (candidate != null &&
          candidate.isNotEmpty &&
          candidate.toLowerCase() != chosenName.toLowerCase()) {
        return candidate;
      }
    }
    return null;
  }

  static List<String> _parseLineRefs(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(RegExp(r'[;,]'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet()
        .toList();
  }
}
