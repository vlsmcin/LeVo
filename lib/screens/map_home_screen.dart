import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/bus_stop_repository.dart';
import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../services/location_service.dart';
import '../widgets/route_search_bar.dart';
import '../widgets/stop_details_sheet.dart';
import 'bus_details_screen.dart';
import 'line_arrivals_screen.dart';

class MapHomeScreen extends StatefulWidget {
  const MapHomeScreen({
    super.key,
    this.repository,
    this.locationService,
    this.enableNetworkTiles = true,
  });

  final BusStopRepository? repository;
  final LocationService? locationService;
  final bool enableNetworkTiles;

  @override
  State<MapHomeScreen> createState() => _MapHomeScreenState();
}

class _MapHomeScreenState extends State<MapHomeScreen> {
  late final BusStopRepository _repository;
  late final LocationService _locationService;
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  LatLng _mapCenter = LocationService.recifeCenter;
  LatLng? _userLocation;
  LatLng? _lastFetchedCenter;
  List<BusStop> _stops = const [];
  BusStop? _selectedStop;
  BusRoute? _activeRouteFilter;
  String _searchQuery = '';
  bool _isSearchOpen = false;
  bool _isLoadingStops = true;
  bool _showSearchAreaButton = false;
  int _refreshSeed = 0;
  DateTime _updatedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? BusStopRepository();
    _locationService = widget.locationService ?? const LocationService();
    _searchFocusNode.addListener(_handleSearchFocus);
    _initializeLocationAndStops();
  }

  @override
  void dispose() {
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
    _moveCamera(location.position, zoom: 15.5);
    await _loadStops(location.position);
  }

  Future<void> _loadStops(LatLng center, {bool incrementSeed = false}) async {
    if (!mounted) return;
    setState(() {
      _isLoadingStops = true;
      _showSearchAreaButton = false;
      if (incrementSeed) {
        _refreshSeed++;
        _updatedAt = DateTime.now();
      }
    });

    final result = await _repository.fetchStopsNear(
      center,
      refreshSeed: _refreshSeed,
    );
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
      _lastFetchedCenter = center;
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
    if (!hasGesture || _lastFetchedCenter == null) return;
    final movedMeters = _locationService.distanceMeters(
      _lastFetchedCenter!,
      camera.center,
    );
    final shouldShow = movedMeters > 650;
    if (shouldShow != _showSearchAreaButton) {
      setState(() => _showSearchAreaButton = shouldShow);
    }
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
        ),
      ),
    );
  }

  Future<void> _recenterOnUser() async {
    _dismissSearch();
    final location = await _locationService.resolveInitialLocation();
    if (!mounted) return;
    setState(() {
      _userLocation = location.isUserLocation ? location.position : null;
      _mapCenter = location.position;
    });
    _moveCamera(location.position, zoom: 15.5);
    await _loadStops(location.position);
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
                initialZoom: 15.5,
                minZoom: 12,
                maxZoom: 19,
                onTap: (_, _) {
                  _dismissSearch();
                  if (_selectedStop != null) {
                    setState(() => _selectedStop = null);
                  }
                },
                onPositionChanged: _onMapPositionChanged,
              ),
              children: [
                if (widget.enableNetworkTiles)
                  TileLayer(
                    urlTemplate:
                        'https://services.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                    maxNativeZoom: 18,
                    retinaMode: RetinaMode.isHighDensity(context),
                    userAgentPackageName: 'com.example.deslota',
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
                        width: _selectedStop?.id == stop.id ? 46 : 36,
                        height: _selectedStop?.id == stop.id ? 46 : 36,
                        child: _BusStopPin(
                          key: ValueKey('stop_pin_${stop.id}'),
                          isSelected: _selectedStop?.id == stop.id,
                          onTap: () => _selectStop(stop),
                        ),
                      ),
                  ],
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
                    if (_showSearchAreaButton && !_isSearchOpen) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        key: const Key('search_area_button'),
                        onPressed: () => _loadStops(_mapCenter),
                        icon: const Icon(
                          Icons.travel_explore_rounded,
                          size: 18,
                        ),
                        label: const Text('Buscar nesta área'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xff162f52),
                          foregroundColor: Colors.white,
                          elevation: 4,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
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
                            '© Esri · OpenStreetMap',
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
                          onRefresh: () => _loadStops(
                            _lastFetchedCenter ?? _mapCenter,
                            incrementSeed: true,
                          ),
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
    required this.isSelected,
    required this.onTap,
  });

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: isSelected ? 38 : 28,
        height: isSelected ? 38 : 28,
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xfff58a1f)
              : const Color(0xff162f52),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white,
            width: isSelected ? 2.5 : 2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x330f2948),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.directions_bus_filled_rounded,
          color: Colors.white,
          size: isSelected ? 19 : 14,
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
