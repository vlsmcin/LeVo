import 'dart:convert';

import 'package:deslota/data/bus_stop_repository.dart';
import 'package:deslota/services/location_service.dart';
import 'package:deslota/services/overpass_stop_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('BusStopRepository', () {
    test('enriches OSM stops with sorted next buses and prioritizes route_ref', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'elements': [
              {
                'type': 'node',
                'id': 901,
                'lat': -8.0579,
                'lon': -34.8831,
                'tags': {
                  'name': 'Parada Conde da Boa Vista',
                  'route_ref': '207;522',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final repo = BusStopRepository(
        overpassService: OverpassStopService(
          client: client,
          endpoints: [Uri.parse('https://overpass.example/api')],
        ),
      );

      final result = await repo.fetchStopsNear(LocationService.recifeCenter);

      expect(result.usedFallback, isFalse);
      expect(result.stops, hasLength(1));
      final stop = result.stops.first;
      expect(stop.isLiveOsmData, isTrue);
      expect(stop.nextBuses.length, inInclusiveRange(3, 4));
      expect(
        stop.nextBuses.map((bus) => bus.route.code),
        containsAll(['207', '522']),
      );
      for (var i = 1; i < stop.nextBuses.length; i++) {
        expect(
          stop.nextBuses[i].arrival.minutesFromNow,
          greaterThanOrEqualTo(stop.nextBuses[i - 1].arrival.minutesFromNow),
        );
      }
    });

    test('falls back to curated Recife stops when Overpass fails', () async {
      final client = MockClient((_) async => http.Response('Down', 503));
      final repo = BusStopRepository(
        overpassService: OverpassStopService(
          client: client,
          endpoints: [Uri.parse('https://overpass.example/api')],
        ),
      );

      final result = await repo.fetchStopsNear(LocationService.recifeCenter);

      expect(result.usedFallback, isTrue);
      expect(result.stops, isNotEmpty);
      expect(result.stops.every((stop) => !stop.isLiveOsmData), isTrue);
      expect(result.stops.every((stop) => stop.nextBuses.isNotEmpty), isTrue);
    });

    test('searches routes case-insensitively and ignoring accents', () {
      final repo = BusStopRepository();

      final byAccent = repo.searchRoutes('varzea');
      expect(byAccent.map((r) => r.code), contains('202'));

      final byCode = repo.searchRoutes('207');
      expect(byCode.map((r) => r.code), contains('207'));
    });
  });
}
