import 'dart:convert';

import 'package:deslota/services/overpass_stop_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const center = LatLng(-8.0578, -34.8829);

  group('OverpassStopService', () {
    test('parses stops, route_ref, fallbacks, deduplication, and distance sort', () {
      final payload = jsonEncode({
        'elements': [
          {
            'type': 'node',
            'id': 102,
            'lat': -8.0620,
            'lon': -34.8829,
            'tags': {'ref': '1802', 'network': 'Grande Recife'},
          },
          {
            'type': 'node',
            'id': 101,
            'lat': -8.0580,
            'lon': -34.8830,
            'tags': {
              'name': 'Parada Conde da Boa Vista',
              'addr:street': 'Av. Conde da Boa Vista',
              'route_ref': '207; 522, 060',
            },
          },
          // Duplicate within 40m of node 101 — should be skipped.
          {
            'type': 'node',
            'id': 103,
            'lat': -8.0582,
            'lon': -34.8831,
            'tags': {'name': 'Parada duplicada'},
          },
          {
            'type': 'node',
            'id': 104,
            'lat': -8.0595,
            'lon': -34.8829,
            'tags': <String, dynamic>{},
          },
        ],
      });

      final stops = OverpassStopService.parseResponse(payload, center: center);

      expect(stops, hasLength(3));
      // Closest stop first.
      expect(stops[0].id, 'osm:101');
      expect(stops[0].name, 'Parada Conde da Boa Vista');
      expect(stops[0].subtitle, 'Av. Conde da Boa Vista');
      expect(stops[0].lineRefs, ['207', '522', '060']);

      // Fallback to generic name when no name/description/ref tags exist.
      expect(stops[1].id, 'osm:104');
      expect(stops[1].name, 'Parada de ônibus');

      // Fallback to 'Parada <ref>' when name is missing.
      expect(stops[2].id, 'osm:102');
      expect(stops[2].name, 'Parada 1802');
      expect(stops[2].subtitle, 'Grande Recife');
    });

    test('falls back to secondary mirror when primary returns HTTP 429', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response('Too Many Requests', 429);
        }
        return http.Response(
          jsonEncode({
            'elements': [
              {
                'type': 'node',
                'id': 500,
                'lat': -8.0579,
                'lon': -34.8831,
                'tags': {'name': 'Parada Derby'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = OverpassStopService(
        client: client,
        endpoints: [
          Uri.parse('https://mirror-1.example/api'),
          Uri.parse('https://mirror-2.example/api'),
        ],
      );

      final stops = await service.fetchStops(center: center);

      expect(calls, 2);
      expect(stops, hasLength(1));
      expect(stops.first.name, 'Parada Derby');
    });

    test('throws OverpassException when all mirrors fail', () async {
      final client = MockClient((_) async => http.Response('Error', 504));
      final service = OverpassStopService(
        client: client,
        endpoints: [Uri.parse('https://mirror-1.example/api')],
      );

      await expectLater(
        service.fetchStops(center: center),
        throwsA(isA<OverpassException>()),
      );
    });
  });
}
