import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/simulated_bus.dart';

/// Deterministic ETA calculator for bus stops in both Recife (bi-directional
/// simulated routes) and Rio de Janeiro / Copacabana (one-way loop live GPS).
///
/// Computes exact distance along the road-snapped polyline from each bus to the
/// stop, divides by the route's medium urban speed, and accounts for current
/// stop dwell and intermediate stop pauses — with zero randomness.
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

  final Map<String, _PolylineMetrics> _metricsCache = {};

  /// Builds a soonest-first list of [StopBusArrival] for [stop] calculated
  /// strictly from the real/simulated [buses] currently on the map.
  ///
  /// Returns an empty list if no buses in [buses] serve [stop].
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

    // Compute each route's medium cruising speed from moving vehicles on it.
    final mediumSpeedByRoute = <String, double>{};
    final speedsByRoute = <String, List<double>>{};
    for (final bus in buses) {
      if (bus.speedMetersPerSecond >= 1.5) {
        (speedsByRoute[bus.route.code] ??= []).add(bus.speedMetersPerSecond);
      }
    }
    for (final entry in speedsByRoute.entries) {
      final avg =
          entry.value.reduce((a, b) => a + b) / entry.value.length;
      // Blend live/simulated moving average with nominal urban medium speed and
      // clamp to realistic commercial urban speeds (16.2–34.2 km/h).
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
      final minutes = etaSeconds < 45 ? 0 : math.max(1, (etaSeconds / 60).round());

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

    // Keep up to [maxPerRoute] soonest buses per serving route so shared stops
    // remain concise and readable.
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

  /// Calculates the deterministic ETA in seconds for [bus] to reach
  /// [stopLocation] along its route polyline using [mediumSpeedMps].
  double estimateEtaSeconds({
    required SimulatedBus bus,
    required LatLng stopLocation,
    double? mediumSpeedMps,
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

    final metrics = _metricsFor(route);
    if (metrics.totalMeters <= 0) {
      return bus.dwellRemainingSeconds;
    }

    final stopMeters = metrics.projectMeters(stopLocation);
    final double busMeters;
    if (route.isOneWayLoop) {
      busMeters = metrics.projectMeters(
        bus.position,
        preferredBearingDegrees: bus.bearingDegrees,
      );
    } else {
      busMeters = (bus.progress.clamp(0.0, 1.0)) * metrics.totalMeters;
    }

    final double remainingMeters;
    int intermediateStops = 0;
    double turnaroundPenalty = 0.0;

    if (route.isOneWayLoop) {
      if (busMeters <= stopMeters + 25.0) {
        remainingMeters = math.max(0.0, stopMeters - busMeters);
        intermediateStops = metrics.countStopsBetween(busMeters, stopMeters);
      } else {
        remainingMeters = (metrics.totalMeters - busMeters) + stopMeters;
        intermediateStops =
            metrics.countStopsBetween(busMeters, metrics.totalMeters) +
            metrics.countStopsBetween(0.0, stopMeters);
      }
    } else if (bus.direction >= 0) {
      if (busMeters <= stopMeters + 25.0) {
        remainingMeters = math.max(0.0, stopMeters - busMeters);
        intermediateStops = metrics.countStopsBetween(busMeters, stopMeters);
      } else {
        // Bus already passed outbound; travels to far terminal and returns.
        remainingMeters =
            (metrics.totalMeters - busMeters) +
            (metrics.totalMeters - stopMeters);
        intermediateStops =
            metrics.countStopsBetween(busMeters, metrics.totalMeters) +
            metrics.countStopsBetween(stopMeters, metrics.totalMeters);
        turnaroundPenalty = terminalTurnaroundSeconds;
      }
    } else {
      if (busMeters >= stopMeters - 25.0) {
        remainingMeters = math.max(0.0, busMeters - stopMeters);
        intermediateStops = metrics.countStopsBetween(stopMeters, busMeters);
      } else {
        // Bus already passed inbound; travels to origin terminal and returns.
        remainingMeters = busMeters + stopMeters;
        intermediateStops =
            metrics.countStopsBetween(0.0, busMeters) +
            metrics.countStopsBetween(0.0, stopMeters);
        turnaroundPenalty = terminalTurnaroundSeconds;
      }
    }

    if (remainingMeters <= 35.0) {
      return 0.0;
    }

    final currentDwell = bus.isStopped
        ? math.max(bus.dwellRemainingSeconds, 3.0)
        : 0.0;
    final travelSeconds = remainingMeters / speedMps;
    final stopsPenalty = intermediateStops * averageStopDwellSeconds;

    return travelSeconds + currentDwell + stopsPenalty + turnaroundPenalty;
  }

  _PolylineMetrics _metricsFor(BusRoute route) {
    final key = '${route.code}_${route.path.length}_${route.path.first}';
    return _metricsCache.putIfAbsent(
      key,
      () => _PolylineMetrics.fromRoute(route, _distance),
    );
  }
}

class _PolylineMetrics {
  _PolylineMetrics({
    required this.points,
    required this.cumulativeMeters,
    required this.segmentBearings,
    required this.totalMeters,
    required this.stopMeters,
  });

  factory _PolylineMetrics.fromRoute(BusRoute route, Distance distance) {
    final points = route.path;
    final cumulative = <double>[0.0];
    final bearings = <double>[];
    var total = 0.0;

    for (var i = 1; i < points.length; i++) {
      total += distance.as(LengthUnit.Meter, points[i - 1], points[i]);
      cumulative.add(total);
      bearings.add(_bearingDegrees(points[i - 1], points[i]));
    }

    final base = _PolylineMetrics(
      points: points,
      cumulativeMeters: cumulative,
      segmentBearings: bearings,
      totalMeters: total,
      stopMeters: const [],
    );

    final stops = <double>[];
    for (final stopLoc in route.stopLocations) {
      stops.add(base.projectMeters(stopLoc));
    }
    stops.sort();

    return _PolylineMetrics(
      points: points,
      cumulativeMeters: cumulative,
      segmentBearings: bearings,
      totalMeters: total,
      stopMeters: stops,
    );
  }

  final List<LatLng> points;
  final List<double> cumulativeMeters;
  final List<double> segmentBearings;
  final double totalMeters;
  final List<double> stopMeters;

  double projectMeters(LatLng target, {double? preferredBearingDegrees}) {
    if (points.length < 2 || totalMeters <= 0) return 0.0;

    var bestDistSq = double.infinity;
    var bestMeters = 0.0;
    var bestAlignedDistSq = double.infinity;
    var bestAlignedMeters = 0.0;
    var hasAligned = false;

    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final abLat = b.latitude - a.latitude;
      final abLng = b.longitude - a.longitude;
      final lenSq = abLat * abLat + abLng * abLng;
      final t = lenSq > 0
          ? (((target.latitude - a.latitude) * abLat +
                        (target.longitude - a.longitude) * abLng) /
                    lenSq)
                .clamp(0.0, 1.0)
          : 0.0;

      final projLat = a.latitude + abLat * t;
      final projLng = a.longitude + abLng * t;
      final dLat = target.latitude - projLat;
      final dLng = target.longitude - projLng;
      final distSq = dLat * dLat + dLng * dLng;
      final segMeters =
          cumulativeMeters[i] +
          (cumulativeMeters[i + 1] - cumulativeMeters[i]) * t;

      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        bestMeters = segMeters;
      }

      if (preferredBearingDegrees != null) {
        final angleDiff = _angularDifference(
          preferredBearingDegrees,
          segmentBearings[i],
        );
        // Prefer road segments aligned with the vehicle's heading (crucial on
        // Copacabana's parallel one-way avenues) within ~250m (~0.0023 deg).
        if (angleDiff <= 95.0 && distSq < 0.0023 * 0.0023) {
          if (distSq < bestAlignedDistSq) {
            bestAlignedDistSq = distSq;
            bestAlignedMeters = segMeters;
            hasAligned = true;
          }
        }
      }
    }

    return (hasAligned ? bestAlignedMeters : bestMeters).clamp(
      0.0,
      totalMeters,
    );
  }

  int countStopsBetween(double startMeters, double endMeters) {
    if (endMeters <= startMeters + 40.0 || stopMeters.isEmpty) return 0;
    var count = 0;
    for (final s in stopMeters) {
      if (s > startMeters + 40.0 && s < endMeters - 40.0) {
        count++;
      }
    }
    return count;
  }

  static double _bearingDegrees(LatLng from, LatLng to) {
    final dLat = to.latitude - from.latitude;
    final dLng = to.longitude - from.longitude;
    if (dLat == 0 && dLng == 0) return 0;
    final radians = math.atan2(dLng, dLat);
    return (radians * 180 / math.pi + 360) % 360;
  }

  static double _angularDifference(double a, double b) {
    final diff = ((a - b).abs()) % 360.0;
    return diff > 180.0 ? 360.0 - diff : diff;
  }
}
