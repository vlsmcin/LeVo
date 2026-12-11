import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/data/recife_route_paths.dart';
import 'package:deslota/models/bus_route.dart';
import 'package:deslota/services/bus_simulation_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('BusSimulationController', () {
    test('initializes buses for the 2 curated Porto Digital Recife routes', () {
      const repo = MockBusRepository();
      final controller = BusSimulationController(routes: repo.routes);
      addTearDown(controller.dispose);

      expect(repo.routes, hasLength(2));
      const dist = Distance();
      for (final route in repo.routes) {
        expect(route.hasPath, isTrue, reason: '${route.name} should have path');
        // Street-following OSRM polylines have > 50 road vertices each.
        expect(route.path.length, greaterThan(50));
        expect(route.stopLocations.length, greaterThanOrEqualTo(9));
        // Both Recife routes pass within 250m of the NERD Building in Porto Digital.
        final minMetersToNerd = route.path
            .map(
              (pt) => dist.as(
                LengthUnit.Meter,
                pt,
                RecifeRoutePaths.nerdBuildingLocation,
              ),
            )
            .reduce((a, b) => a < b ? a : b);
        expect(minMetersToNerd, lessThan(250));
      }

      // 2 routes * 4 arrivals = 8 active simulated buses at realistic urban speed.
      expect(controller.buses, hasLength(8));
      for (final bus in controller.buses) {
        expect(bus.progress, inInclusiveRange(0.0, 1.0));
        expect(bus.passengers, greaterThan(0));
        expect(bus.speedMetersPerSecond, inInclusiveRange(6.0, 9.0));
      }
    });

    test('moves buses smoothly along polyline and bounces at endpoints', () {
      final shortRoute = BusRoute(
        name: 'Linha 999',
        origin: 'Ponto A',
        destination: 'Ponto B',
        durationMinutes: 10,
        path: const [
          LatLng(-8.0578, -34.8850),
          LatLng(-8.0578, -34.8800), // ~550 m east
        ],
        arrivals: const [
          BusArrival(
            minutesFromNow: 3,
            occupancy: Occupancy.moderate,
            updated: 'há 1 min',
            busName: 'Marcopolo Torino',
            busNumber: '999-001',
            passengers: 40,
            capacity: 72,
          ),
        ],
      );

      final controller = BusSimulationController(routes: [shortRoute]);
      addTearDown(controller.dispose);

      final initial = controller.buses.single;
      final initialLng = initial.position.longitude;
      final initialDirection = initial.direction;

      // Step forward 2 seconds: position should move in travel direction.
      controller.step(const Duration(seconds: 2));
      final moved = controller.buses.single;
      expect(moved.position.longitude, isNot(equals(initialLng)));
      expect(moved.progress, inInclusiveRange(0.0, 1.0));

      // Advance enough time (at realistic ~7 m/s + stop pauses) to reach an endpoint and bounce.
      for (var i = 0; i < 120; i++) {
        controller.step(const Duration(seconds: 1));
      }
      final afterBounce = controller.buses.single;
      expect(afterBounce.progress, inInclusiveRange(0.0, 1.0));
      expect(afterBounce.direction, isNot(equals(initialDirection)));
    });

    test('halts at bus stops for dwell duration before resuming', () {
      const stopPoint = LatLng(-8.0578, -34.8820);
      final routeWithStop = BusRoute(
        name: 'Linha 998',
        origin: 'A',
        destination: 'B',
        durationMinutes: 10,
        path: const [
          LatLng(-8.0578, -34.8850),
          LatLng(-8.0578, -34.8800), // ~550 m east
        ],
        stopLocations: const [stopPoint], // at progress ~0.60
        arrivals: const [
          BusArrival(
            minutesFromNow: 3,
            occupancy: Occupancy.moderate,
            updated: 'há 1 min',
            busName: 'Marcopolo Torino',
            busNumber: '998-001',
            passengers: 40,
            capacity: 72,
          ),
        ],
      );

      final controller = BusSimulationController(
        routes: [routeWithStop],
        stopDwellSeconds: 6.0,
      );
      addTearDown(controller.dispose);

      // Step 1 second at a time until the bus reaches the stop and pauses.
      var stoppedAtStop = false;
      for (var i = 0; i < 60; i++) {
        controller.step(const Duration(seconds: 1));
        if (controller.buses.single.isStopped) {
          stoppedAtStop = true;
          break;
        }
      }
      expect(stoppedAtStop, isTrue);

      final pausedBus = controller.buses.single;
      expect(pausedBus.dwellRemainingSeconds, greaterThan(0));

      // While dwelling, position must remain stationary on the next 1s step.
      controller.step(const Duration(seconds: 1));
      final stillPaused = controller.buses.single;
      expect(stillPaused.position, equals(pausedBus.position));
      expect(
        stillPaused.dwellRemainingSeconds,
        lessThan(pausedBus.dwellRemainingSeconds),
      );

      // After waiting out the dwell period, the bus resumes moving.
      for (var i = 0; i < 10; i++) {
        controller.step(const Duration(seconds: 1));
      }
      final resumed = controller.buses.single;
      expect(resumed.isStopped, isFalse);
      expect(resumed.position, isNot(equals(pausedBus.position)));
    });

    test('updates passengers dynamically when crossing stop checkpoints', () {
      const repo = MockBusRepository();
      final controller = BusSimulationController(routes: [repo.routes.first]);
      addTearDown(controller.dispose);

      final initialPassengers = controller.buses
          .map((bus) => bus.passengers)
          .toList();

      // Advance ~5 minutes of realistic-speed simulated time so buses reach stops.
      for (var i = 0; i < 300; i++) {
        controller.step(const Duration(seconds: 1));
      }

      var anyChanged = false;
      for (var i = 0; i < controller.buses.length; i++) {
        final bus = controller.buses[i];
        expect(bus.passengers, inInclusiveRange(4, bus.capacity + 10));
        expect(
          bus.occupancy,
          equals(occupancyFromCount(bus.passengers, bus.capacity)),
        );
        if (bus.passengers != initialPassengers[i]) {
          anyChanged = true;
        }
      }
      expect(anyChanged, isTrue);
    });

    test('reportPassengers updates count and holds during cooldown', () {
      const repo = MockBusRepository();
      final controller = BusSimulationController(
        routes: [repo.routes.first],
        userReportCooldown: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);

      final targetId = controller.buses.first.id;
      controller.reportPassengers(targetId, 17);

      final reported = controller.busById(targetId)!;
      expect(reported.passengers, equals(17));
      expect(reported.occupancy, equals(Occupancy.light));
      expect(reported.hasUserReport, isTrue);
      expect(reported.updated, equals('agora · seu relato'));

      // Even if the bus crosses checkpoints during the 30s cooldown, count stays 17.
      for (var i = 0; i < 20; i++) {
        controller.step(const Duration(seconds: 1));
      }
      expect(controller.busById(targetId)!.passengers, equals(17));
    });
  });
}
