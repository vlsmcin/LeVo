import 'dart:convert';

import 'package:deslota/data/bus_stop_repository.dart';
import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/services/location_service.dart';
import 'package:deslota/services/overpass_stop_service.dart';
import 'package:deslota/services/route_polyline_index.dart';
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
                  'name': 'Parada Cais do Apolo',
                  'route_ref': '107;032',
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
      expect(stop.nextBuses.length, greaterThanOrEqualTo(2));
      expect(
        stop.nextBuses.map((bus) => bus.route.code),
        containsAll(['107', '032']),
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

    test(
      'fetchLineStops in Recife returns all 41 official stops strictly served by 107 and/or 032 on their polylines',
      () async {
        final repo = BusStopRepository();
        final index107 = RoutePolylineIndex.fromRoute(repo.routes[0]);
        final index032 = RoutePolylineIndex.fromRoute(repo.routes[1]);

        final result = await repo.fetchLineStops();

        expect(result.usedFallback, isFalse);
        expect(result.stops, hasLength(41));

        final only107 = result.stops.where(
          (s) => s.lineRefs.length == 1 && s.lineRefs.single == '107',
        );
        final only032 = result.stops.where(
          (s) => s.lineRefs.length == 1 && s.lineRefs.single == '032',
        );
        final shared = result.stops.where(
          (s) => s.lineRefs.contains('107') && s.lineRefs.contains('032'),
        );

        expect(only107.length, equals(17));
        expect(only032.length, equals(22));
        expect(shared.length, equals(2));

        // Every single stop belongs exclusively to 107 and/or 032 and sits right on its polyline.
        for (final stop in result.stops) {
          expect(
            stop.lineRefs.every((ref) => ref == '107' || ref == '032'),
            isTrue,
          );
          if (stop.lineRefs.length == 1 && stop.lineRefs.single == '107') {
            expect(
              stop.nextBuses.every((bus) => bus.route.code == '107'),
              isTrue,
            );
            expect(
              index107.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
          } else if (stop.lineRefs.length == 1 &&
              stop.lineRefs.single == '032') {
            expect(
              stop.nextBuses.every((bus) => bus.route.code == '032'),
              isTrue,
            );
            expect(
              index032.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
          } else {
            expect(
              stop.nextBuses.map((bus) => bus.route.code),
              containsAll(['107', '032']),
            );
            expect(
              index107.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
            expect(
              index032.snap(stop.location).perpendicularDistanceMeters,
              lessThan(4.5),
            );
          }
        }
      },
    );

    test(
      'fetchLineStops in Rio returns all 45 official stops strictly served by 483 and/or 456 on their polylines',
      () async {
        final rioRepo = BusStopRepository(
          mockBusRepository: const MockBusRepository(
            city: TransitCity.rioCopacabana,
          ),
        );
        final index483 = RoutePolylineIndex.fromRoute(rioRepo.routes[0]);
        final index456 = RoutePolylineIndex.fromRoute(rioRepo.routes[1]);

        final result = await rioRepo.fetchLineStops();
        expect(result.stops, hasLength(45));

        final only483 = result.stops.where(
          (s) => s.lineRefs.length == 1 && s.lineRefs.single == '483',
        );
        final only456 = result.stops.where(
          (s) => s.lineRefs.length == 1 && s.lineRefs.single == '456',
        );
        final shared = result.stops.where(
          (s) => s.lineRefs.contains('483') && s.lineRefs.contains('456'),
        );

        expect(only483.length, equals(5));
        expect(only456.length, equals(6));
        expect(shared.length, equals(34));

        // Every single stop belongs exclusively to 483 and/or 456 and sits right on its polyline.
        for (final stop in result.stops) {
          expect(
            stop.lineRefs.every((ref) => ref == '483' || ref == '456'),
            isTrue,
          );
          if (stop.lineRefs.length == 1 && stop.lineRefs.single == '483') {
            expect(
              stop.nextBuses.every((b) => b.route.code == '483'),
              isTrue,
            );
            expect(
              index483.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
          } else if (stop.lineRefs.length == 1 &&
              stop.lineRefs.single == '456') {
            expect(
              stop.nextBuses.every((b) => b.route.code == '456'),
              isTrue,
            );
            expect(
              index456.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
          } else {
            expect(
              stop.nextBuses.map((b) => b.route.code),
              containsAll(['483', '456']),
            );
            expect(
              index483.snap(stop.location).perpendicularDistanceMeters,
              lessThan(2.0),
            );
          }
        }
      },
    );

    test('searches routes case-insensitively and ignoring accents', () {
      final repo = BusStopRepository();

      final byAccent = repo.searchRoutes('setubal');
      expect(byAccent.map((r) => r.code), contains('032'));

      final byCode = repo.searchRoutes('107');
      expect(byCode.map((r) => r.code), contains('107'));
    });
  });
}
