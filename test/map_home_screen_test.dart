import 'package:levo/data/bus_stop_repository.dart';
import 'package:levo/data/mock_bus_repository.dart';
import 'package:levo/models/bus_route.dart';
import 'package:levo/models/bus_stop.dart';
import 'package:levo/models/city_mode.dart';
import 'package:levo/screens/map_home_screen.dart';
import 'package:levo/services/bus_fleet_controller.dart';
import 'package:levo/services/bus_simulation_controller.dart';
import 'package:levo/services/community_alerts_controller.dart';
import 'package:levo/services/location_service.dart';
import 'package:levo/services/rio_smtr_bus_service.dart';
import 'package:levo/widgets/simulated_bus_marker.dart';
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
    final route107 = routes.first;
    final route032 = routes[1];
    return StopFetchResult(
      usedFallback: false,
      stops: [
        BusStop(
          id: 'osm:1',
          name: 'Parada NERD / Porto Digital',
          subtitle: 'Rua Madre de Deus · Bairro do Recife',
          location: LocationService.recifeCenter,
          isLiveOsmData: false,
          lineRefs: const ['107', '032'],
          nextBuses: [
            StopBusArrival(route: route107, arrival: route107.arrivals.first),
            StopBusArrival(route: route032, arrival: route032.arrivals.first),
          ],
        ),
        BusStop(
          id: 'osm:2',
          name: 'Parada Cais do Apolo',
          subtitle: 'Porto Digital',
          location: const LatLng(-8.0620, -34.8738),
          isLiveOsmData: false,
          lineRefs: const ['032'],
          nextBuses: [
            StopBusArrival(route: route032, arrival: route032.arrivals[1]),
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
    CommunityAlertsController? alertsController,
    bool enableLiveSimulation = false,
  }) => MaterialApp(
    home: MapHomeScreen(
      initialCity: initialCity,
      repository: _FakeBusStopRepository(),
      locationService: const _FakeLocationService(),
      simulationController: simulationController,
      rioSmtrService: rioSmtrService,
      alertsController: alertsController,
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

    // Verify upcoming buses with calculated ETAs and people count / capacity appear in the sheet.
    expect(find.text('Próximos ônibus nesta parada'), findsOneWidget);
    expect(find.text('Parada NERD / Porto Digital'), findsOneWidget);
    expect(find.text('ETA por vel. média'), findsOneWidget);
    final peopleLabelFinder = find.textContaining('/72 pessoas');
    expect(peopleLabelFinder, findsAtLeastNWidgets(1));
    expect(find.byKey(const Key('refresh_stop_sheet_button')), findsOneWidget);

    // Tap the soonest bus to open BusDetailsScreen.
    await tester.tap(peopleLabelFinder.first);
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);

    // Go back to the map screen and open LineArrivalsScreen via 'Ver linha'.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver linha').first);
    await tester.pumpAndSettle();
    expect(find.text('Na sua parada'), findsOneWidget);
    expect(find.text('Trajeto e paradas'), findsOneWidget);
    expect(find.text('Parada NERD / Porto Digital'), findsWidgets);

    // Focusing a bus from the Line Hub returns to the map and opens its BusPreviewSheet.
    final viewBusOnMap = find.text('Ver no mapa').first;
    await tester.ensureVisible(viewBusOnMap);
    await tester.pumpAndSettle();
    await tester.tap(viewBusOnMap);
    await tester.pumpAndSettle();
    expect(find.text('Reportar aviso neste ônibus'), findsOneWidget);
  });

  testWidgets('search bar filters routes and stops', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('route_search_field')));
    await tester.enterText(
      find.byKey(const Key('route_search_field')),
      'Porto Digital',
    );
    await tester.pumpAndSettle();

    expect(find.text('LINHAS E TRAJETOS'), findsOneWidget);
    expect(find.text('Linha 107'), findsOneWidget);

    // Tap the route suggestion to filter stops and show active filter pill.
    await tester.tap(find.text('Linha 107'));
    await tester.pumpAndSettle();

    expect(find.text('TI Recife → Cruz Cabugá (Porto Digital)'), findsWidgets);
  });

  testWidgets('renders route polylines, moving bus badges, and syncs user report', (
    tester,
  ) async {
    final centralRoute = BusRoute(
      name: 'Linha 107',
      origin: 'TI Recife',
      destination: 'Cruz Cabugá (Porto Digital)',
      durationMinutes: 26,
      color: const Color(0xff2563eb),
      path: const [
        LatLng(-8.0632, -34.8780),
        LatLng(-8.0632, -34.8732),
      ],
      arrivals: const [
        BusArrival(
          minutesFromNow: 4,
          occupancy: Occupancy.full,
          updated: 'há 1 min',
          busName: 'Marcopolo Torino',
          busNumber: '107-014',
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

    // Moving bus renders a top-down drawn bus colored by fullness, with passenger count and line code.
    final busMarkerFinder = find.byKey(const ValueKey('bus_marker_107_107-014'));
    expect(busMarkerFinder, findsOneWidget);
    final busPaintBefore = tester.widget<CustomPaint>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is BusDrawingPainter,
        ),
      ),
    );
    expect(
      (busPaintBefore.painter! as BusDrawingPainter).bodyColor,
      equals(Occupancy.full.color),
    );
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('107')),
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

    // Tapping the moving bus highlights its route and opens BusPreviewSheet on the map (does NOT open route/details page immediately).
    await tester.tap(busMarkerFinder);
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsNothing);
    expect(find.text('Marcopolo Torino · Ônibus 107-014'), findsOneWidget);
    expect(find.text('Reportar aviso neste ônibus'), findsOneWidget);

    // Opening full details from the preview sheet allows submitting a passenger count report.
    await tester.tap(
      find.byKey(const Key('open_bus_details_from_preview_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);

    // Submitting a new passenger report updates both the count and fullness icon color.
    final passengerField = find.byKey(const Key('passenger_count_field'));
    await tester.ensureVisible(passengerField);
    await tester.enterText(passengerField, '19');
    await tester.ensureVisible(find.text('Enviar'));
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(
      find.text('TI Recife → Cruz Cabugá (Porto Digital)'),
      findsWidgets,
    );
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('19')),
      findsOneWidget,
    );
    final busPaintAfter = tester.widget<CustomPaint>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is BusDrawingPainter,
        ),
      ),
    );
    expect(
      (busPaintAfter.painter! as BusDrawingPainter).bodyColor,
      equals(Occupancy.light.color),
    );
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

    // Tapping a live Rio bus opens BusPreviewSheet first; user can then open details and report passengers.
    await tester.tap(bus483Finder);
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsNothing);
    expect(find.textContaining('Ônibus B31084'), findsOneWidget);

    await tester.tap(
      find.byKey(const Key('open_bus_details_from_preview_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Detalhes do ônibus'), findsOneWidget);
    expect(find.text('LINHA 483'), findsOneWidget);

    final passengerField = find.byKey(const Key('passenger_count_field'));
    await tester.ensureVisible(passengerField);
    await tester.enterText(passengerField, '12');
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

  testWidgets('tapping bus opens preview sheet to report broken/dirty alerts visible on map and stop sheet', (
    tester,
  ) async {
    final centralRoute = BusRoute(
      name: 'Linha 107',
      origin: 'TI Recife',
      destination: 'Cruz Cabugá (Porto Digital)',
      durationMinutes: 26,
      color: const Color(0xff2563eb),
      path: const [
        LatLng(-8.0632, -34.8780),
        LatLng(-8.0632, -34.8732),
      ],
      arrivals: const [
        BusArrival(
          minutesFromNow: 4,
          occupancy: Occupancy.moderate,
          updated: 'há 1 min',
          busName: 'Marcopolo Torino',
          busNumber: '107-014',
          passengers: 40,
          capacity: 72,
        ),
      ],
    );

    final simulationController = BusSimulationController(
      routes: [centralRoute],
    );
    final alertsController = CommunityAlertsController(
      seedInitialAlerts: false,
    );
    addTearDown(simulationController.dispose);
    addTearDown(alertsController.dispose);

    await tester.pumpWidget(
      buildTestApp(
        simulationController: simulationController,
        alertsController: alertsController,
      ),
    );
    await tester.pumpAndSettle();

    final busMarkerFinder = find.byKey(const ValueKey('bus_marker_107_107-014'));
    expect(
      find.byKey(const ValueKey('bus_alert_badge_107_107-014')),
      findsNothing,
    );

    // Tapping bus shows line, bus name/number, and Waze report chips without navigating away.
    await tester.tap(busMarkerFinder);
    await tester.pumpAndSettle();
    expect(find.text('Linha 107'), findsWidgets);
    expect(find.text('Marcopolo Torino · Ônibus 107-014'), findsOneWidget);

    // Report that the bus is dirty ("Sujo") with an optional note.
    await tester.ensureVisible(
      find.byKey(const ValueKey('bus_alert_chip_dirty')),
    );
    await tester.tap(find.byKey(const ValueKey('bus_alert_chip_dirty')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('bus_alert_note_field')),
      'Piso molhado no fundo',
    );
    await tester.tap(find.byKey(const Key('submit_bus_alert_button')));
    await tester.pumpAndSettle();

    // Alert is immediately visible inside the preview sheet AND as a badge on the bus marker!
    expect(find.text('Ônibus sujo'), findsOneWidget);
    expect(find.text('“Piso molhado no fundo”'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bus_alert_badge_107_107-014')),
      findsOneWidget,
    );

    // Also report that the bus is broken ("Quebrado").
    await tester.ensureVisible(
      find.byKey(const ValueKey('bus_alert_chip_broken')),
    );
    await tester.tap(find.byKey(const ValueKey('bus_alert_chip_broken')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('submit_bus_alert_button')));
    await tester.pumpAndSettle();

    expect(find.text('Ônibus quebrado'), findsOneWidget);

    // Close bus preview sheet and tap stop pin: upcoming bus card shows the reported warnings!
    await tester.tap(find.byKey(const Key('close_bus_preview_sheet_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stop_pin_osm:1')));
    await tester.pumpAndSettle();
    expect(find.text('Quebrado'), findsOneWidget);
    expect(find.text('Sujo'), findsOneWidget);
  });

  testWidgets('adds Waze-style road warnings on the map and confirms/dismisses community alerts', (
    tester,
  ) async {
    final alertsController = CommunityAlertsController();
    addTearDown(alertsController.dispose);

    await tester.pumpWidget(buildTestApp(alertsController: alertsController));
    await tester.pumpAndSettle();

    // Pre-seeded community road alert pin is rendered on the Recife map.
    final seededPin = find.byKey(
      const ValueKey('road_alert_marker_seed_road_recife_1'),
    );
    expect(seededPin, findsOneWidget);

    // Tap the community road alert pin to inspect and confirm ("Ainda está lá").
    await tester.tap(seededPin);
    await tester.pumpAndSettle();
    expect(find.text('Trânsito intenso'), findsOneWidget);
    expect(find.text('Ainda está lá (5)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_road_alert_button')));
    await tester.pumpAndSettle();
    expect(find.text('Ainda está lá (6)'), findsOneWidget);

    // Close the existing alert sheet and report a new road warning via the floating "Alertar" button.
    await tester.tap(find.byKey(const Key('close_road_alert_sheet_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_road_report_button')));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar alerta na via'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('road_type_hazard')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('road_alert_note_field')),
      'Alagamento na faixa da direita',
    );
    await tester.tap(find.byKey(const Key('submit_road_alert_button')));
    await tester.pumpAndSettle();

    // Newly reported road alert pin appears on the map and opens its details card.
    expect(
      find.byKey(const ValueKey('road_alert_marker_road_alert_1')),
      findsOneWidget,
    );
    expect(find.text('Buraco / Alagamento'), findsOneWidget);
    expect(find.text('Alagamento na faixa da direita'), findsOneWidget);
    expect(find.textContaining('Reportado por Você'), findsOneWidget);

    // Dismissing ("Não está mais") clears the alert pin from the map.
    await tester.tap(find.byKey(const Key('dismiss_road_alert_button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('road_alert_marker_road_alert_1')),
      findsNothing,
    );
  });

  testWidgets('reports Superlotado and exact count directly on BusPreviewSheet occupancy bar', (
    tester,
  ) async {
    final centralRoute = BusRoute(
      name: 'Linha 107',
      origin: 'TI Recife',
      destination: 'Cruz Cabugá (Porto Digital)',
      durationMinutes: 26,
      color: const Color(0xff2563eb),
      path: const [
        LatLng(-8.0632, -34.8780),
        LatLng(-8.0632, -34.8732),
      ],
      arrivals: const [
        BusArrival(
          minutesFromNow: 4,
          occupancy: Occupancy.light,
          updated: 'há 1 min',
          busName: 'Marcopolo Torino',
          busNumber: '107-014',
          passengers: 24,
          capacity: 72,
        ),
      ],
    );

    final simulationController = BusSimulationController(
      routes: [centralRoute],
    );
    final alertsController = CommunityAlertsController(
      seedInitialAlerts: false,
    );
    addTearDown(simulationController.dispose);
    addTearDown(alertsController.dispose);

    await tester.pumpWidget(
      buildTestApp(
        simulationController: simulationController,
        alertsController: alertsController,
      ),
    );
    await tester.pumpAndSettle();

    final busMarkerFinder = find.byKey(const ValueKey('bus_marker_107_107-014'));
    await tester.tap(busMarkerFinder);
    await tester.pumpAndSettle();

    // Superlotado lives on the occupancy bar, not as a separate conflicting alert chip.
    expect(find.byKey(const ValueKey('bus_alert_chip_crowded')), findsNothing);
    final superlotadoButton = find.byKey(
      const ValueKey('quick_occupancy_intense'),
    );
    expect(superlotadoButton, findsOneWidget);

    // 1-tap Superlotado updates passenger count to 78/72 and turns bus red without adding a separate alert badge.
    await tester.tap(superlotadoButton);
    await tester.pumpAndSettle();

    expect(find.text('78/72 pessoas'), findsOneWidget);
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('78')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bus_alert_badge_107_107-014')),
      findsNothing,
    );
    final redBusPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is BusDrawingPainter,
        ),
      ),
    );
    expect(
      (redBusPaint.painter! as BusDrawingPainter).bodyColor,
      equals(Occupancy.intense.color),
    );

    // Inline exact headcount ("Nº exato") updates count and turns bus green right from the map.
    await tester.tap(find.byKey(const Key('toggle_exact_passengers_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('preview_exact_passengers_field')),
      '18',
    );
    await tester.tap(find.byKey(const Key('preview_save_passengers_button')));
    await tester.pumpAndSettle();

    expect(find.text('18/72 pessoas'), findsOneWidget);
    expect(
      find.descendant(of: busMarkerFinder, matching: find.text('18')),
      findsOneWidget,
    );
    final greenBusPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: busMarkerFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is BusDrawingPainter,
        ),
      ),
    );
    expect(
      (greenBusPaint.painter! as BusDrawingPainter).bodyColor,
      equals(Occupancy.light.color),
    );
  });
}
