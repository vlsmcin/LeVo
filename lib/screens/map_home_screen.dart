import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/bus_stop_repository.dart';
import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/simulated_bus.dart';
import '../services/bus_simulation_controller.dart';
import '../services/location_service.dart';
import '../widgets/open_free_map_layer.dart';
import '../widgets/route_search_bar.dart';
import '../widgets/simulated_bus_marker.dart';
import '../widgets/stop_details_sheet.dart';
import 'bus_details_screen.dart';
import 'line_arrivals_screen.dart';

class MapHomeScreen extends StatefulWidget {
  const MapHomeScreen({
    super.key,
    this.repository,
    this.locationService,
    this.simulationController,
    this.enableNetworkTiles = true,
    this.enableLiveSimulation = true,
  });

  final BusStopRepository? repository;
  final LocationService? locationService;
  final BusSimulationController? simulationController;
  final bool enableNetworkTiles;
  final bool enableLiveSimulation;

  @override
  State<MapHomeScreen> createState() => _MapHomeScreenState();
}

class _MapHomeScreenState extends State<MapHomeScreen> {
  late final BusStopRepository _repository;
  late final LocationService _locationService;
  late final BusSimulationController _simulationController;
  late final bool _ownsSimulationController;
  final MapController _mapController = MapController();
  final LayerHitNotifier<String> _polylineHitNotifier = ValueNotifier(null);
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  LatLng _mapCenter = LocationService.recifeCenter;
  LatLng? _userLocation;
  List<BusStop> _stops = const [];
  BusStop? _selectedStop;
  BusRoute? _activeRouteFilter;
  String _searchQuery = '';
  bool _isSearchOpen = false;
  bool _isLoadingStops = true;
  int _refreshSeed = 0;
  DateTime _updatedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? BusStopRepository();
    _locationService = widget.locationService ?? const LocationService();
    _ownsSimulationController = widget.simulationController == null;
    _simulationController =
        widget.simulationController ??
        BusSimulationController(routes: _repository.routes);
    if (widget.enableLiveSimulation) {
      _simulationController.start();
    }
    _searchFocusNode.addListener(_handleSearchFocus);
    _initializeLocationAndStops();
  }

  @override
  void dispose() {
    if (_ownsSimulationController) {
      _simulationController.dispose();
    }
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

    setState(() {
      _mapCenter = location.position;
      _userLocation = location.isUserLocation ? location.position : null;
    });
    _moveCamera(location.position, zoom: 14.5);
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

  void _selectStop(BusStop stop, {bool moveCamera = true}) {
    _dismissSearch();
    setState(() => _selectedStop = stop);
    if (moveCamera) {
      // Keep the selected stop comfortably above the bottom sheet.
      final offsetTarget = LatLng(
        stop.location.latitude - 0.0012,
        stop.location.longitude,
      );
      _moveCamera(offsetTarget, zoom: 16.0);
    }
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

  void _openLineArrivals(BusRoute route, {String? stopName}) {
    _dismissSearch();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            LineArrivalsScreen(initialRoute: route, stopName: stopName),
      ),
    );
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
          onPassengersReported: (passengers) => _simulationController
              .reportPassengersByNumber(busArrival.arrival.busNumber, passengers),
        ),
      ),
    );
  }

  void _onPolylineTapped() {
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
    _dismissSearch();
    setState(() {
      _selectedStop = null;
      _activeRouteFilter = bus.route;
      _searchQuery = '';
      _searchController.clear();
    });

    final arrivalTime = DateTime.now().add(
      Duration(minutes: bus.route.durationMinutes),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusDetailsScreen(
          route: bus.route,
          arrival: bus.toBusArrival(),
          arrivalTime: arrivalTime,
          onPassengersReported: (passengers) =>
              _simulationController.reportPassengers(bus.id, passengers),
        ),
      ),
    );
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
          width: 108,
          height: 34,
          child: SimulatedBusMarker(
            key: ValueKey('bus_marker_${bus.id}'),
            bus: bus,
            isHighlighted: hasFilter && bus.route.code == activeCode,
            isDimmed: hasFilter && bus.route.code != activeCode,
            onTap: () => _onBusTapped(bus),
          ),
        ),
    ];
  }

  Future<void> _recenterOnUser() async {
    _dismissSearch();
    final location = await _locationService.resolveInitialLocation();
    if (!mounted) return;
    setState(() {
      _userLocation = location.isUserLocation ? location.position : null;
      _mapCenter = location.position;
    });
    _moveCamera(location.position, zoom: 14.5);
    await _loadStops();
  }

  Color _accentColorForStop(BusStop stop) {
    final routeCodes = stop.nextBuses.map((b) => b.route.code).toSet();
    if (routeCodes.length == 1) {
      return stop.nextBuses.first.route.color;
    }
    return const Color(0xff162f52);
  }

  String _distanceLabelForStop(BusStop stop) {
    final reference = _userLocation ?? _mapCenter;
    final meters = _locationService.distanceMeters(reference, stop.location);
    return LocationService.formatDistance(meters);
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
                initialZoom: 14.5,
                minZoom: 11,
                maxZoom: 19,
                backgroundColor: const Color(0xfff1f3f5),
                onTap: (_, _) {
                  _dismissSearch();
                  if (_selectedStop != null) {
                    setState(() => _selectedStop = null);
                  }
                },
                onPositionChanged: _onMapPositionChanged,
              ),
              children: [
                if (widget.enableNetworkTiles) const OpenFreeMapLayer(),
                GestureDetector(
                  onTap: _onPolylineTapped,
                  child: PolylineLayer<String>(
                    hitNotifier: _polylineHitNotifier,
                    minimumHitbox: 14,
                    polylines: _buildRoutePolylines(),
                  ),
                ),
                MarkerLayer(
                  markers: [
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
                  listenable: _simulationController,
                  builder: (_, _) => MarkerLayer(
                    markers: _buildBusMarkers(_simulationController.buses),
                  ),
                ),
              ],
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
                  bottom: _selectedStop == null,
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
                  child: _selectedStop == null
                      ? const SizedBox.shrink()
                      : StopDetailsSheet(
                          key: ValueKey('stop_sheet_${_selectedStop!.id}'),
                          stop: _selectedStop!,
                          activeRouteFilter: _activeRouteFilter,
                          updatedAt: _updatedAt,
                          distanceLabel: _distanceLabelForStop(_selectedStop!),
                          onRefresh: () => _loadStops(incrementSeed: true),
                          onClose: () => setState(() => _selectedStop = null),
                          onOpenBusDetails: _openBusDetails,
                          onOpenLineArrivals: (stop, route) =>
                              _openLineArrivals(route, stopName: stop.name),
                        ),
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
