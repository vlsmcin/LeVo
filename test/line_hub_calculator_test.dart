import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:levo/data/bus_stop_repository.dart';
import 'package:levo/data/mock_bus_repository.dart';
import 'package:levo/models/city_mode.dart';
import 'package:levo/models/community_alert.dart';
import 'package:levo/models/simulated_bus.dart';
import 'package:levo/services/arrival_eta_calculator.dart';
import 'package:levo/services/line_hub_calculator.dart';

void main() {
  group('LineHubCalculator — geometry & directional legs', () {
    test('orders Recife bi-directional stops forward on outbound and reversed on inbound', () async {
      final repo = BusStopRepository(
        mockBusRepository: const MockBusRepository(city: TransitCity.recife),
      );
      final route107 = repo.routes.first;
      final stops = (await repo.fetchLineStops()).stops;
      final etaCalc = ArrivalEtaCalculator();
      final hubCalc = LineHubCalculator(etaCalculator: etaCalc);

      final outboundBus = SimulatedBus(
        id: '107_A',
        route: route107,
        busName: 'Marcopolo Torino',
        busNumber: '107-014',
        passengers: 30,
        capacity: 72,
        progress: 0.30,
        direction: 1,
        position: route107.path[10],
        bearingDegrees: 20,
        speedMetersPerSecond: 7.0,
        minutesFromNow: 4,
        updated: 'agora',
      );
      final inboundBus = outboundBus.copyWith(
        progress: 0.70,
        direction: -1,
      );

      final outboundSnap = hubCalc.buildSnapshot(
        route: route107,
        direction: LineDirection.outbound,
        allStops: stops,
        fleetBuses: [outboundBus, inboundBus],
      );
      final inboundSnap = hubCalc.buildSnapshot(
        route: route107,
        direction: LineDirection.inbound,
        allStops: stops,
        fleetBuses: [outboundBus, inboundBus],
      );

      expect(outboundSnap.stops.length, greaterThan(10));
      expect(outboundSnap.stops.first.stop.id, equals('stop:107-ti-recife'));
      expect(inboundSnap.stops.first.stop.id, equals(outboundSnap.stops.last.stop.id));
      expect(inboundSnap.stops.last.stop.id, equals('stop:107-ti-recife'));

      expect(outboundSnap.outboundBusCount, equals(1));
      expect(outboundSnap.inboundBusCount, equals(1));
      expect(outboundSnap.busPlacements, hasLength(1));
      expect(inboundSnap.busPlacements, hasLength(1));
    });

    test('direction-aware ETA penalizes opposite-direction bus until terminal turnaround', () async {
      final repo = BusStopRepository(
        mockBusRepository: const MockBusRepository(city: TransitCity.recife),
      );
      final route107 = repo.routes.first;
      final stops = (await repo.fetchLineStops()).stops;
      final nerdStop = stops.firstWhere((s) => s.id == 'stop:shared-nerd');
      final etaCalc = ArrivalEtaCalculator();

      // Bus A at progress 0.12 heading outbound (+1) toward NERD (~0.23).
      final rightWayBus = SimulatedBus(
        id: '107_right',
        route: route107,
        busName: 'Torino',
        busNumber: '107-R',
        passengers: 25,
        capacity: 72,
        progress: 0.12,
        direction: 1,
        position: route107.path.first,
        bearingDegrees: 30,
        speedMetersPerSecond: 6.5,
        minutesFromNow: 3,
        updated: 'agora',
      );

      // Bus B slightly past NERD (progress 0.27) heading inbound (-1) back to TI Recife.
      // Without targetDirection it passes NERD very soon, going the WRONG way;
      // with targetDirection = +1 it must reach TI Recife (0.0), turn around, and return to NERD.
      final upcomingOutbound = etaCalc.calculateUpcomingForRouteStop(
        route: route107,
        stop: nerdStop,
        buses: [
          SimulatedBus(
            id: '107_wrong',
            route: route107,
            busName: 'Torino',
            busNumber: '107-W',
            passengers: 25,
            capacity: 72,
            progress: 0.27,
            direction: -1,
            position: route107.path.first,
            bearingDegrees: 210,
            speedMetersPerSecond: 6.5,
            minutesFromNow: 1,
            updated: 'agora',
          ),
          rightWayBus,
        ],
        targetDirection: 1,
      );

      expect(upcomingOutbound.first.bus.busNumber, equals('107-R'));
      expect(
        upcomingOutbound.last.etaSeconds,
        greaterThan(upcomingOutbound.first.etaSeconds),
      );
    });

    test('partitions Rio Copacabana one-way loop into Barata Ribeiro (Ida) and N. Sra. de Copacabana (Volta)', () async {
      final repo = BusStopRepository(
        mockBusRepository: const MockBusRepository(
          city: TransitCity.rioCopacabana,
        ),
      );
      final route483 = repo.routes.first;
      final stops = (await repo.fetchLineStops()).stops;
      final hubCalc = LineHubCalculator();

      final outboundSnap = hubCalc.buildSnapshot(
        route: route483,
        direction: LineDirection.outbound,
        allStops: stops,
        fleetBuses: const [],
      );
      final inboundSnap = hubCalc.buildSnapshot(
        route: route483,
        direction: LineDirection.inbound,
        allStops: stops,
        fleetBuses: const [],
      );

      final outboundIds = outboundSnap.stops.map((s) => s.stop.id).toSet();
      final inboundIds = inboundSnap.stops.map((s) => s.stop.id).toSet();

      // Barata Ribeiro stop belongs exclusively to outbound; N. Sra. de Copacabana stop to inbound.
      expect(outboundIds, contains('stop:rio-siqueira-ida'));
      expect(outboundIds, isNot(contains('stop:rio-bolivar')));
      expect(inboundIds, contains('stop:rio-bolivar'));
      expect(inboundIds, isNot(contains('stop:rio-siqueira-ida')));

      // Shared turnaround terminal Praça General Osório anchors the end of Ida and start of Volta.
      expect(outboundIds, contains('stop:rio-general-osorio'));
      expect(inboundIds, contains('stop:rio-general-osorio'));

      final bolivarStop = stops.firstWhere((s) => s.id == 'stop:rio-bolivar');
      expect(
        hubCalc.exclusiveDirectionForStop(route483, bolivarStop),
        equals(LineDirection.inbound),
      );
    });

    test('matches corridor RoadAlerts within threshold and ignores distant alerts', () async {
      final repo = BusStopRepository(
        mockBusRepository: const MockBusRepository(city: TransitCity.recife),
      );
      final route107 = repo.routes.first;
      final stops = (await repo.fetchLineStops()).stops;
      final hubCalc = LineHubCalculator();
      final now = DateTime(2026, 12, 13, 20, 0);

      final onCorridorAlert = RoadAlert(
        id: 'on_107',
        city: TransitCity.recife,
        type: RoadAlertType.trafficJam,
        location: const LatLng(-8.0659, -34.8772), // Martins de Barros on 107
        streetLabel: 'Av. Martins de Barros',
        reporterName: 'Mariana',
        createdAt: now,
        confirmations: 5,
      );
      final farOffAlert = RoadAlert(
        id: 'off_107',
        city: TransitCity.recife,
        type: RoadAlertType.hazard,
        location: const LatLng(-8.1099, -34.8908), // Boa Viagem (Linha 032 only)
        streetLabel: 'Av. Conselheiro Aguiar',
        reporterName: 'Carlos',
        createdAt: now,
        confirmations: 4,
      );

      final snap = hubCalc.buildSnapshot(
        route: route107,
        direction: LineDirection.outbound,
        allStops: stops,
        fleetBuses: const [],
        cityRoadAlerts: [onCorridorAlert, farOffAlert],
      );

      expect(snap.corridorAlerts, hasLength(1));
      expect(snap.corridorAlerts.single.alert.id, equals('on_107'));
      expect(snap.corridorAlerts.single.nearestStopName, isNotNull);
    });
  });

  group('LineHubCalculator — smart boarding recommendation', () {
    final dummyRoute = const MockBusRepository().routes.first;
    final hubCalc = LineHubCalculator();

    UpcomingLineBus makeUpcoming({
      required String number,
      required int minutes,
      required int passengers,
      int capacity = 72,
    }) {
      final bus = SimulatedBus(
        id: '107_$number',
        route: dummyRoute,
        busName: 'Torino',
        busNumber: number,
        passengers: passengers,
        capacity: capacity,
        progress: 0.2,
        direction: 1,
        position: dummyRoute.path.first,
        bearingDegrees: 0,
        speedMetersPerSecond: 6.5,
        minutesFromNow: minutes,
        updated: 'agora',
      );
      return UpcomingLineBus(
        bus: bus,
        arrival: bus.toBusArrival(),
        etaSeconds: minutes * 60.0,
      );
    }

    test('recommends 1st bus when it has light occupancy and no alerts', () {
      final rec = hubCalc.recommendBus(
        upcoming: [
          makeUpcoming(number: '107-A', minutes: 3, passengers: 22),
          makeUpcoming(number: '107-B', minutes: 8, passengers: 18),
        ],
        alertsForBus: (_) => const [],
      );

      expect(rec, isNotNull);
      expect(rec!.recommendedIndex, equals(0));
      expect(rec.tone, equals(RecommendationTone.goFirst));
      expect(rec.headline, contains('Embarque no 1º ônibus'));
    });

    test('recommends waiting for 2nd bus when 1st is overcrowded and 2nd is nearby & light', () {
      final rec = hubCalc.recommendBus(
        upcoming: [
          makeUpcoming(number: '107-A', minutes: 3, passengers: 76), // Intense
          makeUpcoming(number: '107-B', minutes: 9, passengers: 24), // Light (+6 min)
        ],
        alertsForBus: (_) => const [],
      );

      expect(rec, isNotNull);
      expect(rec!.recommendedIndex, equals(1));
      expect(rec.tone, equals(RecommendationTone.waitBetter));
      expect(rec.headline, contains('Aguarde o 2º ônibus'));
      expect(rec.explanation, contains('107-B'));
    });

    test('recommends waiting when 1st bus has broken or no-AC alert and 2nd is healthy', () {
      final brokenAlert = BusAlert(
        id: 'a1',
        city: TransitCity.recife,
        busNumber: '107-A',
        routeCode: '107',
        type: BusAlertType.broken,
        reporterName: 'Ana',
        createdAt: DateTime(2026, 12, 13),
      );

      final rec = hubCalc.recommendBus(
        upcoming: [
          makeUpcoming(number: '107-A', minutes: 2, passengers: 25),
          makeUpcoming(number: '107-B', minutes: 10, passengers: 30),
        ],
        alertsForBus: (busNumber) =>
            busNumber == '107-A' ? [brokenAlert] : const [],
      );

      expect(rec, isNotNull);
      expect(rec!.recommendedIndex, equals(1));
      expect(rec.tone, equals(RecommendationTone.cautionAlert));
      expect(rec.headline, contains('Aguarde o 2º ônibus'));
      expect(rec.explanation, contains('quebrado'));
    });

    test('sticks with 1st bus when 1st is full but 2nd bus is 22 minutes behind', () {
      final rec = hubCalc.recommendBus(
        upcoming: [
          makeUpcoming(number: '107-A', minutes: 4, passengers: 64), // Full
          makeUpcoming(number: '107-B', minutes: 26, passengers: 20), // +22 min
        ],
        alertsForBus: (_) => const [],
      );

      expect(rec, isNotNull);
      expect(rec!.recommendedIndex, equals(0));
      expect(rec.headline, contains('Embarque no 1º ônibus'));
      expect(rec.explanation, contains('+22 min'));
    });
  });
}
