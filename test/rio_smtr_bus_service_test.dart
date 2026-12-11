import 'dart:convert';

import 'package:deslota/services/rio_smtr_bus_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('RioSmtrBusService', () {
    test(
      'deduplicates by id_veiculo keeping latest timestamp and filters to Copacabana',
      () async {
        final client = MockClient((request) async {
          expect(request.url.queryParameters['modo'], equals('onibus'));
          expect(request.url.queryParameters['servico'], equals('483'));
          return http.Response(
            jsonEncode({
              'minuto_utc': '2026-12-09T01:20:00Z',
              'data': [
                {
                  'id_veiculo': 'B31084',
                  'servico': '483',
                  'sentido': 'volta',
                  'latitude': -22.9710,
                  'longitude': -43.1865,
                  'velocidade': 15.0,
                  'direcao': 45.0,
                  'datetime': '2026-12-09T01:20:10Z',
                },
                {
                  // Newer ping for same bus in Copacabana
                  'id_veiculo': 'B31084',
                  'servico': '483',
                  'sentido': 'volta',
                  'latitude': -22.9702,
                  'longitude': -43.1858,
                  'velocidade': 24.0,
                  'direcao': 50.0,
                  'datetime': '2026-12-09T01:20:42Z',
                },
                {
                  // Far outside Copacabana (Penha) -> should be filtered out
                  'id_veiculo': 'B31999',
                  'servico': '483',
                  'sentido': 'ida',
                  'latitude': -22.8420,
                  'longitude': -43.2780,
                  'velocidade': 40.0,
                  'direcao': 180.0,
                  'datetime': '2026-12-09T01:20:40Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final service = RioSmtrBusService(
          client: client,
          clock: () => DateTime.utc(2026, 12, 9, 1, 20, 45),
        );

        final vehicles = await service.fetchVehicles(serviceCodes: const ['483']);

        expect(vehicles, hasLength(1));
        expect(vehicles.single.idVeiculo, equals('B31084'));
        expect(vehicles.single.position.latitude, closeTo(-22.9702, 1e-6));
        expect(vehicles.single.speedKmh, equals(24.0));
      },
    );

    test(
      'falls back to previous UTC minute when current minute bucket is empty',
      () async {
        final requestedMinutes = <String>[];
        final client = MockClient((request) async {
          final minuto = request.url.queryParameters['minuto_utc'] ?? '';
          requestedMinutes.add(minuto);
          if (minuto == '2026-12-09T01:21:00Z') {
            return http.Response(
              jsonEncode({'minuto_utc': minuto, 'data': []}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'minuto_utc': minuto,
              'data': [
                {
                  'id_veiculo': 'B71007',
                  'servico': '456',
                  'sentido': 'volta',
                  'latitude': -22.9718,
                  'longitude': -43.1875,
                  'velocidade': 0.0,
                  'direcao': 21.0,
                  'datetime': '2026-12-09T01:20:55Z',
                },
              ],
            }),
            200,
          );
        });

        final service = RioSmtrBusService(
          client: client,
          clock: () => DateTime.utc(2026, 12, 9, 1, 21, 5),
        );

        final vehicles = await service.fetchVehicles(serviceCodes: const ['456']);

        expect(requestedMinutes, [
          '2026-12-09T01:21:00Z',
          '2026-12-09T01:20:00Z',
        ]);
        expect(vehicles, hasLength(1));
        expect(vehicles.single.idVeiculo, equals('B71007'));
      },
    );
  });
}
