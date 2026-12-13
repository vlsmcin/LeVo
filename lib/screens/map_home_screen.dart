import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/bus_stop_repository.dart';
import '../data/mock_bus_repository.dart';
import '../data/recife_route_paths.dart';
import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/city_mode.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';
import '../services/arrival_eta_calculator.dart';
import '../services/bus_fleet_controller.dart';
import '../services/bus_simulation_controller.dart';
import '../services/community_alerts_controller.dart';
import '../services/location_service.dart';
import '../services/rio_live_bus_controller.dart';
import '../services/rio_smtr_bus_service.dart';
import '../widgets/bus_preview_sheet.dart';
import '../widgets/city_switcher_pill.dart';
import '../widgets/open_free_map_layer.dart';
import '../widgets/road_alert_marker.dart';
import '../widgets/road_alert_sheets.dart';
import '../widgets/route_search_bar.dart';
import '../widgets/simulated_bus_marker.dart';
import '../widgets/stop_details_sheet.dart';
import 'bus_details_screen.dart';
import 'line_arrivals_screen.dart';

class MapHomeScreen extends StatefulWidget {
  const MapHomeScreen({
    super.key,
    this.initialCity = TransitCity.recife,
    this.repository,
    this.locationService,
    this.simulationController,
    this.rioSmtrService,
    this.alertsController,
    this.enableNetworkTiles = true,
    this.enableLiveSimulation = true,
  });

  final TransitCity initialCity;
  final BusStopRepository? repository;
  final LocationService? locationService;
  final BusFleetController? simulationController;
  final RioSmtrBusService? rioSmtrService;
  final CommunityAlertsController? alertsController;
  final bool enableNetworkTiles;
  final bool enableLiveSimulation;

  @override
  State<MapHomeScreen> createState() => _MapHomeScreenState();
}

typedef _FleetStatusSummary = ({
  int busCount,
  bool isLoadingLive,
  String? statusNotice,
});

class _MapHomeScreenState extends State<MapHomeScreen>
    with WidgetsBindingObserver {
  late TransitCity _activeCity;
  late BusStopRepository _repository;
  late final LocationService _locationService;
  late BusFleetController _fleetController;
  late bool _ownsFleetController;
  late final CommunityAlertsController _alertsController;
  late final bool _ownsAlertsController;
  final MapController _mapController = MapController();
  final ArrivalEtaCalculator _etaCalculator = ArrivalEtaCalculator();
  final LayerHitNotifier<String> _polylineHitNotifier = ValueNotifier(null);
  final ValueNotifier<_FleetStatusSummary> _fleetStatusNotifier = ValueNotifier(
    (busCount: 0, isLoadingLive: false, statusNotice: null),
  );
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late LatLng _mapCenter;
  LatLng? _userLocation;
  List<BusStop> _stops = const [];
  BusStop? _selectedStop;
  String? _selectedBusId;
  SimulatedBus? _selectedBusSnapshot;
  String? _selectedRoadAlertId;
  bool _isPickingRoadAlertLocation = false;
  BusRoute? _activeRouteFilter;
  String _searchQuery = '';
  bool _isSearchOpen = false;
  bool _isLoadingStops = true;
  int _refreshSeed = 0;
  DateTime _updatedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeCity = widget.initialCity;
    _mapCenter = _activeCity.defaultCenter;
    _locationService = widget.locationService ?? const LocationService();
    _repository =
        widget.repository ??
        BusStopRepository(
          mockBusRepository: MockBusRepository(city: _activeCity),
        );
    _ownsAlertsController = widget.alertsController == null;
    _alertsController =
        widget.alertsController ?? CommunityAlertsController();
    _ownsFleetController = widget.simulationController == null;
    _fleetController =
        widget.simulationController ??
        _createFleetControllerFor(_activeCity, _repository.routes);
    _attachFleetStatusListener(_fleetController);
    if (widget.enableLiveSimulation) {
      _fleetController.start();
    } else if (_activeCity.isLiveGps && widget.simulationController == null) {
      unawaited(_fleetController.refreshNow());
    }
    _searchFocusNode.addListener(_handleSearchFocus);
    _initializeLocationAndStops();
  }

  void _syncFleetStatus() {
    _fleetStatusNotifier.value = (
      busCount: _fleetController.buses.length,
      isLoadingLive: _fleetController.isLoadingLive,
      statusNotice: _fleetController.statusNotice,
    );
  }

  void _attachFleetStatusListener(BusFleetController controller) {
    controller.addListener(_syncFleetStatus);
    _fleetStatusNotifier.value = (
      busCount: controller.buses.length,
      isLoadingLive: controller.isLoadingLive,
      statusNotice: controller.statusNotice,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enableLiveSimulation) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _fleetController.start();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _fleetController.stop();
      case AppLifecycleState.inactive:
        break;
    }
  }

  BusFleetController _createFleetControllerFor(
    TransitCity city,
    List<BusRoute> routes,
  ) => switch (city) {
    TransitCity.recife => BusSimulationController(routes: routes),
    TransitCity.rioCopacabana => RioLiveBusController(
      routes: routes,
      smtrService: widget.rioSmtrService,
    ),
  };

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fleetController.removeListener(_syncFleetStatus);
    if (_ownsFleetController) {
      _fleetController.dispose();
    }
    if (_ownsAlertsController) {
      _alertsController.dispose();
    }
    _fleetStatusNotifier.dispose();
    _polylineHitNotifier.dispose();
    _searchFocusNode.removeListener(_handleSearchFocus);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _handleSearchFocus() {
    if (!mounted) return;
    if (_searchFocusNode.hasFocus && !_isSearchOpen) {
      setState(() => _isSearchOpen = true);
    }
  }

  Future<void> _initializeLocationAndStops() async {
    final location = await _locationService.resolveInitialLocation();
    if (!mounted) return;

    final userPos = location.isUserLocation ? location.position : null;
    final initialCenter = _resolveCameraCenterForCity(_activeCity, userPos);

    setState(() {
      _mapCenter = initialCenter;
      _userLocation = userPos;
    });
    _moveCamera(initialCenter, zoom: _activeCity.defaultZoom);
    await _loadStops();
  }

  LatLng _resolveCameraCenterForCity(TransitCity city, LatLng? userPos) {
    if (userPos != null) {
      final metersFromCity = _locationService.distanceMeters(
        city.defaultCenter,
        userPos,
      );
      if (metersFromCity <= 25000) {
        return userPos;
      }
    }
    return city.defaultCenter;
  }

  Future<void> _switchCity(TransitCity targetCity) async {
    if (targetCity == _activeCity) return;
    _dismissSearch();

    final previousController = _fleetController;
    final ownedPrevious = _ownsFleetController;
    previousController.removeListener(_syncFleetStatus);
    previousController.stop();

    final nextRepo =
        (targetCity == widget.initialCity && widget.repository != null)
        ? widget.repository!
        : BusStopRepository(
            mockBusRepository: MockBusRepository(city: targetCity),
          );
    final nextController = _createFleetControllerFor(
      targetCity,
      nextRepo.routes,
    );
    final nextCenter = _resolveCameraCenterForCity(targetCity, _userLocation);

    setState(() {
      _activeCity = targetCity;
      _repository = nextRepo;
      _fleetController = nextController;
      _ownsFleetController = true;
      _selectedStop = null;
      _selectedBusId = null;
      _selectedBusSnapshot = null;
      _selectedRoadAlertId = null;
      _isPickingRoadAlertLocation = false;
      _activeRouteFilter = null;
      _searchQuery = '';
      _searchController.clear();
      _mapCenter = nextCenter;
    });
    _attachFleetStatusListener(nextController);

    if (ownedPrevious) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousController.dispose();
      });
    }

    if (widget.enableLiveSimulation) {
      nextController.start();
    } else if (targetCity.isLiveGps) {
      unawaited(nextController.refreshNow());
    }

    _moveCamera(nextCenter, zoom: targetCity.defaultZoom);
    await _loadStops();
  }

  Future<void> _loadStops({bool incrementSeed = false}) async {
    if (!mounted) return;
    setState(() {
      _isLoadingStops = true;
      if (incrementSeed) {
        _refreshSeed++;
        _updatedAt = DateTime.now();
      }
    });

    final result = await _repository.fetchLineStops(refreshSeed: _refreshSeed);
    if (!mounted) return;

    BusStop? refreshedSelected;
    if (_selectedStop != null) {
      for (final stop in result.stops) {
        if (stop.id == _selectedStop!.id) {
          refreshedSelected = stop;
          break;
        }
      }
    }

    setState(() {
      _stops = result.stops;
      _selectedStop = refreshedSelected;
      _isLoadingStops = false;
    });
  }

  void _moveCamera(LatLng target, {double? zoom}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(target, zoom ?? _mapController.camera.zoom);
      } catch (_) {
        // Ignore if map controller is not yet attached to a laid-out FlutterMap.
      }
    });
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    _mapCenter = camera.center;
  }

  void _clearMapSelection() {
    _selectedStop = null;
    _selectedBusId = null;
    _selectedBusSnapshot = null;
    _selectedRoadAlertId = null;
  }

  bool get _hasBottomSheetOpen =>
      _isPickingRoadAlertLocation ||
      _selectedStop != null ||
      _selectedBusId != null ||
      _selectedRoadAlertId != null;

  void _selectStop(BusStop stop, {bool moveCamera = true}) {
    if (_isPickingRoadAlertLocation) {
      setState(() => _isPickingRoadAlertLocation = false);
      _openRoadAlertComposer(location: stop.location);
      return;
    }
    _dismissSearch();
    setState(() {
      _clearMapSelection();
      _selectedStop = stop;
    });
    if (moveCamera) {
      // Keep the selected stop comfortably above the bottom sheet.
      final offsetTarget = LatLng(
        stop.location.latitude - 0.0012,
        stop.location.longitude,
      );
      _moveCamera(offsetTarget, zoom: 16.0);
    }
  }

  void _selectRoadAlert(RoadAlert alert, {bool moveCamera = true}) {
    if (_isPickingRoadAlertLocation) {
      setState(() => _isPickingRoadAlertLocation = false);
      _openRoadAlertComposer(location: alert.location);
      return;
    }
    _dismissSearch();
    setState(() {
      _clearMapSelection();
      _selectedRoadAlertId = alert.id;
    });
    if (moveCamera) {
      final offsetTarget = LatLng(
        alert.location.latitude - 0.0010,
        alert.location.longitude,
      );
      _moveCamera(offsetTarget);
    }
  }

  LatLng _defaultRoadAlertLocation() {
    if (_userLocation != null) {
      final dist = _locationService.distanceMeters(_mapCenter, _userLocation!);
      if (dist <= 350) return _userLocation!;
    }
    return _mapCenter;
  }

  String _streetLabelForLocation(LatLng point) {
    BusStop? nearest;
    var bestMeters = double.infinity;
    for (final stop in _stops) {
      final dist = _locationService.distanceMeters(point, stop.location);
      if (dist < bestMeters) {
        bestMeters = dist;
        nearest = stop;
      }
    }
    if (nearest != null && bestMeters <= 450) {
      final subtitle = nearest.subtitle;
      if (subtitle != null && subtitle.trim().isNotEmpty) {
        final street = subtitle.split('·').first.trim();
        return '$street · Próx. ${nearest.name}';
      }
      return 'Próx. ${nearest.name}';
    }
    return 'Via marcada · ${_activeCity.shortLabel}';
  }

  void _showMapNotice(String message) {
    final media = MediaQuery.of(context);
    final topReserved = media.padding.top + 116.0;
    final bottomMargin = (media.size.height - topReserved - 52.0).clamp(
      16.0,
      media.size.height - 60.0,
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, bottomMargin),
          duration: const Duration(seconds: 2),
          content: Text(message),
        ),
      );
  }

  void _openRoadAlertComposer({LatLng? location}) {
    _dismissSearch();
    final target = location ?? _defaultRoadAlertLocation();
    final streetLabel = _streetLabelForLocation(target);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => RoadAlertComposerSheet(
        streetLabel: streetLabel,
        onPickLocationOnMap: () {
          Navigator.of(sheetContext).pop();
          setState(() {
            _clearMapSelection();
            _isPickingRoadAlertLocation = true;
          });
        },
        onSubmit: (type, note) {
          Navigator.of(sheetContext).pop();
          final created = _alertsController.addRoadAlert(
            city: _activeCity,
            type: type,
            location: target,
            streetLabel: streetLabel,
            note: note,
          );
          _selectRoadAlert(created);
          _showMapNotice('Alerta "${type.label}" compartilhado no mapa!');
        },
      ),
    );
  }

  void _dismissSearch() {
    _searchFocusNode.unfocus();
    if (_isSearchOpen) {
      setState(() => _isSearchOpen = false);
    }
  }

  void _selectRouteFilter(BusRoute route) {
    _dismissSearch();
    setState(() {
      _activeRouteFilter = route;
      _searchQuery = '';
      _searchController.clear();
    });

    final matching = _stops.where((stop) => stop.servesRoute(route)).toList();
    if (matching.isNotEmpty) {
      _selectStop(matching.first);
    }
  }

  Future<void> _openLineArrivals(
    BusRoute route, {
    BusStop? initialStop,
    SimulatedBus? initialBus,
  }) async {
    _dismissSearch();
    final resolvedInitialStop =
        initialStop ??
        (_selectedStop != null && _selectedStop!.servesRoute(route)
            ? _selectedStop
            : null);

    final focusRequest = await Navigator.of(context).push<LineMapFocusRequest>(
      MaterialPageRoute<LineMapFocusRequest>(
        builder: (_) => LineArrivalsScreen(
          route: route,
          city: _activeCity,
          stops: _stops,
          initialStop: resolvedInitialStop,
          initialBus: initialBus,
          referenceLocation: _userLocation ?? _mapCenter,
          fleetController: _fleetController,
          alertsController: _alertsController,
          etaCalculator: _etaCalculator,
        ),
      ),
    );

    if (!mounted || focusRequest == null) return;
    switch (focusRequest) {
      case FocusRouteOnMap(:final route):
        setState(() {
          _clearMapSelection();
          _activeRouteFilter = route;
        });
        if (route.hasPath) {
          _moveCamera(
            route.path[route.path.length ~/ 2],
            zoom: _activeCity.defaultZoom,
          );
        }
      case FocusStopOnMap(:final route, :final stop):
        setState(() => _activeRouteFilter = route);
        _selectStop(stop);
      case FocusBusOnMap(:final bus):
        final liveBus = _resolveSelectedBus(bus.id) ?? bus;
        _onBusTapped(liveBus);
      case FocusRoadAlertOnMap(:final route, :final alert):
        setState(() => _activeRouteFilter = route);
        _selectRoadAlert(alert);
    }
  }

  void _openBusDetails(BusStop stop, StopBusArrival busArrival) {
    final arrivalTime = _updatedAt.add(
      Duration(
        minutes:
            busArrival.arrival.minutesFromNow + busArrival.route.durationMinutes,
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusDetailsScreen(
          route: busArrival.route,
          arrival: busArrival.arrival,
          arrivalTime: arrivalTime,
          alertsController: _alertsController,
          city: _activeCity,
          onPassengersReported: (passengers) => _fleetController
              .reportPassengersByNumber(busArrival.arrival.busNumber, passengers),
        ),
      ),
    );
  }

  void _openBusDetailsForSimulatedBus(SimulatedBus bus) {
    final arrivalTime = DateTime.now().add(
      Duration(minutes: bus.route.durationMinutes),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusDetailsScreen(
          route: bus.route,
          arrival: bus.toBusArrival(),
          arrivalTime: arrivalTime,
          alertsController: _alertsController,
          city: _activeCity,
          onPassengersReported: (passengers) =>
              _fleetController.reportPassengers(bus.id, passengers),
        ),
      ),
    );
  }

  void _onPolylineTapped() {
    if (_isPickingRoadAlertLocation) return;
    final hitResult = _polylineHitNotifier.value;
    if (hitResult == null || hitResult.hitValues.isEmpty) return;
    final routeCode = hitResult.hitValues.first;
    for (final route in _repository.routes) {
      if (route.code == routeCode) {
        _dismissSearch();
        setState(() {
          _activeRouteFilter = route;
          _searchQuery = '';
          _searchController.clear();
        });
        return;
      }
    }
  }

  void _onBusTapped(SimulatedBus bus) {
    if (_isPickingRoadAlertLocation) {
      setState(() => _isPickingRoadAlertLocation = false);
      _openRoadAlertComposer(location: bus.position);
      return;
    }
    _dismissSearch();
    setState(() {
      _clearMapSelection();
      _selectedBusId = bus.id;
      _selectedBusSnapshot = bus;
      _activeRouteFilter = bus.route;
      _searchQuery = '';
      _searchController.clear();
    });

    final offsetTarget = LatLng(
      bus.position.latitude - 0.0012,
      bus.position.longitude,
    );
    _moveCamera(offsetTarget);
  }

  SimulatedBus? _resolveSelectedBus([String? targetId]) {
    final id = targetId ?? _selectedBusId;
    if (id == null) return null;
    for (final bus in _fleetController.buses) {
      if (bus.id == id) {
        _selectedBusSnapshot = bus;
        return bus;
      }
    }
    return _selectedBusSnapshot;
  }

  List<Polyline<String>> _buildRoutePolylines() {
    final activeCode = _activeRouteFilter?.code;
    final routesWithPath = _repository.routes
        .where((route) => route.hasPath)
        .toList();

    // Paint unselected routes first so the active route renders cleanly on top.
    routesWithPath.sort((a, b) {
      final aActive = a.code == activeCode ? 1 : 0;
      final bActive = b.code == activeCode ? 1 : 0;
      return aActive.compareTo(bActive);
    });

    return [
      for (final route in routesWithPath)
        _polylineForRoute(route, activeCode: activeCode),
    ];
  }

  Polyline<String> _polylineForRoute(BusRoute route, {String? activeCode}) {
    final hasFilter = activeCode != null;
    final isActive = route.code == activeCode;

    if (!hasFilter) {
      return Polyline<String>(
        points: route.path,
        color: route.color.withValues(alpha: 0.85),
        strokeWidth: 4.2,
        borderStrokeWidth: 1.5,
        borderColor: Colors.white.withValues(alpha: 0.9),
        hitValue: route.code,
      );
    }

    if (isActive) {
      return Polyline<String>(
        points: route.path,
        color: route.color,
        strokeWidth: 6.0,
        borderStrokeWidth: 2.5,
        borderColor: Colors.white,
        hitValue: route.code,
      );
    }

    return Polyline<String>(
      points: route.path,
      color: route.color.withValues(alpha: 0.22),
      strokeWidth: 3.0,
      borderStrokeWidth: 0,
      hitValue: route.code,
    );
  }

  List<Marker> _buildBusMarkers(List<SimulatedBus> buses) {
    final activeCode = _activeRouteFilter?.code;
    final hasFilter = activeCode != null;

    // Render highlighted buses on top of dimmed ones.
    final ordered = List<SimulatedBus>.of(buses)
      ..sort((a, b) {
        final aActive = a.route.code == activeCode ? 1 : 0;
        final bActive = b.route.code == activeCode ? 1 : 0;
        return aActive.compareTo(bActive);
      });

    return [
      for (final bus in ordered)
        Marker(
          point: bus.position,
          width: 64,
          height: 64,
          child: SimulatedBusMarker(
            key: ValueKey('bus_marker_${bus.id}'),
            bus: bus,
            isSelected: _selectedBusId == bus.id,
            isHighlighted: hasFilter && bus.route.code == activeCode,
            isDimmed: hasFilter && bus.route.code != activeCode,
            primaryAlert: _alertsController.primaryAlertForBus(
              _activeCity,
              bus.busNumber,
            ),
            alertCount: _alertsController
                .busAlertsForBus(_activeCity, bus.busNumber)
                .length,
            onTap: () => _onBusTapped(bus),
          ),
        ),
    ];
  }

  List<Marker> _buildRoadAlertMarkers(List<RoadAlert> alerts) => [
    for (final alert in alerts)
      Marker(
        point: alert.location,
        width: 52,
        height: 54,
        child: RoadAlertMarker(
          key: ValueKey('road_alert_marker_${alert.id}'),
          alert: alert,
          isSelected: _selectedRoadAlertId == alert.id,
          onTap: () => _selectRoadAlert(alert),
        ),
      ),
  ];

  Future<void> _recenterOnUser() async {
    _dismissSearch();
    final location = await _locationService.resolveInitialLocation();
    if (!mounted) return;
    final userPos = location.isUserLocation ? location.position : null;
    final target = _resolveCameraCenterForCity(_activeCity, userPos);
    setState(() {
      _userLocation = userPos;
      _mapCenter = target;
    });
    _moveCamera(target, zoom: _activeCity.defaultZoom);
    if (_activeCity.isLiveGps) {
      unawaited(_fleetController.refreshNow());
    }
    await _loadStops();
  }

  Color _accentColorForStop(BusStop stop) {
    final routeCodes = stop.nextBuses.map((b) => b.route.code).toSet();
    if (routeCodes.length == 1) {
      return stop.nextBuses.first.route.color;
    }
    return const Color(0xff162f52);
  }

  String _distanceLabelForPoint(LatLng point) {
    final reference = _userLocation ?? _mapCenter;
    final meters = _locationService.distanceMeters(reference, point);
    return LocationService.formatDistance(meters);
  }

  String _distanceLabelForStop(BusStop stop) =>
      _distanceLabelForPoint(stop.location);

  Widget _buildActiveBottomSheet() {
    if (_isPickingRoadAlertLocation) {
      return RoadLocationPickerBanner(
        key: const ValueKey('road_location_picker_banner'),
        onCancel: () => setState(() => _isPickingRoadAlertLocation = false),
        onUseMapCenter: () {
          final target = _mapCenter;
          setState(() => _isPickingRoadAlertLocation = false);
          _openRoadAlertComposer(location: target);
        },
      );
    }

    final selectedRoadAlertId = _selectedRoadAlertId;
    if (selectedRoadAlertId != null) {
      return ListenableBuilder(
        key: ValueKey('road_alert_sheet_$selectedRoadAlertId'),
        listenable: _alertsController,
        builder: (_, _) {
          final alert = _alertsController.roadAlertById(selectedRoadAlertId);
          if (alert == null) return const SizedBox.shrink();
          return RoadAlertDetailsSheet(
            alert: alert,
            now: _alertsController.now,
            distanceLabel: _distanceLabelForPoint(alert.location),
            onConfirm: () =>
                _alertsController.toggleConfirmRoadAlert(alert.id),
            onDismiss: () {
              _alertsController.dismissRoadAlert(alert.id);
              setState(() => _selectedRoadAlertId = null);
              _showMapNotice('Obrigado! Alerta atualizado no mapa.');
            },
            onClose: () => setState(() => _selectedRoadAlertId = null),
          );
        },
      );
    }

    final selectedBusId = _selectedBusId;
    if (selectedBusId != null) {
      return ListenableBuilder(
        key: ValueKey('bus_preview_sheet_$selectedBusId'),
        listenable: _fleetController,
        builder: (_, _) => ListenableBuilder(
          listenable: _alertsController,
          builder: (_, _) {
            final bus = _resolveSelectedBus(selectedBusId);
            if (bus == null) return const SizedBox.shrink();
            final busAlerts = _alertsController.busAlertsForBus(
              _activeCity,
              bus.busNumber,
            );
            return BusPreviewSheet(
              bus: bus,
              alerts: busAlerts,
              now: _alertsController.now,
              onReportPassengers: (passengers) {
                _fleetController.reportPassengers(bus.id, passengers);
                final level = occupancyFromCount(passengers, bus.capacity);
                _showMapNotice(
                  'Lotação atualizada: ${level.quickReportLabel} ($passengers pessoas)',
                );
              },
              onReportAlert: (type, note) {
                _alertsController.addBusAlert(
                  city: _activeCity,
                  busNumber: bus.busNumber,
                  routeCode: bus.route.code,
                  type: type,
                  note: note,
                );
                _showMapNotice(
                  'Aviso "${type.label}" compartilhado para o ônibus ${bus.busNumber}!',
                );
              },
              onConfirmAlert: _alertsController.toggleConfirmBusAlert,
              onResolveAlert: (alertId) {
                _alertsController.resolveBusAlert(alertId);
                _showMapNotice('Alerta marcado como resolvido. Obrigado!');
              },
              onOpenDetails: () => _openBusDetailsForSimulatedBus(bus),
              onOpenLine: () => _openLineArrivals(bus.route, initialBus: bus),
              onClose: () => setState(() {
                _selectedBusId = null;
                _selectedBusSnapshot = null;
              }),
            );
          },
        ),
      );
    }

    final selectedStop = _selectedStop;
    if (selectedStop != null) {
      return ListenableBuilder(
        key: ValueKey('stop_sheet_${selectedStop.id}'),
        listenable: _fleetController,
        builder: (_, _) => ListenableBuilder(
          listenable: _alertsController,
          builder: (_, _) {
            final calculated = _etaCalculator.calculateForStop(
              stop: selectedStop,
              buses: _fleetController.buses,
            );
            return StopDetailsSheet(
              stop: selectedStop,
              calculatedArrivals: calculated,
              isLiveGps: _fleetController.isLiveGps,
              activeRouteFilter: _activeRouteFilter,
              updatedAt: _fleetController.lastSyncAt ?? DateTime.now(),
              distanceLabel: _distanceLabelForStop(selectedStop),
              busAlertsForNumber: (busNumber) =>
                  _alertsController.busAlertsForBus(_activeCity, busNumber),
              onRefresh: () {
                if (_fleetController.isLiveGps) {
                  unawaited(_fleetController.refreshNow());
                }
                _loadStops(incrementSeed: true);
              },
              onClose: () => setState(() => _selectedStop = null),
              onOpenBusDetails: _openBusDetails,
              onOpenLineArrivals: (stop, route) =>
                  _openLineArrivals(route, initialStop: stop),
            );
          },
        ),
      );
    }

    return const SizedBox.shrink();
  }

  List<BusStop> get _visibleStops {
    if (_activeRouteFilter == null) return _stops;
    final filtered = _stops
        .where((stop) => stop.servesRoute(_activeRouteFilter!))
        .toList();
    return filtered.isNotEmpty ? filtered : _stops;
  }

  @override
  Widget build(BuildContext context) {
    final matchingRoutes = _repository.searchRoutes(_searchQuery);
    final matchingStops = _repository.searchStops(_stops, _searchQuery);
    final visibleStops = _visibleStops;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _mapCenter,
                initialZoom: _activeCity.defaultZoom,
                minZoom: 11,
                maxZoom: 19,
                backgroundColor: const Color(0xfff1f3f5),
                onTap: (_, latLng) {
                  _dismissSearch();
                  if (_isPickingRoadAlertLocation) {
                    setState(() => _isPickingRoadAlertLocation = false);
                    _openRoadAlertComposer(location: latLng);
                    return;
                  }
                  if (_selectedStop != null ||
                      _selectedBusId != null ||
                      _selectedRoadAlertId != null) {
                    setState(_clearMapSelection);
                  }
                },
                onLongPress: (_, latLng) {
                  _dismissSearch();
                  setState(() {
                    _isPickingRoadAlertLocation = false;
                    _clearMapSelection();
                  });
                  _openRoadAlertComposer(location: latLng);
                },
                onPositionChanged: _onMapPositionChanged,
              ),
              children: [
                if (widget.enableNetworkTiles) const OpenFreeMapLayer(),
                GestureDetector(
                  onTap: _isPickingRoadAlertLocation ? null : _onPolylineTapped,
                  child: PolylineLayer<String>(
                    hitNotifier: _polylineHitNotifier,
                    minimumHitbox: 14,
                    polylines: _buildRoutePolylines(),
                  ),
                ),
                MarkerLayer(
                  markers: [
                    if (_activeCity == TransitCity.recife)
                      const Marker(
                        point: RecifeRoutePaths.nerdBuildingLocation,
                        width: 96,
                        height: 28,
                        child: _LandmarkBadge(label: 'NERD · Porto Digital'),
                      ),
                    if (_userLocation != null)
                      Marker(
                        point: _userLocation!,
                        width: 22,
                        height: 22,
                        child: const _UserLocationDot(),
                      ),
                    for (final stop in visibleStops)
                      Marker(
                        point: stop.location,
                        width: _selectedStop?.id == stop.id ? 42 : 30,
                        height: _selectedStop?.id == stop.id ? 42 : 30,
                        child: _BusStopPin(
                          key: ValueKey('stop_pin_${stop.id}'),
                          accentColor: _accentColorForStop(stop),
                          isTransfer: stop.lineRefs.length > 1,
                          isSelected: _selectedStop?.id == stop.id,
                          onTap: () => _selectStop(stop),
                        ),
                      ),
                  ],
                ),
                ListenableBuilder(
                  listenable: _alertsController,
                  builder: (_, _) => MarkerLayer(
                    markers: _buildRoadAlertMarkers(
                      _alertsController.roadAlertsForCity(_activeCity),
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: ListenableBuilder(
                    listenable: _fleetController,
                    builder: (_, _) => ListenableBuilder(
                      listenable: _alertsController,
                      builder: (_, _) => MarkerLayer(
                        markers: _buildBusMarkers(_fleetController.buses),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_isPickingRoadAlertLocation)
            const Positioned.fill(
              child: IgnorePointer(
                child: Center(child: _MapCrosshairTarget()),
              ),
            ),
          Positioned(
            top: 0,
            left: 14,
            right: 14,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RouteSearchBar(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      query: _searchQuery,
                      isOpen: _isSearchOpen,
                      isLoading: _isLoadingStops,
                      matchingRoutes: matchingRoutes,
                      matchingStops: matchingStops,
                      activeRouteFilter: _activeRouteFilter,
                      distanceLabelForStop: _distanceLabelForStop,
                      onQueryChanged: (value) => setState(() {
                        _searchQuery = value;
                        _isSearchOpen = true;
                      }),
                      onClear: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      onRouteSelected: _selectRouteFilter,
                      onOpenRouteArrivals: (route) => _openLineArrivals(route),
                      onClearRouteFilter: () =>
                          setState(() => _activeRouteFilter = null),
                      onStopSelected: (stop) => _selectStop(stop),
                    ),
                    if (!_isSearchOpen) ...[
                      const SizedBox(height: 8),
                      ValueListenableBuilder<_FleetStatusSummary>(
                        valueListenable: _fleetStatusNotifier,
                        builder: (_, status, _) => CitySwitcherPill(
                          activeCity: _activeCity,
                          busCount: status.busCount,
                          isLoadingLive: status.isLoadingLive,
                          statusNotice: status.statusNotice,
                          onCityChanged: _switchCity,
                          onRefreshLive: () =>
                              unawaited(_fleetController.refreshNow()),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SafeArea(
                  top: false,
                  bottom: !_hasBottomSheetOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 14, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '© OpenFreeMap · OpenStreetMap',
                            style: TextStyle(
                              color: Color(0xff49627e),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (!_isPickingRoadAlertLocation) ...[
                          _WazeReportButton(
                            key: const Key('open_road_report_button'),
                            onPressed: () => _openRoadAlertComposer(),
                          ),
                          const SizedBox(width: 10),
                        ],
                        _MapControlButton(
                          key: const Key('recenter_location_button'),
                          icon: Icons.my_location_rounded,
                          tooltip: 'Centralizar na minha localização',
                          onPressed: _recenterOnUser,
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _buildActiveBottomSheet(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BusStopPin extends StatelessWidget {
  const _BusStopPin({
    super.key,
    required this.accentColor,
    required this.isTransfer,
    required this.isSelected,
    required this.onTap,
  });

  final Color accentColor;
  final bool isTransfer;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: isSelected ? 34 : (isTransfer ? 20 : 16),
        height: isSelected ? 34 : (isTransfer ? 20 : 16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xfff58a1f) : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? Colors.white : accentColor,
            width: isSelected ? 2.5 : (isTransfer ? 3.2 : 2.8),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x330f2948),
              blurRadius: 5,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: isSelected
            ? const Icon(
                Icons.location_on_rounded,
                color: Colors.white,
                size: 18,
              )
            : isTransfer
            ? Center(
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
              )
            : null,
      ),
    ),
  );
}

class _LandmarkBadge extends StatelessWidget {
  const _LandmarkBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xff162f52),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x330f2948),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.business_rounded,
                color: Color(0xfff58a1f),
                size: 11,
              ),
              const SizedBox(width: 3),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _UserLocationDot extends StatelessWidget {
  const _UserLocationDot();

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Color(0x332563eb),
      shape: BoxShape.circle,
    ),
    padding: const EdgeInsets.all(4),
    child: Container(
      decoration: BoxDecoration(
        color: const Color(0xff2563eb),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
    ),
  );
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 4,
    shadowColor: const Color(0x300f2948),
    shape: const CircleBorder(),
    child: IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: const Color(0xff162f52), size: 22),
      tooltip: tooltip,
    ),
  );
}

class _WazeReportButton extends StatelessWidget {
  const _WazeReportButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xfff58a1f),
    elevation: 5,
    shadowColor: const Color(0x450f2948),
    borderRadius: BorderRadius.circular(99),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(99),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.campaign_rounded, color: Colors.white, size: 20),
            SizedBox(width: 6),
            Text(
              'Alertar',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MapCrosshairTarget extends StatelessWidget {
  const _MapCrosshairTarget();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xfff58a1f),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x450f2948),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(
          Icons.add_location_alt_rounded,
          color: Colors.white,
          size: 22,
        ),
      ),
      Container(
        width: 3,
        height: 10,
        decoration: BoxDecoration(
          color: const Color(0xff162f52),
          borderRadius: BorderRadius.circular(99),
        ),
      ),
      Container(
        width: 8,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0x550f2948),
          borderRadius: BorderRadius.circular(99),
        ),
      ),
    ],
  );
}
