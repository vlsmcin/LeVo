import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/simulated_bus.dart';
import 'route_polyline_index.dart';

/// Upcoming live vehicle arrival for a specific line and boarding stop,
/// retaining the live [SimulatedBus] reference alongside the computed [BusArrival].
class UpcomingLineBus {
  const UpcomingLineBus({
    required this.bus,
    required this.arrival,
    required this.etaSeconds,
  });

  final SimulatedBus bus;
  final BusArrival arrival;
  final double etaSeconds;
}

/// Deterministic ETA calculator for bus stops in both Recife (bi-directional
/// simulated routes) and Rio de Janeiro / Copacabana (one-way loop live GPS).
///
/// Shares [RoutePolylineIndex] across stops and uses `O(1)` pre-snapped
/// `bus.progress` lookups whenever a bus is already snapped to its route line.
class ArrivalEtaCalculator {
  ArrivalEtaCalculator({
    this.defaultMediumSpeedMps = 6.2, // ~22.3 km/h urban bus medium speed
    this.averageStopDwellSeconds = 6.5,
    this.terminalTurnaroundSeconds = 10.0,
  });

  static const Distance _distance = Distance();

  /// Fallback medium urban bus speed in m/s (~22.3 km/h) used when buses are
  /// momentarily stationary at a traffic light or stop.
  final double defaultMediumSpeedMps;

  /// Average boarding/alighting pause added for each intermediate stop ahead.
  final double averageStopDwellSeconds;

  /// Turnaround pause at route terminals on bi-directional lines.
  final double terminalTurnaroundSeconds;

  final Map<String, RoutePolylineIndex> _indexCache = {};

  /// Builds a soonest-first list of [StopBusArrival] for [stop] calculated
  /// strictly from the real/simulated [buses] currently on the map.
  List<StopBusArrival> calculateForStop({
    required BusStop stop,
    required List<SimulatedBus> buses,
    int maxPerRoute = 3,
  }) {
    if (buses.isEmpty) return const [];

    final servingBuses = buses
        .where(
          (bus) =>
              stop.lineRefs.contains(bus.route.code) ||
              stop.servesRoute(bus.route),
        )
        .toList();
    if (servingBuses.isEmpty) return const [];

    final mediumSpeedByRoute = <String, double>{};
    final speedsByRoute = <String, List<double>>{};
    for (final bus in buses) {
      if (bus.speedMetersPerSecond >= 1.5) {
        (speedsByRoute[bus.route.code] ??= []).add(bus.speedMetersPerSecond);
      }
    }
    for (final entry in speedsByRoute.entries) {
      final avg = entry.value.reduce((a, b) => a + b) / entry.value.length;
      final blended = (avg * 0.65 + defaultMediumSpeedMps * 0.35).clamp(
        4.5,
        9.5,
      );
      mediumSpeedByRoute[entry.key] = blended;
    }

    final estimated = <({StopBusArrival arrival, double etaSeconds})>[];

    for (final bus in servingBuses) {
      final routeMediumSpeed =
          mediumSpeedByRoute[bus.route.code] ?? defaultMediumSpeedMps;
      final etaSeconds = estimateEtaSeconds(
        bus: bus,
        stopLocation: stop.location,
        mediumSpeedMps: routeMediumSpeed,
      );
      final minutes = etaSeconds < 45
          ? 0
          : math.max(1, (etaSeconds / 60).round());

      estimated.add((
        etaSeconds: etaSeconds,
        arrival: StopBusArrival(
          route: bus.route,
          arrival: BusArrival(
            minutesFromNow: minutes,
            occupancy: bus.occupancy,
            updated: bus.updated,
            busName: bus.busName,
            busNumber: bus.busNumber,
            passengers: bus.passengers,
            capacity: bus.capacity,
          ),
        ),
      ));
    }

    estimated.sort((a, b) => a.etaSeconds.compareTo(b.etaSeconds));

    final keptPerRoute = <String, int>{};
    final result = <StopBusArrival>[];
    for (final item in estimated) {
      final code = item.arrival.route.code;
      final count = keptPerRoute[code] ?? 0;
      if (count >= maxPerRoute) continue;
      keptPerRoute[code] = count + 1;
      result.add(item.arrival);
    }

    return result;
  }

  /// Calculates upcoming live vehicles of [route] approaching [stop],
  /// optionally constrained to arrive heading in [targetDirection] (`+1` for
  /// `origin → destination`, `-1` for `destination → origin`) on bi-directional
  /// lines.
  List<UpcomingLineBus> calculateUpcomingForRouteStop({
    required BusRoute route,
    required BusStop stop,
    required List<SimulatedBus> buses,
    int? targetDirection,
    int maxResults = 4,
  }) {
    if (buses.isEmpty || maxResults <= 0) return const [];

    final routeBuses = buses
        .where((bus) => bus.route.code == route.code)
        .toList();
    if (routeBuses.isEmpty) return const [];

    final movingSpeeds = <double>[
      for (final bus in routeBuses)
        if (bus.speedMetersPerSecond >= 1.5) bus.speedMetersPerSecond,
    ];
    final routeMediumSpeed = movingSpeeds.isEmpty
        ? defaultMediumSpeedMps
        : ((movingSpeeds.reduce((a, b) => a + b) / movingSpeeds.length) *
                      0.65 +
                  defaultMediumSpeedMps * 0.35)
              .clamp(4.5, 9.5);

    final estimated = <UpcomingLineBus>[];
    for (final bus in routeBuses) {
      final etaSeconds = estimateEtaSeconds(
        bus: bus,
        stopLocation: stop.location,
        mediumSpeedMps: routeMediumSpeed,
        targetDirection: targetDirection,
      );
      final minutes = etaSeconds < 45
          ? 0
          : math.max(1, (etaSeconds / 60).round());

      estimated.add(
        UpcomingLineBus(
          bus: bus,
          etaSeconds: etaSeconds,
          arrival: BusArrival(
            minutesFromNow: minutes,
            occupancy: bus.occupancy,
            updated: bus.updated,
            busName: bus.busName,
            busNumber: bus.busNumber,
            passengers: bus.passengers,
            capacity: bus.capacity,
          ),
        ),
      );
    }

    estimated.sort((a, b) {
      final etaCmp = a.etaSeconds.compareTo(b.etaSeconds);
      if (etaCmp != 0) return etaCmp;
      return a.bus.id.compareTo(b.bus.id);
    });

    if (estimated.length <= maxResults) return estimated;
    return estimated.sublist(0, maxResults);
  }

  /// Exposes the cached [RoutePolylineIndex] for [route].
  RoutePolylineIndex polylineIndexFor(BusRoute route) => _indexFor(route);

  /// Calculates the deterministic ETA in seconds for [bus] to reach
  /// [stopLocation] along its route polyline using [mediumSpeedMps].
  ///
  /// When [targetDirection] (`+1` or `-1`) is provided on a bi-directional
  /// line, accounts for terminal turnarounds so the returned ETA reflects when
  /// [bus] next arrives at [stopLocation] travelling in [targetDirection].
  double estimateEtaSeconds({
    required SimulatedBus bus,
    required LatLng stopLocation,
    double? mediumSpeedMps,
    int? targetDirection,
  }) {
    final speedMps = (mediumSpeedMps ?? defaultMediumSpeedMps).clamp(4.0, 12.0);
    final route = bus.route;

    if (!route.hasPath) {
      final directMeters = _distance.as(
        LengthUnit.Meter,
        bus.position,
        stopLocation,
      );
      return directMeters / speedMps + bus.dwellRemainingSeconds;
    }

    final index = _indexFor(route);
    if (index.totalMeters <= 0) {
      return bus.dwellRemainingSeconds;
    }

    final stopMeters = index.snap(stopLocation).arcMeters;
    final busMeters = _resolveBusArcMeters(index, route, bus);

    final double remainingMeters;
    int intermediateStops = 0;
    double turnaroundPenalty = 0.0;

    if (route.isOneWayLoop) {
      if (busMeters <= stopMeters + 25.0) {
        remainingMeters = math.max(0.0, stopMeters - busMeters);
        intermediateStops = index.countStopsBetween(busMeters, stopMeters);
      } else {
        remainingMeters = (index.totalMeters - busMeters) + stopMeters;
        intermediateStops =
            index.countStopsBetween(busMeters, index.totalMeters) +
            index.countStopsBetween(0.0, stopMeters);
      }
    } else if (targetDirection != null) {
      if (targetDirection >= 0) {
        if (bus.direction >= 0 && busMeters <= stopMeters + 25.0) {
          remainingMeters = math.max(0.0, stopMeters - busMeters);
          intermediateStops = index.countStopsBetween(busMeters, stopMeters);
        } else if (bus.direction < 0) {
          remainingMeters = busMeters + stopMeters;
          intermediateStops =
              index.countStopsBetween(0.0, busMeters) +
              index.countStopsBetween(0.0, stopMeters);
          turnaroundPenalty = terminalTurnaroundSeconds;
        } else {
          remainingMeters =
              (index.totalMeters - busMeters) + index.totalMeters + stopMeters;
          intermediateStops =
              index.countStopsBetween(busMeters, index.totalMeters) +
              index.countStopsBetween(0.0, index.totalMeters) +
              index.countStopsBetween(0.0, stopMeters);
          turnaroundPenalty = terminalTurnaroundSeconds * 2;
        }
      } else {
        if (bus.direction < 0 && busMeters >= stopMeters - 25.0) {
          remainingMeters = math.max(0.0, busMeters - stopMeters);
          intermediateStops = index.countStopsBetween(stopMeters, busMeters);
        } else if (bus.direction >= 0) {
          remainingMeters =
              (index.totalMeters - busMeters) +
              (index.totalMeters - stopMeters);
          intermediateStops =
              index.countStopsBetween(busMeters, index.totalMeters) +
              index.countStopsBetween(stopMeters, index.totalMeters);
          turnaroundPenalty = terminalTurnaroundSeconds;
        } else {
          remainingMeters =
              busMeters + index.totalMeters + (index.totalMeters - stopMeters);
          intermediateStops =
              index.countStopsBetween(0.0, busMeters) +
              index.countStopsBetween(0.0, index.totalMeters) +
              index.countStopsBetween(stopMeters, index.totalMeters);
          turnaroundPenalty = terminalTurnaroundSeconds * 2;
        }
      }
    } else if (bus.direction >= 0) {
      if (busMeters <= stopMeters + 25.0) {
        remainingMeters = math.max(0.0, stopMeters - busMeters);
        intermediateStops = index.countStopsBetween(busMeters, stopMeters);
      } else {
        remainingMeters =
            (index.totalMeters - busMeters) +
            (index.totalMeters - stopMeters);
        intermediateStops =
            index.countStopsBetween(busMeters, index.totalMeters) +
            index.countStopsBetween(stopMeters, index.totalMeters);
        turnaroundPenalty = terminalTurnaroundSeconds;
      }
    } else {
      if (busMeters >= stopMeters - 25.0) {
        remainingMeters = math.max(0.0, busMeters - stopMeters);
        intermediateStops = index.countStopsBetween(stopMeters, busMeters);
      } else {
        remainingMeters = busMeters + stopMeters;
        intermediateStops =
            index.countStopsBetween(0.0, busMeters) +
            index.countStopsBetween(0.0, stopMeters);
        turnaroundPenalty = terminalTurnaroundSeconds;
      }
    }

    if (remainingMeters <= 35.0 && turnaroundPenalty == 0.0) {
      return 0.0;
    }

    final currentDwell = bus.isStopped
        ? math.max(bus.dwellRemainingSeconds, 3.0)
        : 0.0;
    final travelSeconds = remainingMeters / speedMps;
    final stopsPenalty = intermediateStops * averageStopDwellSeconds;

    return travelSeconds + currentDwell + stopsPenalty + turnaroundPenalty;
  }

  double _resolveBusArcMeters(
    RoutePolylineIndex index,
    BusRoute route,
    SimulatedBus bus,
  ) {
    final candidateMeters =
        (bus.progress.clamp(0.0, 1.0)) * index.totalMeters;
    if (!route.isOneWayLoop) {
      return candidateMeters;
    }

    // O(1) fast path when bus.progress was already computed from RoutePolylineIndex.
    final sampled = index.sampleMeters(candidateMeters, wrapLoop: true).position;
    final dLat = (sampled.latitude - bus.position.latitude).abs();
    final dLng = (sampled.longitude - bus.position.longitude).abs();
    if (dLat < 0.00015 && dLng < 0.00015) {
      return candidateMeters;
    }

    // Fallback for synthetic test vehicles constructed with arbitrary progress.
    return index
        .snap(
          bus.position,
          bearingDegrees: bus.bearingDegrees,
          sentido: bus.direction < 0 ? 'volta' : 'ida',
          isOneWayLoop: true,
        )
        .arcMeters;
  }

  RoutePolylineIndex _indexFor(BusRoute route) {
    final key = '${route.code}_${route.path.length}_${route.path.first}';
    return _indexCache.putIfAbsent(
      key,
      () => RoutePolylineIndex.fromRoute(route),
    );
  }
}
