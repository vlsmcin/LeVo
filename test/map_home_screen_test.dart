import 'package:deslota/data/bus_stop_repository.dart';
import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/models/bus_route.dart';
import 'package:deslota/models/bus_stop.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/screens/map_home_screen.dart';
import 'package:deslota/services/bus_fleet_controller.dart';
import 'package:deslota/services/bus_simulation_controller.dart';
import 'package:deslota/services/location_service.dart';
import 'package:deslota/services/rio_smtr_bus_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeLocationService extends LocationService {
  const _FakeLocationService();

  @override
  Future<LocationResult> resolveInitialLocation() async =>
      const LocationResult(
        position: LocationService.recifeCenter,
        isUserLocation: true,
      );
}

class _FakeBusStopRepository extends BusStopRepository {
  _FakeBusStopRepository() : super(mockBusRepository: const MockBusRepository());

  @override
  Future<StopFetchResult> fetchLineStops({int refreshSeed = 0}) async {
    final route207 = routes.first;
    final route522 = routes[1];
    return StopFetchResult(
      usedFallback: false,
      stops: [
        BusStop(
          id: 'osm:1',
          name: 'Parada Conde da Boa Vista',
          subtitle: 'Av. Conde da Boa Vista',
          location: LocationService.recifeCenter,
          isLiveOsmData: false,
          lineRefs: const ['207', '522'],
          nextBuses: [
            StopBusArrival(route: route207, arrival: route207.arrivals.first),
            StopBusArrival(route: route522, arrival: route522.arrivals.first),
          ],
        ),
        BusStop(
          id: 'osm:2',
          name: 'Parada Derby',
          subtitle: 'Praça do Derby',
          location: const LatLng(-8.0572, -34.8840),
          isLiveOsmData: false,
          lineRefs: const ['522'],
          nextBuses: [
            StopBusArrival(route: route522, arrival: route522.arrivals[1]),
          ],
        ),
      ],
    );
  }
}

class _FakeRioSmtrService extends RioSmtrBusService {
  _FakeRioSmtrService();

  @override
  Future<List<RioLiveVehicle>> fetchVehicles({
    required List<String> serviceCodes,
    bool filterToCopacabana = true,
  }) async => [
    RioLiveVehicle(
      idVeiculo: 'B31084',
      servico: '483',
      sentido: 'volta',
      position: const LatLng(-22.9716, -43.1862),
      speedKmh: 22.0,
      bearingDegrees: 50,
      timestamp: DateTime.now().toUtc(),
    ),
    RioLiveVehicle(
      idVeiculo: 'B71007',
      servico: '456',
      sentido: 'ida',
      position: const LatLng(-22.9722, -43.1892),
      speedKmh: 0.0,
      bearingDegrees: 205,
      timestamp: DateTime.now().toUtc(),
    ),
  ];
}

void main() {
  Widget buildTestApp({
    TransitCity initialCity = TransitCity.recife,
    BusFleetController? simulationController,
    RioSmtrBusService? rioSmtrService,
    bool enableLiveSimulation = false,
  }) => MaterialApp(
    home: MapHomeScreen(
      initialCity: initialCity,
      repository: _FakeBusStopRepository(),
      locationService: const _FakeLocationService(),
      simulationController: simulationController,
      rioSmtrService: rioSmtrService,
      enableNetworkTiles: false,
      enableLiveSimulation: enableLiveSimulation,
    ),
  );

  testWidgets('starts clean without idle tray, opens stop sheet on pin tap, and navigates', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // Idle map should stay minimal without a bottom tray or stop details sheet.
    expect(find.text('Próximos ônibus nesta parada'), findsNothing);
    expect(find.byKey(const ValueKey('stop_pin_osm:1')), findsOneWidget);

    // Tap the stop pin on the map.
    await tester.tap(find.byKey(const ValueKey('stop_pin_osm:1')));
    await tester.pumpAndSettle();

    // Verify upcoming buses with people count / capacity appear in the sheet.
    expect(find.text('Próximos ônibus nesta parada'), findsOneWidget);
    expect(find.text('Parada Conde da Boa Vista'), findsOneWidget);
    expect(find.text('68/72 pessoas'), findsOneWidget);
    expect(find.text('24/72 pessoas'), findsOneWidget);
    expect(find.byKey(const Key('refresh_stop_sheet_button')), findsOneWidget);

    // Tap the first bus to open BusDetailsScreen.
    await tester.tap(find.text('68/72 pessoas'));
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);

    // Go back to the map screen and open LineArrivalsScreen via 'Ver linha'.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver linha').first);
    await tester.pumpAndSettle();
    expect(find.text('Qual ônibus pegar?'), findsOneWidget);
  });

  testWidgets('search bar filters routes and stops', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('route_search_field')));
    await tester.enterText(
      find.byKey(const Key('route_search_field')),
      'Macaxeira',
    );
    await tester.pumpAndSettle();

    expect(find.text('LINHAS E TRAJETOS'), findsOneWidget);
    expect(find.text('Linha 207'), findsOneWidget);

    // Tap the route suggestion to filter stops and show active filter pill.
    await tester.tap(find.text('Linha 207'));
    await tester.pumpAndSettle();

    expect(find.text('Barro → Macaxeira'), findsWidgets);
  });

  testWidgets('renders route polylines, moving bus badges, and syncs user report', (
    tester,
  ) async {
    final centralRoute = BusRoute(
      name: 'Linha 207',
      origin: 'Barro',
      destination: 'Macaxeira',
      durationMinutes: 38,
      color: const Color(0xff2563eb),
      path: const [
        LatLng(-8.0578, -34.8855),
        LatLng(-8.0578, -34.8805),
      ],
      arrivals: const [
        BusArrival(
          minutesFromNow: 4,
          occupancy: Occupancy.full,
          updated: 'há 1 min',
          busName: 'Marcopolo Torino',
          busNumber: '305-014',
          passengers: 68,
          capacity: 72,
        ),
      ],
    );

    final simulationController = BusSimulationController(
      routes: [centralRoute],
    );
    addTearDown(simulationController.dispose);

    await tester.pumpWidget(
      buildTestApp(simulationController: simulationController),
    );
    await tester.pumpAndSettle();

    // Only the 2 curated routes render as polylines on the map.
    final polylineLayer = tester.widget<PolylineLayer<String>>(
      find.byType(PolylineLayer<String>),
    );
    expect(polylineLayer.polylines, hasLength(2));

    // Moving bus badge shows a fullness-colored bus icon, passenger count, and line code.
    final busMarkerFinder = find.byKey(const ValueKey('bus_marker_207_305-014'));
    expect(busMarkerFinder, findsOneWidget);
    final busIconBefore = tester.widget<Icon>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byIcon(Icons.directions_bus_filled_rounded),
      ),
    );
    expect(busIconBefore.color, equals(Occupancy.full.color));
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('207')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('68')),
      findsOneWidget,
    );

    // Stepping the simulation updates the bus position on the map.
    final beforeCenter = tester.getCenter(busMarkerFinder);
    simulationController.step(const Duration(seconds: 3));
    await tester.pump();
    final afterCenter = tester.getCenter(busMarkerFinder);
    expect(afterCenter, isNot(equals(beforeCenter)));

    // Tapping the moving bus highlights its route and opens BusDetailsScreen.
    await tester.tap(busMarkerFinder);
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);

    // Submitting a new passenger report updates both the count and fullness icon color.
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '19');
    await tester.ensureVisible(find.text('Enviar'));
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Barro → Macaxeira'), findsOneWidget);
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('19')),
      findsOneWidget,
    );
    final busIconAfter = tester.widget<Icon>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byIcon(Icons.directions_bus_filled_rounded),
      ),
    );
    expect(busIconAfter.color, equals(Occupancy.light.color));
  });

  testWidgets('switches between Recife simulated and Rio Copacabana live GPS', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildTestApp(
        initialCity: TransitCity.recife,
        rioSmtrService: _FakeRioSmtrService(),
      ),
    );
    await tester.pumpAndSettle();

    // Starts in Recife simulated mode.
    expect(find.text('Simulado · 8 ônibus'), findsOneWidget);

    // Switch to Rio · Copacabana live GPS mode.
    await tester.tap(find.byKey(const Key('city_tab_rio')));
    await tester.pumpAndSettle();

    expect(find.text('Ao vivo · 2 ônibus'), findsOneWidget);
    final bus483Finder = find.byKey(const ValueKey('bus_marker_483_B31084'));
    expect(bus483Finder, findsOneWidget);
    expect(
      find.descendant(of: bus483Finder, matching: find.text('483')),
      findsOneWidget,
    );

    // Tapping a live Rio bus opens BusDetailsScreen and preserves user report.
    await tester.tap(bus483Finder);
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);
    expect(find.text('LINHA 483'), findsOneWidget);

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '12');
    await tester.ensureVisible(find.text('Enviar'));
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: bus483Finder, matching: find.text('12')),
      findsOneWidget,
    );

    // Switch back to Recife simulated mode.
    await tester.tap(find.byKey(const Key('city_tab_recife')));
    await tester.pumpAndSettle();
    expect(find.text('Simulado · 8 ônibus'), findsOneWidget);
  });
}
