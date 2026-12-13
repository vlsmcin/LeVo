import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:levo/data/bus_stop_repository.dart';
import 'package:levo/data/mock_bus_repository.dart';
import 'package:levo/models/bus_route.dart';
import 'package:levo/models/bus_stop.dart';
import 'package:levo/models/city_mode.dart';
import 'package:levo/models/simulated_bus.dart';
import 'package:levo/screens/line_arrivals_screen.dart';
import 'package:levo/services/bus_fleet_controller.dart';
import 'package:levo/services/community_alerts_controller.dart';

class _ControlledFleetController extends BusFleetController {
  _ControlledFleetController({
    required List<SimulatedBus> initialBuses,
    this.liveGps = false,
    this.notice,
  }) : _buses = List<SimulatedBus>.of(initialBuses);

  final List<SimulatedBus> _buses;
  final bool liveGps;
  String? notice;
  int refreshCalls = 0;

  @override
  List<SimulatedBus> get buses => List<SimulatedBus>.unmodifiable(_buses);

  @override
  bool get isRunning => false;

  @override
  bool get isLiveGps => liveGps;

  @override
  String? get statusNotice => notice;

  @override
  void start() {}

  @override
  void stop() {}

  @override
  Future<void> refreshNow() async {
    refreshCalls++;
    notifyListeners();
  }

  @override
  void reportPassengers(String busId, int passengers) {
    for (var i = 0; i < _buses.length; i++) {
      if (_buses[i].id == busId) {
        _buses[i] = _buses[i].copyWith(
          passengers: passengers,
          updated: 'agora · seu relato',
          hasUserReport: true,
        );
      }
    }
    notifyListeners();
  }

  @override
  void reportPassengersByNumber(String busNumber, int passengers) {
    for (var i = 0; i < _buses.length; i++) {
      if (_buses[i].busNumber == busNumber) {
        _buses[i] = _buses[i].copyWith(
          passengers: passengers,
          updated: 'agora · seu relato',
          hasUserReport: true,
        );
      }
    }
    notifyListeners();
  }
}

void main() {
  late BusRoute route107;
  late List<BusStop> recifeStops;

  setUpAll(() async {
    final repo = BusStopRepository(
      mockBusRepository: const MockBusRepository(city: TransitCity.recife),
    );
    route107 = repo.routes.first;
    recifeStops = (await repo.fetchLineStops()).stops;
  });

  testWidgets(
    'renders live fleet, corridor alerts, smart wait recommendation, and syncs passenger & alert reports',
    (tester) async {
      final nerdStop = recifeStops.firstWhere(
        (s) => s.id == 'stop:shared-nerd',
      );
      // Bus 1 close to NERD, overcrowded (76/72).
      final crowdedFirstBus = SimulatedBus(
        id: '107_107-014',
        route: route107,
        busName: 'Marcopolo Torino',
        busNumber: '107-014',
        passengers: 76,
        capacity: 72,
        progress: 0.17,
        direction: 1,
        position: route107.path[8],
        bearingDegrees: 25,
        speedMetersPerSecond: 6.5,
        minutesFromNow: 2,
        updated: 'há 1 min',
      );
      // Bus 2 slightly behind on TI Recife -> NERD segment, light occupancy (20/72).
      final lightSecondBus = SimulatedBus(
        id: '107_107-022',
        route: route107,
        busName: 'Caio Apache VIP',
        busNumber: '107-022',
        passengers: 20,
        capacity: 72,
        progress: 0.05,
        direction: 1,
        position: route107.path[2],
        bearingDegrees: 25,
        speedMetersPerSecond: 6.5,
        minutesFromNow: 5,
        updated: 'há 2 min',
      );

      final fleet = _ControlledFleetController(
        initialBuses: [crowdedFirstBus, lightSecondBus],
      );
      final alerts = CommunityAlertsController();
      addTearDown(fleet.dispose);
      addTearDown(alerts.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: LineArrivalsScreen(
            route: route107,
            city: TransitCity.recife,
            stops: recifeStops,
            referenceLocation: nerdStop.location,
            fleetController: fleet,
            alertsController: alerts,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header shows live fleet count and no legacy prototype disclaimers.
      expect(find.text('Protótipo com dados simulados'), findsNothing);
      expect(find.textContaining('2 ônibus ativos'), findsOneWidget);

      // Auto-selects nearest stop (Parada NERD / Porto Digital).
      expect(find.text('Mais próxima'), findsOneWidget);
      expect(find.text('Parada NERD / Porto Digital'), findsWidgets);

      // Seeded Recife road alerts along Linha 107 appear in the corridor alerts strip.
      expect(find.textContaining('Alertas no trajeto'), findsOneWidget);
      expect(find.text('Trânsito intenso'), findsOneWidget);

      // Smart recommendation advises waiting for the 2nd bus because 1st is overcrowded (76/72).
      expect(find.textContaining('Aguarde o 2º ônibus'), findsOneWidget);
      expect(find.text('Melhor escolha'), findsOneWidget);

      // Tap 1st bus card to open BusDetailsScreen and update occupancy to Light (18) + report "Sem ar".
      final firstBusCard = find.byKey(
        const ValueKey('upcoming_bus_card_107_107-014'),
      );
      await tester.ensureVisible(firstBusCard);
      await tester.tap(firstBusCard);
      await tester.pumpAndSettle();
      expect(find.text('Detalhes do ônibus'), findsOneWidget);

      final passengerField = find.byKey(const Key('passenger_count_field'));
      await tester.ensureVisible(passengerField);
      await tester.enterText(passengerField, '18');
      await tester.ensureVisible(find.text('Enviar'));
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();

      // Report a BusAlert ("Sem ar") right from BusDetailsScreen, verifying alertsController is wired!
      final noAcChip = find.byKey(const ValueKey('details_bus_chip_noAc'));
      await tester.ensureVisible(noAcChip);
      await tester.tap(noAcChip);
      await tester.pumpAndSettle();
      final submitAlertBtn = find.byKey(
        const Key('details_submit_bus_alert_button'),
      );
      await tester.ensureVisible(submitAlertBtn);
      await tester.tap(submitAlertBtn);
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Line Hub immediately reflects updated passenger count (18/72) AND the new "Sem ar" badge!
      expect(find.text('18/72 pessoas'), findsOneWidget);
      expect(find.text('Sem ar'), findsWidgets);
    },
  );

  testWidgets(
    'toggles Sentido, selects stop on route thermometer, and returns map focus requests',
    (tester) async {
      final busOutbound = SimulatedBus(
        id: '107_out',
        route: route107,
        busName: 'Torino',
        busNumber: '107-OUT',
        passengers: 28,
        capacity: 72,
        progress: 0.20,
        direction: 1,
        position: route107.path[8],
        bearingDegrees: 25,
        speedMetersPerSecond: 6.5,
        minutesFromNow: 3,
        updated: 'agora',
      );
      final busInbound = SimulatedBus(
        id: '107_in',
        route: route107,
        busName: 'Torino',
        busNumber: '107-IN',
        passengers: 45,
        capacity: 72,
        progress: 0.65,
        direction: -1,
        position: route107.path[25],
        bearingDegrees: 205,
        speedMetersPerSecond: 6.5,
        minutesFromNow: 6,
        updated: 'agora',
      );

      final fleet = _ControlledFleetController(
        initialBuses: [busOutbound, busInbound],
      );
      addTearDown(fleet.dispose);

      LineMapFocusRequest? capturedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  capturedResult = await Navigator.of(context)
                      .push<LineMapFocusRequest>(
                        MaterialPageRoute<LineMapFocusRequest>(
                          builder: (_) => LineArrivalsScreen(
                            route: route107,
                            city: TransitCity.recife,
                            stops: recifeStops,
                            initialStop: recifeStops.first,
                            fleetController: fleet,
                          ),
                        ),
                      );
                },
                child: const Text('Open Hub'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Hub'));
      await tester.pumpAndSettle();

      // Switch to Volta (Sentido TI Recife) and verify inbound thermometer bus pill appears.
      await tester.tap(find.byKey(const Key('direction_tab_inbound')));
      await tester.pumpAndSettle();

      final inboundThermometerBus = find.byKey(
        const ValueKey('thermometer_bus_107_in'),
      );
      await tester.ensureVisible(inboundThermometerBus);
      await tester.pumpAndSettle();
      expect(inboundThermometerBus, findsOneWidget);

      // Tap a stop in the thermometer to make it the active boarding stop.
      final cesarStopRow = find.byKey(
        const ValueKey('thermometer_stop_stop:107-cesar-school'),
      );
      await tester.ensureVisible(cesarStopRow);
      await tester.pumpAndSettle();
      await tester.tap(cesarStopRow);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('focus_stop_on_map_stop:107-cesar-school')),
        findsOneWidget,
      );

      // Tap "Ver no mapa" on an upcoming bus card to pop FocusBusOnMap.
      final focusBusButton = find.byKey(
        const ValueKey('bus_card_map_button_107_in'),
      );
      await tester.ensureVisible(focusBusButton);
      await tester.pumpAndSettle();
      await tester.tap(focusBusButton);
      await tester.pumpAndSettle();

      expect(capturedResult, isA<FocusBusOnMap>());
      expect((capturedResult! as FocusBusOnMap).bus.id, equals('107_in'));
    },
  );

  testWidgets(
    'shows transparent empty live GPS status in Rio Copacabana when 0 SMTR buses are active',
    (tester) async {
      final rioRepo = BusStopRepository(
        mockBusRepository: const MockBusRepository(
          city: TransitCity.rioCopacabana,
        ),
      );
      final route483 = rioRepo.routes.first;
      final rioStops = (await rioRepo.fetchLineStops()).stops;

      final emptyLiveFleet = _ControlledFleetController(
        initialBuses: const [],
        liveGps: true,
        notice: 'Nenhum ônibus 483/456 em Copacabana agora',
      );
      addTearDown(emptyLiveFleet.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: LineArrivalsScreen(
            route: route483,
            city: TransitCity.rioCopacabana,
            stops: rioStops,
            fleetController: emptyLiveFleet,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GPS ao vivo · SMTR'), findsOneWidget);
      expect(
        find.text('Nenhum ônibus 483/456 em Copacabana agora'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('empty_fleet_refresh_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('empty_fleet_refresh_button')));
      await tester.pump();
      expect(emptyLiveFleet.refreshCalls, equals(1));
    },
  );
}
