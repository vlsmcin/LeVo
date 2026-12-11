import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/services/rio_live_bus_controller.dart';
import 'package:deslota/services/rio_smtr_bus_service.dart';
import 'package:deslota/services/route_polyline_index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeRioSmtrService extends RioSmtrBusService {
  _FakeRioSmtrService(this.responses);

  final List<List<RioLiveVehicle>> responses;
  bool shouldThrow = false;
  int _index = 0;

  @override
  Future<List<RioLiveVehicle>> fetchVehicles({
    required List<String> serviceCodes,
    bool filterToCopacabana = true,
  }) async {
    if (shouldThrow) {
      throw const RioSmtrException('offline');
    }
    final current = responses[_index.clamp(0, responses.length - 1)];
    _index++;
    return current;
  }
}

void main() {
  final routes = const MockBusRepository(
    city: TransitCity.rioCopacabana,
  ).routes;
  final index483 = RoutePolylineIndex.fromRoute(routes.first);

  group('RioLiveBusController', () {
    test(
      'snaps off-line GPS pings onto route polyline and rejects severe outlier spikes',
      () async {
        final t0 = DateTime.utc(2026, 12, 11, 20, 0, 0);
        // Raw GPS ~110 m off Av. N. Sra. de Copacabana (over beach blocks).
        const offLinePing = LatLng(-22.9722, -43.1856);
        // Severe corrupted spike ~900 m out into the Atlantic Ocean.
        const oceanSpike = LatLng(-22.9765, -43.1770);

        final fakeService = _FakeRioSmtrService([
          [
            RioLiveVehicle(
              idVeiculo: 'B31084',
              servico: '483',
              sentido: 'volta',
              position: offLinePing,
              speedKmh: 0.0,
              bearingDegrees: 45,
              timestamp: t0,
            ),
          ],
          [
            RioLiveVehicle(
              idVeiculo: 'B31084',
              servico: '483',
              sentido: 'volta',
              position: oceanSpike,
              speedKmh: 25.0,
              bearingDegrees: 45,
              timestamp: t0.add(const Duration(seconds: 15)),
            ),
          ],
        ]);

        final controller = RioLiveBusController(
          routes: routes,
          smtrService: fakeService,
          maxSnapDistanceMeters: 450.0,
          clock: () => t0,
        );
        addTearDown(controller.dispose);

        await controller.refreshNow();
        final snappedBus = controller.buses.single;

        // Must be snapped strictly onto Linha 483 (< 1 m perpendicular error).
        final distToLine = index483
            .snap(snappedBus.position)
            .perpendicularDistanceMeters;
        expect(distToLine, lessThan(1.0));
        final validSnappedPos = snappedBus.position;

        // Next poll sends a 900 m ocean glitch -> guardrail keeps bus on its prior track.
        await controller.refreshNow();
        expect(controller.buses.single.position, equals(validSnappedPos));
      },
    );

    test(
      'smart-walks moving buses along polyline between polls, caps at horizon, and reconciles cleanly',
      () async {
        var now = DateTime.utc(2026, 12, 11, 20, 10, 0);
        // Start on Rua Barata Ribeiro southbound (ida, ~Siqueira Campos).
        final startSample = index483.sampleMeters(2200, wrapLoop: true);
        // Second API fix 15s later is 140 m further down Barata Ribeiro.
        final aheadSample = index483.sampleMeters(2340, wrapLoop: true);
        // Third API fix reports bus stopped slightly behind smart-walk (red light).
        final slightBehindSample = index483.sampleMeters(2360, wrapLoop: true);

        final fakeService = _FakeRioSmtrService([
          [
            RioLiveVehicle(
              idVeiculo: 'B31020',
              servico: '483',
              sentido: 'ida',
              position: startSample.position,
              speedKmh: 25.0, // ~6.94 m/s -> damped walk ~5.9 m/s
              bearingDegrees: startSample.bearingDegrees,
              timestamp: now,
            ),
          ],
          [
            RioLiveVehicle(
              idVeiculo: 'B31020',
              servico: '483',
              sentido: 'ida',
              position: aheadSample.position,
              speedKmh: 28.0,
              bearingDegrees: aheadSample.bearingDegrees,
              timestamp: now.add(const Duration(seconds: 15)),
            ),
          ],
          [
            RioLiveVehicle(
              idVeiculo: 'B31020',
              servico: '483',
              sentido: 'ida',
              position: slightBehindSample.position,
              speedKmh: 0.0,
              bearingDegrees: slightBehindSample.bearingDegrees,
              timestamp: now.add(const Duration(seconds: 30)),
            ),
          ],
        ]);

        final controller = RioLiveBusController(
          routes: routes,
          smtrService: fakeService,
          glideDuration: const Duration(seconds: 2),
          maxWalkAheadMeters: 80.0,
          clock: () => now,
        );
        addTearDown(controller.dispose);

        await controller.refreshNow();
        final p0 = controller.buses.single.progress;

        // Without any new poll, bus smart-walks forward along the curved polyline.
        controller.advanceAnimation(const Duration(seconds: 5));
        final walkedBus = controller.buses.single;
        expect(walkedBus.progress, greaterThan(p0));
        expect(
          index483.snap(walkedBus.position).perpendicularDistanceMeters,
          lessThan(1.0),
        );

        // Advancing way past horizon (40s without fresh poll) stops coasting at maxWalkAheadMeters (80 m).
        controller.advanceAnimation(const Duration(seconds: 40));
        final cappedMeters =
            controller.buses.single.progress * index483.totalMeters;
        expect(cappedMeters, closeTo(2280.0, 2.5));
        final posAtHorizon = controller.buses.single.position;
        controller.advanceAnimation(const Duration(seconds: 5));
        expect(controller.buses.single.position, equals(posAtHorizon));

        // User submits passenger report; must survive subsequent live polls.
        controller.reportPassengers(controller.buses.single.id, 18);
        expect(controller.buses.single.passengers, equals(18));

        // Poll #2 arrives further ahead (2340 m) -> bus smoothly catches up and keeps walking.
        now = now.add(const Duration(seconds: 15));
        await controller.refreshNow();
        final beforeCatchup =
            controller.buses.single.progress * index483.totalMeters;
        controller.advanceAnimation(const Duration(seconds: 2));
        final afterCatchup =
            controller.buses.single.progress * index483.totalMeters;
        expect(afterCatchup, greaterThan(beforeCatchup));
        expect(controller.buses.single.passengers, equals(18));

        // Advance another 8s so smart-walk slightly overshoots 2360 m (reaches ~2390+ m).
        controller.advanceAnimation(const Duration(seconds: 8));
        final overshotMeters =
            controller.buses.single.progress * index483.totalMeters;
        expect(overshotMeters, greaterThan(2365.0));

        // Poll #3 reports bus stopped at 2360 m (-30 m slight overshoot) ->
        // must pause in place on one-way avenue, NEVER slide backwards!
        now = now.add(const Duration(seconds: 15));
        await controller.refreshNow();
        controller.advanceAnimation(const Duration(seconds: 2));
        final heldMeters =
            controller.buses.single.progress * index483.totalMeters;
        expect(heldMeters, closeTo(overshotMeters, 0.5));
        expect(controller.buses.single.isStopped, isTrue);

        // Offline error retains last known buses and sets statusNotice.
        fakeService.shouldThrow = true;
        await controller.refreshNow();
        expect(controller.buses, hasLength(1));
        expect(controller.statusNotice, isNotNull);
      },
    );
  });
}
