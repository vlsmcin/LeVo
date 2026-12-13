import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../data/bus_stop_repository.dart';
import '../data/mock_bus_repository.dart';
import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/city_mode.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';
import '../services/arrival_eta_calculator.dart';
import '../services/bus_fleet_controller.dart';
import '../services/bus_simulation_controller.dart';
import '../services/community_alerts_controller.dart';
import '../services/line_hub_calculator.dart';
import '../services/location_service.dart';
import '../widgets/bus_card.dart';
import '../widgets/line_route_thermometer.dart';
import 'bus_details_screen.dart';

/// Navigation action returned to [MapHomeScreen] when the user chooses to focus
/// a route, stop, live vehicle, or road hazard on the map.
sealed class LineMapFocusRequest {
  const LineMapFocusRequest();
}

class FocusRouteOnMap extends LineMapFocusRequest {
  const FocusRouteOnMap(this.route);
  final BusRoute route;
}

class FocusStopOnMap extends LineMapFocusRequest {
  const FocusStopOnMap(this.route, this.stop);
  final BusRoute route;
  final BusStop stop;
}

class FocusBusOnMap extends LineMapFocusRequest {
  const FocusBusOnMap(this.bus);
  final SimulatedBus bus;
}

class FocusRoadAlertOnMap extends LineMapFocusRequest {
  const FocusRoadAlertOnMap(this.route, this.alert);
  final BusRoute route;
  final RoadAlert alert;
}

class LineArrivalsScreen extends StatefulWidget {
  const LineArrivalsScreen({
    super.key,
    required this.route,
    this.city = TransitCity.recife,
    this.stops = const [],
    this.initialStop,
    this.initialBus,
    this.referenceLocation,
    this.fleetController,
    this.alertsController,
    this.etaCalculator,
  });

  final BusRoute route;
  final TransitCity city;
  final List<BusStop> stops;
  final BusStop? initialStop;
  final SimulatedBus? initialBus;
  final LatLng? referenceLocation;
  final BusFleetController? fleetController;
  final CommunityAlertsController? alertsController;
  final ArrivalEtaCalculator? etaCalculator;

  @override
  State<LineArrivalsScreen> createState() => _LineArrivalsScreenState();
}

class _LineArrivalsScreenState extends State<LineArrivalsScreen> {
  static const LocationService _locationService = LocationService();

  late final ArrivalEtaCalculator _etaCalculator;
  late final LineHubCalculator _hubCalculator;
  BusSimulationController? _fallbackFleetController;
  List<BusStop> _fallbackStops = const [];

  late LineDirection _direction;
  BusStop? _selectedStop;
  bool _isAutoNearestStop = true;
  DateTime _manualRefreshAt = DateTime.now();

  BusFleetController? get _effectiveFleetController =>
      widget.fleetController ?? _fallbackFleetController;

  List<BusStop> get _effectiveStops =>
      widget.stops.isNotEmpty ? widget.stops : _fallbackStops;

  bool get _isLiveGps =>
      _effectiveFleetController?.isLiveGps ?? widget.city.isLiveGps;

  @override
  void initState() {
    super.initState();
    _etaCalculator = widget.etaCalculator ?? ArrivalEtaCalculator();
    _hubCalculator = LineHubCalculator(etaCalculator: _etaCalculator);

    if (widget.fleetController == null && !widget.city.isLiveGps) {
      _fallbackFleetController = BusSimulationController(
        routes: [widget.route],
      );
    }

    _direction = _resolveInitialDirection();
    if (widget.initialStop != null &&
        LineHubCalculator.stopServesRoute(widget.initialStop!, widget.route)) {
      _selectedStop = widget.initialStop;
      _isAutoNearestStop = false;
    }

    if (widget.stops.isEmpty) {
      _loadFallbackStops();
    }
  }

  LineDirection _resolveInitialDirection() {
    if (widget.initialStop != null) {
      final stopDir = _hubCalculator.exclusiveDirectionForStop(
        widget.route,
        widget.initialStop!,
      );
      if (stopDir != null) return stopDir;
    }
    if (widget.initialBus != null) {
      return _hubCalculator.directionForBus(widget.route, widget.initialBus!);
    }
    return LineDirection.outbound;
  }

  Future<void> _loadFallbackStops() async {
    final repo = BusStopRepository(
      mockBusRepository: MockBusRepository(city: widget.city),
    );
    final result = await repo.fetchLineStops();
    if (!mounted) return;
    setState(() => _fallbackStops = result.stops);
  }

  @override
  void dispose() {
    _fallbackFleetController?.dispose();
    super.dispose();
  }

  List<BusAlert> _alertsForBus(String busNumber) =>
      widget.alertsController?.busAlertsForBus(widget.city, busNumber) ??
      const <BusAlert>[];

  List<RoadAlert> get _cityRoadAlerts =>
      widget.alertsController?.roadAlertsForCity(widget.city) ??
      const <RoadAlert>[];

  String? _distanceLabelForStop(BusStop stop) {
    final ref = widget.referenceLocation;
    if (ref == null) return null;
    final meters = _locationService.distanceMeters(ref, stop.location);
    return LocationService.formatDistance(meters);
  }

  BusStop? _resolveActiveBoardingStop(LineLegSnapshot snapshot) {
    if (snapshot.stops.isEmpty) return _selectedStop;

    if (_selectedStop != null && !_isAutoNearestStop) {
      for (final item in snapshot.stops) {
        if (item.stop.id == _selectedStop!.id) {
          return item.stop;
        }
      }
      // If the previously selected stop belongs exclusively to the opposite
      // one-way loop leg, pick the closest stop on the active leg.
      return _hubCalculator.resolveNearestStopOnLeg(
        snapshot.stops,
        _selectedStop!.location,
      );
    }

    return _hubCalculator.resolveNearestStopOnLeg(
      snapshot.stops,
      widget.referenceLocation,
    );
  }

  void _switchDirection(LineDirection nextDirection, List<SimulatedBus> buses) {
    if (nextDirection == _direction) return;
    final nextSnapshot = _hubCalculator.buildSnapshot(
      route: widget.route,
      direction: nextDirection,
      allStops: _effectiveStops,
      fleetBuses: buses,
      cityRoadAlerts: _cityRoadAlerts,
    );

    BusStop? nextSelected = _selectedStop;
    if (!_isAutoNearestStop && nextSelected != null) {
      final existsOnNextLeg = nextSnapshot.stops.any(
        (s) => s.stop.id == nextSelected!.id,
      );
      if (!existsOnNextLeg) {
        nextSelected = _hubCalculator.resolveNearestStopOnLeg(
          nextSnapshot.stops,
          nextSelected.location,
        );
      }
    }

    setState(() {
      _direction = nextDirection;
      _selectedStop = nextSelected;
    });
  }

  void _selectBoardingStop(BusStop stop) {
    final exclusiveDir = _hubCalculator.exclusiveDirectionForStop(
      widget.route,
      stop,
    );
    setState(() {
      if (exclusiveDir != null) {
        _direction = exclusiveDir;
      }
      _selectedStop = stop;
      _isAutoNearestStop = false;
    });
  }

  void _handleRefresh() {
    final fleet = _effectiveFleetController;
    if (fleet != null && fleet.isLiveGps) {
      unawaited(fleet.refreshNow());
    }
    setState(() => _manualRefreshAt = DateTime.now());
  }

  void _openStopPicker(LineLegSnapshot snapshot, BusStop? activeStop) {
    if (snapshot.stops.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _BoardingStopPickerSheet(
        route: widget.route,
        direction: _direction,
        stops: [for (final item in snapshot.stops) item.stop],
        selectedStopId: activeStop?.id,
        distanceLabelForStop: _distanceLabelForStop,
        onStopSelected: (stop) {
          Navigator.of(sheetContext).pop();
          _selectBoardingStop(stop);
        },
      ),
    );
  }

  void _openBusDetails(
    SimulatedBus bus, {
    BusArrival? computedArrival,
    DateTime? referenceTime,
  }) {
    final arrival = computedArrival ?? bus.toBusArrival();
    final baseTime = referenceTime ?? DateTime.now();
    final arrivalTime = baseTime.add(Duration(minutes: arrival.minutesFromNow));

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusDetailsScreen(
          route: widget.route,
          arrival: arrival,
          arrivalTime: arrivalTime,
          alertsController: widget.alertsController,
          city: widget.city,
          onPassengersReported: (passengers) {
            final controller = _effectiveFleetController;
            if (controller == null) return;
            controller.reportPassengers(bus.id, passengers);
          },
        ),
      ),
    );
  }

  void _popWithMapFocus(LineMapFocusRequest request) {
    Navigator.of(context).pop(request);
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      ?_effectiveFleetController,
      ?widget.alertsController,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) => _buildScreenContent(context),
    );
  }

  Widget _buildScreenContent(BuildContext context) {
    final fleet = _effectiveFleetController;
    final allBuses = fleet?.buses ?? const <SimulatedBus>[];
    final snapshot = _hubCalculator.buildSnapshot(
      route: widget.route,
      direction: _direction,
      allStops: _effectiveStops,
      fleetBuses: allBuses,
      cityRoadAlerts: _cityRoadAlerts,
    );

    final activeStop = _resolveActiveBoardingStop(snapshot);
    final referenceTime = fleet?.lastSyncAt ?? _manualRefreshAt;

    final upcomingBuses = activeStop == null
        ? const <UpcomingLineBus>[]
        : _etaCalculator.calculateUpcomingForRouteStop(
            route: widget.route,
            stop: activeStop,
            buses: allBuses,
            targetDirection: widget.route.isOneWayLoop ? null : _direction.sign,
          );

    final recommendation = _hubCalculator.recommendBus(
      upcoming: upcomingBuses,
      alertsForBus: _alertsForBus,
    );

    final soonestEtaLabel = upcomingBuses.isEmpty
        ? null
        : (upcomingBuses.first.arrival.minutesFromNow == 0
              ? 'agora'
              : 'em ${upcomingBuses.first.arrival.minutesFromNow} min');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xff162f52),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: widget.route.color,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                widget.route.code,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.route.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            key: const Key('line_header_view_on_map_button'),
            onPressed: () =>
                _popWithMapFocus(FocusRouteOnMap(widget.route)),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xffffc17d),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            icon: const Icon(Icons.map_outlined, size: 17),
            label: const Text(
              'No mapa',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            key: const Key('line_header_refresh_button'),
            onPressed: _handleRefresh,
            icon: (fleet?.isLoadingLive ?? false)
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: 'Atualizar linha',
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LineHeroHeader(
                route: widget.route,
                isLiveGps: _isLiveGps,
                isLoadingLive: fleet?.isLoadingLive ?? false,
                snapshot: snapshot,
                activeDirection: _direction,
                onDirectionChanged: (dir) => _switchDirection(dir, allBuses),
              ),
              if (snapshot.corridorAlerts.isNotEmpty) ...[
                const SizedBox(height: 12),
                _CorridorAlertsStrip(
                  corridorAlerts: snapshot.corridorAlerts,
                  now: widget.alertsController?.now ?? DateTime.now(),
                  onTapAlert: (alert) => _popWithMapFocus(
                    FocusRoadAlertOnMap(widget.route, alert),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _SectionCard(
                title: 'Na sua parada',
                trailing: Text(
                  _isLiveGps ? 'ETA por GPS · SMTR' : 'ETA em tempo real',
                  style: const TextStyle(
                    color: Color(0xff6b7c93),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (activeStop != null)
                      _BoardingStopSelectorCard(
                        stop: activeStop,
                        isAutoNearest: _isAutoNearestStop,
                        distanceLabel: _distanceLabelForStop(activeStop),
                        canChangeStop: snapshot.stops.length > 1,
                        onChangeStop: () =>
                            _openStopPicker(snapshot, activeStop),
                        onFocusOnMap: () => _popWithMapFocus(
                          FocusStopOnMap(widget.route, activeStop),
                        ),
                      ),
                    if (recommendation != null) ...[
                      const SizedBox(height: 10),
                      _SmartRecommendationBanner(
                        recommendation: recommendation,
                      ),
                    ],
                    if (upcomingBuses.isEmpty) ...[
                      const SizedBox(height: 10),
                      _EmptyLiveFleetCard(
                        isLiveGps: _isLiveGps,
                        isLoadingLive: fleet?.isLoadingLive ?? false,
                        statusNotice: fleet?.statusNotice,
                        onRefresh: _handleRefresh,
                      ),
                    ] else
                      for (var i = 0; i < upcomingBuses.length; i++)
                        BusCard(
                          key: ValueKey(
                            'upcoming_bus_card_${upcomingBuses[i].bus.id}',
                          ),
                          order: i + 1,
                          upcomingBus: upcomingBuses[i],
                          referenceTime: referenceTime,
                          isRecommended:
                              recommendation != null &&
                              recommendation.recommendedIndex == i,
                          alerts: _alertsForBus(
                            upcomingBuses[i].bus.busNumber,
                          ),
                          onTap: () => _openBusDetails(
                            upcomingBuses[i].bus,
                            computedArrival: upcomingBuses[i].arrival,
                            referenceTime: referenceTime,
                          ),
                          onFocusOnMap: () => _popWithMapFocus(
                            FocusBusOnMap(upcomingBuses[i].bus),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: 'Trajeto e paradas',
                subtitle:
                    '${snapshot.stops.length} paradas · ${_direction.labelFor(widget.route)} · toque para trocar sua parada',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.route.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${snapshot.countForDirection(_direction)} ônibus',
                    style: TextStyle(
                      color: widget.route.color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                child: LineRouteThermometer(
                  route: widget.route,
                  snapshot: snapshot,
                  selectedStopId: activeStop?.id,
                  selectedStopSoonestEtaLabel: soonestEtaLabel,
                  alertsForBus: _alertsForBus,
                  distanceLabelForStop: _distanceLabelForStop,
                  onSelectStop: _selectBoardingStop,
                  onFocusStopOnMap: (stop) =>
                      _popWithMapFocus(FocusStopOnMap(widget.route, stop)),
                  onSelectBus: (bus) => _openBusDetails(
                    bus,
                    referenceTime: referenceTime,
                  ),
                  onFocusBusOnMap: (bus) =>
                      _popWithMapFocus(FocusBusOnMap(bus)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineHeroHeader extends StatelessWidget {
  const _LineHeroHeader({
    required this.route,
    required this.isLiveGps,
    required this.isLoadingLive,
    required this.snapshot,
    required this.activeDirection,
    required this.onDirectionChanged,
  });

  final BusRoute route;
  final bool isLiveGps;
  final bool isLoadingLive;
  final LineLegSnapshot snapshot;
  final LineDirection activeDirection;
  final ValueChanged<LineDirection> onDirectionChanged;

  @override
  Widget build(BuildContext context) {
    final fleetLabel = isLoadingLive && snapshot.totalActiveBuses == 0
        ? 'Sincronizando GPS...'
        : '${snapshot.totalActiveBuses} ônibus ativos';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xff162f52),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x220f2948),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isLiveGps
                      ? const Color(0x2610b981)
                      : const Color(0x2638bdf8),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: isLiveGps
                        ? const Color(0xff34d399)
                        : const Color(0xff7dd3fc),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: isLiveGps
                            ? const Color(0xff34d399)
                            : const Color(0xff7dd3fc),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isLiveGps ? 'GPS ao vivo · SMTR' : 'Frota simulada',
                      style: TextStyle(
                        color: isLiveGps
                            ? const Color(0xffa7f3d0)
                            : const Color(0xffbae6fd),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$fleetLabel · ~${route.durationMinutes} min',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xffcbd5e1),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              const Icon(
                Icons.swap_horiz_rounded,
                color: Color(0xfff58a1f),
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${route.origin} ↔ ${route.destination}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xff0f223d),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _DirectionSegmentButton(
                    key: const Key('direction_tab_outbound'),
                    label: route.destination,
                    prefix: 'Ida',
                    busCount: snapshot.outboundBusCount,
                    isSelected: activeDirection == LineDirection.outbound,
                    onTap: () => onDirectionChanged(LineDirection.outbound),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _DirectionSegmentButton(
                    key: const Key('direction_tab_inbound'),
                    label: route.origin,
                    prefix: 'Volta',
                    busCount: snapshot.inboundBusCount,
                    isSelected: activeDirection == LineDirection.inbound,
                    onTap: () => onDirectionChanged(LineDirection.inbound),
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

class _DirectionSegmentButton extends StatelessWidget {
  const _DirectionSegmentButton({
    super.key,
    required this.label,
    required this.prefix,
    required this.busCount,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String prefix;
  final int busCount;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: isSelected ? const Color(0xfff58a1f) : Colors.transparent,
    borderRadius: BorderRadius.circular(9),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '$prefix · $label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xffcbd5e1),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.24)
                    : const Color(0xff1e3a5f),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$busCount',
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xffcbd5e1),
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CorridorAlertsStrip extends StatelessWidget {
  const _CorridorAlertsStrip({
    required this.corridorAlerts,
    required this.now,
    required this.onTapAlert,
  });

  final List<CorridorRoadAlert> corridorAlerts;
  final DateTime now;
  final ValueChanged<RoadAlert> onTapAlert;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: const Color(0xfffed7aa)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.campaign_rounded,
              size: 17,
              color: Color(0xffea580c),
            ),
            const SizedBox(width: 6),
            Text(
              'Alertas no trajeto (${corridorAlerts.length})',
              style: const TextStyle(
                color: Color(0xff162f52),
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < corridorAlerts.length; i++) ...[
          if (i > 0) const SizedBox(height: 7),
          _CorridorAlertTile(
            corridorAlert: corridorAlerts[i],
            now: now,
            onTap: () => onTapAlert(corridorAlerts[i].alert),
          ),
        ],
      ],
    ),
  );
}

class _CorridorAlertTile extends StatelessWidget {
  const _CorridorAlertTile({
    required this.corridorAlert,
    required this.now,
    required this.onTap,
  });

  final CorridorRoadAlert corridorAlert;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final alert = corridorAlert.alert;
    final color = alert.type.color;

    return Material(
      color: color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        key: ValueKey('corridor_road_alert_${alert.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(alert.type.icon, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            alert.type.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· ${alert.confirmations} conf. · ${alert.timeAgoLabel(now)}',
                          style: const TextStyle(
                            color: Color(0xff5b6b80),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      alert.note != null && alert.note!.isNotEmpty
                          ? '${alert.streetLabel} — ${alert.note}'
                          : alert.streetLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff162f52),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.map_outlined,
                size: 16,
                color: Color(0xff49627e),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardingStopSelectorCard extends StatelessWidget {
  const _BoardingStopSelectorCard({
    required this.stop,
    required this.isAutoNearest,
    required this.distanceLabel,
    required this.canChangeStop,
    required this.onChangeStop,
    required this.onFocusOnMap,
  });

  final BusStop stop;
  final bool isAutoNearest;
  final String? distanceLabel;
  final bool canChangeStop;
  final VoidCallback onChangeStop;
  final VoidCallback onFocusOnMap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: const Color(0xfffbf7f0),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xffeadfce)),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xff162f52),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.place_rounded,
            color: Color(0xfff58a1f),
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Embarque',
                    style: TextStyle(
                      color: Color(0xff5b6b80),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (isAutoNearest) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xffe0f2fe),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Text(
                        'Mais próxima',
                        style: TextStyle(
                          color: Color(0xff0369a1),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 1),
              Text(
                stop.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xff162f52),
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (stop.subtitle != null || distanceLabel != null)
                Text(
                  [
                    if (stop.subtitle != null) stop.subtitle!,
                    ?distanceLabel,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xff5b6b80),
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ),
        if (canChangeStop)
          TextButton(
            key: const Key('change_boarding_stop_button'),
            onPressed: onChangeStop,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xfff58a1f),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Trocar',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900),
            ),
          ),
        IconButton(
          key: const Key('selected_stop_map_button'),
          onPressed: onFocusOnMap,
          icon: const Icon(
            Icons.map_outlined,
            size: 18,
            color: Color(0xff49627e),
          ),
          visualDensity: VisualDensity.compact,
          tooltip: 'Ver parada no mapa',
        ),
      ],
    ),
  );
}

class _SmartRecommendationBanner extends StatelessWidget {
  const _SmartRecommendationBanner({required this.recommendation});

  final LineBusRecommendation recommendation;

  @override
  Widget build(BuildContext context) {
    final (accentColor, icon) = switch (recommendation.tone) {
      RecommendationTone.goFirst => (
        const Color(0xff10b981),
        Icons.check_circle_rounded,
      ),
      RecommendationTone.waitBetter => (
        const Color(0xfff58a1f),
        Icons.tips_and_updates_rounded,
      ),
      RecommendationTone.cautionAlert => (
        const Color(0xfff59e0b),
        Icons.warning_amber_rounded,
      ),
    };

    return Container(
      key: const Key('line_smart_recommendation_banner'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: const Color(0xff162f52),
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: accentColor, width: 5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, color: accentColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recommendation.headline,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  recommendation.explanation,
                  style: const TextStyle(
                    color: Color(0xffcbd5e1),
                    fontSize: 12.5,
                    height: 1.3,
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

class _EmptyLiveFleetCard extends StatelessWidget {
  const _EmptyLiveFleetCard({
    required this.isLiveGps,
    required this.isLoadingLive,
    required this.statusNotice,
    required this.onRefresh,
  });

  final bool isLiveGps;
  final bool isLoadingLive;
  final String? statusNotice;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xfffbf7f0),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xffeadfce)),
    ),
    child: Column(
      children: [
        Icon(
          isLoadingLive
              ? Icons.satellite_alt_rounded
              : Icons.directions_bus_outlined,
          color: const Color(0xff5b6b80),
          size: 28,
        ),
        const SizedBox(height: 8),
        Text(
          isLoadingLive
              ? 'Buscando ônibus ao vivo no GPS...'
              : (statusNotice ??
                    'Nenhum ônibus ativo desta linha no trecho agora.'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xff162f52),
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (isLiveGps && !isLoadingLive) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('empty_fleet_refresh_button'),
            onPressed: onRefresh,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xff162f52),
              side: const BorderSide(color: Color(0xffd6c8b6)),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text(
              'Atualizar GPS',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
        ],
      ],
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffeadfce)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x120f2948),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Color(0xff162f52),
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: const TextStyle(color: Color(0xff5b6b80), fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _BoardingStopPickerSheet extends StatefulWidget {
  const _BoardingStopPickerSheet({
    required this.route,
    required this.direction,
    required this.stops,
    required this.selectedStopId,
    required this.distanceLabelForStop,
    required this.onStopSelected,
  });

  final BusRoute route;
  final LineDirection direction;
  final List<BusStop> stops;
  final String? selectedStopId;
  final String? Function(BusStop stop) distanceLabelForStop;
  final ValueChanged<BusStop> onStopSelected;

  @override
  State<_BoardingStopPickerSheet> createState() =>
      _BoardingStopPickerSheetState();
}

class _BoardingStopPickerSheetState extends State<_BoardingStopPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.stops
        : widget.stops.where((stop) {
            final text = '${stop.name} ${stop.subtitle ?? ''}'.toLowerCase();
            return text.contains(normalized);
          }).toList();

    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xffd6c8b6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Escolher parada de embarque',
                                  style: TextStyle(
                                    color: Color(0xff162f52),
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '${widget.route.name} · ${widget.direction.labelFor(widget.route)}',
                                  style: const TextStyle(
                                    color: Color(0xff5b6b80),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xff49627e),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('stop_picker_search_field'),
                        onChanged: (value) => setState(() => _query = value),
                        decoration: const InputDecoration(
                          hintText: 'Filtrar parada ou rua...',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: Color(0xfff58a1f),
                          ),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xffeadfce)),
                Flexible(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Color(0xfff1eae0)),
                    itemBuilder: (context, index) {
                      final stop = filtered[index];
                      final isSelected = stop.id == widget.selectedStopId;
                      final distance = widget.distanceLabelForStop(stop);
                      return ListTile(
                        key: ValueKey('picker_stop_${stop.id}'),
                        dense: true,
                        selected: isSelected,
                        selectedTileColor: const Color(0xfffff7ed),
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: isSelected
                              ? const Color(0xfff58a1f)
                              : const Color(0xfff5ecdf),
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : const Color(0xff162f52),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        title: Text(
                          stop.name,
                          style: TextStyle(
                            color: const Color(0xff162f52),
                            fontSize: 13.5,
                            fontWeight: isSelected
                                ? FontWeight.w900
                                : FontWeight.w700,
                          ),
                        ),
                        subtitle: (stop.subtitle != null || distance != null)
                            ? Text(
                                [
                                  if (stop.subtitle != null) stop.subtitle!,
                                  ?distance,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xff5b6b80),
                                  fontSize: 11.5,
                                ),
                              )
                            : null,
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xfff58a1f),
                                size: 20,
                              )
                            : null,
                        onTap: () => widget.onStopSelected(stop),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
