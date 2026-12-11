import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/data/recife_route_paths.dart';
import 'package:deslota/data/rio_copacabana_paths.dart';
import 'package:deslota/models/bus_stop.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/models/simulated_bus.dart';
import 'package:deslota/services/arrival_eta_calculator.dart';
import 'package:deslota/services/bus_simulation_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('ArrivalEtaCalculator', () {
    test(
      'calculates deterministic medium-speed ETAs on Recife Porto Digital route and ticks down as bus approaches',
      () {
        final route107 = const MockBusRepository(
          city: TransitCity.recife,
        ).routes.first;
        final calculator = ArrivalEtaCalculator();

        // Target stop: Parada NERD / Porto Digital on Linha 107.
        final nerdStopRaw = RecifeRoutePaths.allLineStops.firstWhere(
          (s) => s.id == 'stop:shared-nerd',
        );
        final nerdStop = BusStop(
          id: nerdStopRaw.id,
          name: nerdStopRaw.name,
          location: nerdStopRaw.location,
          lineRefs: nerdStopRaw.lineRefs,
          nextBuses: const [],
        );

        final controller = BusSimulationController(routes: [route107]);
        addTearDown(controller.dispose);

        final arrivalsBefore = calculator.calculateForStop(
          stop: nerdStop,
          buses: controller.buses,
        );
        expect(arrivalsBefore, isNotEmpty);
        // Must be strictly sorted soonest-first.
        for (var i = 1; i < arrivalsBefore.length; i++) {
          expect(
            arrivalsBefore[i].arrival.minutesFromNow,
            greaterThanOrEqualTo(arrivalsBefore[i - 1].arrival.minutesFromNow),
          );
        }

        // Verify a bus directly approaching the stop decreases ETA over time.
        final nearBus = SimulatedBus(
          id: '107_near',
          route: route107,
          busName: 'Marcopolo Torino',
          busNumber: '107-A',
          passengers: 30,
          capacity: 72,
          progress: 0.15,
          direction: 1,
          position: route107.path.first,
          bearingDegrees: 30,
          speedMetersPerSecond: 7.0,
          minutesFromNow: 0,
          updated: 'agora',
        );
        final closerBus = nearBus.copyWith(progress: 0.22);

        final etaFarther = calculator.estimateEtaSeconds(
          bus: nearBus,
          stopLocation: nerdStop.location,
          mediumSpeedMps: 6.5,
        );
        final etaCloser = calculator.estimateEtaSeconds(
          bus: closerBus,
          stopLocation: nerdStop.location,
          mediumSpeedMps: 6.5,
        );
        expect(etaCloser, lessThan(etaFarther));
      },
    );

    test(
      'handles Rio Copacabana one-way loop heading alignment and stationary live buses cleanly',
      () {
        final route483 = const MockBusRepository(
          city: TransitCity.rioCopacabana,
        ).routes.first;
        final calculator = ArrivalEtaCalculator();

        // Southbound stop on Rua Barata Ribeiro (Siqueira Campos).
        final siqueiraRaw = RioCopacabanaPaths.allLineStops.firstWhere(
          (s) => s.id == 'stop:rio-siqueira-ida',
        );
        final siqueiraStop = BusStop(
          id: siqueiraRaw.id,
          name: siqueiraRaw.name,
          location: siqueiraRaw.location,
          lineRefs: siqueiraRaw.lineRefs,
          nextBuses: const [],
        );

        // Bus 1: southbound (bearing ~210°) on Barata Ribeiro just north of Siqueira Campos, stopped at red light (speed 0).
        final approachingBus = SimulatedBus(
          id: '483_B31001',
          route: route483,
          busName: 'Marcopolo Torino S',
          busNumber: 'B31001',
          passengers: 42,
          capacity: 72,
          progress: 0.5,
          direction: 1,
          position: const LatLng(-22.9682, -43.1852), // Cardeal Arcoverde (~600m north)
          bearingDegrees: 215,
          speedMetersPerSecond: 0.0,
          minutesFromNow: 0,
          updated: 'GPS ao vivo',
          dwellRemainingSeconds: 1.0,
        );

        // Bus 2: northbound (bearing ~40°) on parallel Av. N. Sra. de Copacabana -> must wrap around loop, so higher ETA.
        final oppositeSideBus = SimulatedBus(
          id: '483_B31002',
          route: route483,
          busName: 'Marcopolo Torino S',
          busNumber: 'B31002',
          passengers: 55,
          capacity: 72,
          progress: 0.5,
          direction: -1,
          position: const LatLng(-22.9710, -43.1868), // Figueiredo de Magalhaes (northbound!)
          bearingDegrees: 40,
          speedMetersPerSecond: 6.5,
          minutesFromNow: 0,
          updated: 'GPS ao vivo',
        );

        final arrivals = calculator.calculateForStop(
          stop: siqueiraStop,
          buses: [oppositeSideBus, approachingBus],
        );

        expect(arrivals, hasLength(2));
        // Approaching southbound bus (even while stopped at speed 0!) arrives first using medium speed.
        expect(arrivals.first.arrival.busNumber, equals('B31001'));
        expect(arrivals.first.arrival.minutesFromNow, inInclusiveRange(1, 5));
        // Opposite-side northbound bus must complete the loop first.
        expect(arrivals.last.arrival.busNumber, equals('B31002'));
        expect(
          arrivals.last.arrival.minutesFromNow,
          greaterThan(arrivals.first.arrival.minutesFromNow),
        );
      },
    );
  });
}
