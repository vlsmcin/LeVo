import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/simulated_bus.dart';
import 'bus_fleet_controller.dart';

class BusSimulationController extends BusFleetController {
  BusSimulationController({
    required List<BusRoute> routes,
    this.tickInterval = const Duration(milliseconds: 100),
    this.userReportCooldown = const Duration(seconds: 45),
    this.stopDwellSeconds = 6.0,
    this.terminalDwellSeconds = 10.0,
  }) : _routes = List<BusRoute>.unmodifiable(routes) {
    _initializeFleet();
  }

  static const Distance _distance = Distance();
  static const List<double> _fallbackCheckpoints = [
    0.16,
    0.33,
    0.50,
    0.67,
    0.84,
  ];
  static const double _stopEpsilon = 1e-6;

  final List<BusRoute> _routes;
  final Duration tickInterval;
  final Duration userReportCooldown;

  /// Base pause duration (in seconds) when a bus halts at an intermediate stop.
  final double stopDwellSeconds;

  /// Pause duration (in seconds) when a bus turns around at a route terminal.
  final double terminalDwellSeconds;

  final Map<String, _RouteTrack> _tracksByRouteCode = {};
  final List<SimulatedBus> _buses = [];
  Timer? _timer;
  int _stepCounter = 0;

  List<BusRoute> get routes => _routes;

  @override
  List<SimulatedBus> get buses => List<SimulatedBus>.unmodifiable(_buses);

  @override
  bool get isRunning => _timer?.isActive ?? false;

  @override
  bool get isLiveGps => false;

  SimulatedBus? busById(String id) {
    for (final bus in _buses) {
      if (bus.id == id) return bus;
    }
    return null;
  }

  List<SimulatedBus> busesForRoute(BusRoute route) =>
      _buses.where((bus) => bus.route.code == route.code).toList();

  void _initializeFleet() {
    for (var routeIndex = 0; routeIndex < _routes.length; routeIndex++) {
      final route = _routes[routeIndex];
      if (!route.hasPath) continue;

      final track = _RouteTrack.fromRoute(route, _distance);
      if (track.totalMeters <= 0) continue;
      _tracksByRouteCode[route.code] = track;

      final count = route.arrivals.length;
      for (var i = 0; i < count; i++) {
        final arrival = route.arrivals[i];
        final baseSlot = (i + 0.5) / math.max(1, count);
        final phaseShift = ((routeIndex % 3) - 1) * 0.04;
        final initialProgress = (baseSlot + phaseShift).clamp(0.06, 0.94);
        final direction = (i + routeIndex).isEven ? 1 : -1;
        final sample = track.sampleAt(initialProgress, direction: direction);
        // Realistic urban bus cruising speed: ~6.8 to 8.15 m/s (~24.5 to 29.3 km/h).
        final speed = 6.8 + ((routeIndex * 3 + i * 2) % 4) * 0.45;

        _buses.add(
          SimulatedBus(
            id: '${route.code}_${arrival.busNumber}',
            route: route,
            busName: arrival.busName,
            busNumber: arrival.busNumber,
            passengers: arrival.passengers,
            capacity: arrival.capacity,
            progress: initialProgress,
            direction: direction,
            position: sample.position,
            bearingDegrees: sample.bearingDegrees,
            speedMetersPerSecond: speed,
            minutesFromNow: arrival.minutesFromNow,
            updated: arrival.updated,
          ),
        );
      }
    }
  }

  @override
  void start() {
    if (_timer?.isActive ?? false) return;
    _timer = Timer.periodic(tickInterval, (_) => step(tickInterval));
  }

  @override
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Advances all simulated buses by [dt]. Exposed for deterministic tests.
  void step(Duration dt) {
    final dtSeconds = dt.inMicroseconds / Duration.microsecondsPerSecond;
    if (dtSeconds <= 0 || _buses.isEmpty) return;

    _stepCounter++;

    for (var i = 0; i < _buses.length; i++) {
      final bus = _buses[i];
      final track = _tracksByRouteCode[bus.route.code];
      if (track == null || track.totalMeters <= 0) continue;

      final nextCooldown = math.max(
        0.0,
        bus.userReportCooldownSeconds - dtSeconds,
      );
      final nextHasUserReport = bus.hasUserReport && nextCooldown > 0;

      // If currently stopped at a bus stop, count down dwell time without moving.
      if (bus.dwellRemainingSeconds > 0) {
        final remainingDwell = math.max(
          0.0,
          bus.dwellRemainingSeconds - dtSeconds,
        );
        _buses[i] = bus.copyWith(
          dwellRemainingSeconds: remainingDwell,
          hasUserReport: nextHasUserReport,
          userReportCooldownSeconds: nextCooldown,
        );
        continue;
      }

      final deltaProgress =
          (bus.speedMetersPerSecond * dtSeconds) / track.totalMeters;
      final previousProgress = bus.progress;
      var nextProgress = previousProgress + bus.direction * deltaProgress;
      var nextDirection = bus.direction;
      var nextDwell = 0.0;
      var nextPassengers = bus.passengers;
      var nextUpdated = bus.updated;
      var finalHasUserReport = nextHasUserReport;

      // Check if an intermediate bus stop was reached during this step.
      final reachedStop = _findFirstReachedStop(
        stops: track.intermediateStopProgresses,
        previousProgress: previousProgress,
        candidateProgress: nextProgress,
        direction: bus.direction,
      );

      if (reachedStop != null) {
        nextProgress = reachedStop;
        final hash = _deterministicHash(
          bus.id,
          _stepCounter + (reachedStop * 1000).round(),
        );
        // Slight organic variation around stopDwellSeconds (e.g., 5.0..8.0s).
        final dwellJitter = ((hash % 4) - 1).toDouble();
        nextDwell = math.max(0.0, stopDwellSeconds + dwellJitter);

        if (nextCooldown <= 0) {
          final delta = _passengerDeltaForStop(
            busId: bus.id,
            stopProgress: reachedStop,
            stepCounter: _stepCounter,
          );
          nextPassengers = (bus.passengers + delta).clamp(4, bus.capacity + 10);
          nextUpdated = 'agora · simulado';
          finalHasUserReport = false;
        }
      } else if (nextProgress >= 1.0) {
        nextProgress = 1.0;
        nextDirection = -1;
        nextDwell = terminalDwellSeconds;
        if (nextCooldown <= 0) {
          final hash = _deterministicHash(bus.id, _stepCounter);
          nextPassengers = 14 + (hash % 21);
          nextUpdated = 'agora · simulado';
          finalHasUserReport = false;
        }
      } else if (nextProgress <= 0.0) {
        nextProgress = 0.0;
        nextDirection = 1;
        nextDwell = terminalDwellSeconds;
        if (nextCooldown <= 0) {
          final hash = _deterministicHash(bus.id, _stepCounter);
          nextPassengers = 14 + (hash % 21);
          nextUpdated = 'agora · simulado';
          finalHasUserReport = false;
        }
      }

      final sample = track.sampleAt(nextProgress, direction: nextDirection);
      _buses[i] = bus.copyWith(
        passengers: nextPassengers,
        progress: nextProgress,
        direction: nextDirection,
        position: sample.position,
        bearingDegrees: sample.bearingDegrees,
        updated: nextUpdated,
        dwellRemainingSeconds: nextDwell,
        hasUserReport: finalHasUserReport,
        userReportCooldownSeconds: nextCooldown,
      );
    }

    notifyListeners();
  }

  @override
  void reportPassengers(String busId, int passengers) {
    final clamped = passengers.clamp(0, 150);
    var changed = false;
    for (var i = 0; i < _buses.length; i++) {
      if (_buses[i].id == busId) {
        _buses[i] = _buses[i].copyWith(
          passengers: clamped,
          updated: 'agora · seu relato',
          hasUserReport: true,
          userReportCooldownSeconds: userReportCooldown.inSeconds.toDouble(),
        );
        changed = true;
        break;
      }
    }
    if (changed) notifyListeners();
  }

  @override
  void reportPassengersByNumber(String busNumber, int passengers) {
    final clamped = passengers.clamp(0, 150);
    var changed = false;
    for (var i = 0; i < _buses.length; i++) {
      if (_buses[i].busNumber == busNumber) {
        _buses[i] = _buses[i].copyWith(
          passengers: clamped,
          updated: 'agora · seu relato',
          hasUserReport: true,
          userReportCooldownSeconds: userReportCooldown.inSeconds.toDouble(),
        );
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  static double? _findFirstReachedStop({
    required List<double> stops,
    required double previousProgress,
    required double candidateProgress,
    required int direction,
  }) {
    if (stops.isEmpty) return null;
    if (direction >= 0) {
      for (final stop in stops) {
        if (stop > previousProgress + _stopEpsilon &&
            stop <= candidateProgress) {
          return stop;
        }
      }
    } else {
      for (var i = stops.length - 1; i >= 0; i--) {
        final stop = stops[i];
        if (stop < previousProgress - _stopEpsilon &&
            stop >= candidateProgress) {
          return stop;
        }
      }
    }
    return null;
  }

  static int _passengerDeltaForStop({
    required String busId,
    required double stopProgress,
    required int stepCounter,
  }) {
    final hash = _deterministicHash(
      busId,
      stepCounter + (stopProgress * 1000).round(),
    );
    var delta = (hash % 13) - 5;
    if (stopProgress >= 0.30 && stopProgress <= 0.70) {
      delta += 1;
    } else if (stopProgress < 0.20 || stopProgress > 0.80) {
      delta -= 1;
    }
    return delta == 0 ? (hash.isEven ? 2 : -2) : delta;
  }

  static int _deterministicHash(String id, int salt) {
    var hash = 5381 ^ salt;
    for (final unit in id.codeUnits) {
      hash = ((hash * 33) ^ unit) & 0x7fffffff;
    }
    return hash;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

class _TrackSample {
  const _TrackSample({required this.position, required this.bearingDegrees});

  final LatLng position;
  final double bearingDegrees;
}

class _RouteTrack {
  _RouteTrack({
    required this.points,
    required this.cumulativeMeters,
    required this.totalMeters,
    required this.intermediateStopProgresses,
  });

  factory _RouteTrack.fromRoute(BusRoute route, Distance distance) {
    final points = route.path;
    final cumulative = <double>[0.0];
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += distance.as(LengthUnit.Meter, points[i - 1], points[i]);
      cumulative.add(total);
    }

    final stopProgresses = <double>[];
    if (total > 0 && route.stopLocations.isNotEmpty) {
      for (final stopLoc in route.stopLocations) {
        final progress = _nearestProgressOnPath(
          points: points,
          cumulativeMeters: cumulative,
          totalMeters: total,
          target: stopLoc,
        );
        // Ignore terminal endpoints (0.0 / 1.0) because terminals have dedicated turnaround handling.
        if (progress > 0.01 && progress < 0.99) {
          stopProgresses.add(progress);
        }
      }
      stopProgresses.sort();
    } else {
      stopProgresses.addAll(BusSimulationController._fallbackCheckpoints);
    }

    return _RouteTrack(
      points: points,
      cumulativeMeters: cumulative,
      totalMeters: total,
      intermediateStopProgresses: stopProgresses,
    );
  }

  final List<LatLng> points;
  final List<double> cumulativeMeters;
  final double totalMeters;
  final List<double> intermediateStopProgresses;

  static double _nearestProgressOnPath({
    required List<LatLng> points,
    required List<double> cumulativeMeters,
    required double totalMeters,
    required LatLng target,
  }) {
    var bestDistSq = double.infinity;
    var bestMeters = 0.0;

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

      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        final segLen = cumulativeMeters[i + 1] - cumulativeMeters[i];
        bestMeters = cumulativeMeters[i] + segLen * t;
      }
    }

    return (bestMeters / totalMeters).clamp(0.0, 1.0);
  }

  _TrackSample sampleAt(double progress, {required int direction}) {
    final clamped = progress.clamp(0.0, 1.0);
    if (points.length < 2 || totalMeters <= 0) {
      return _TrackSample(position: points.first, bearingDegrees: 0);
    }

    final targetMeters = clamped * totalMeters;

    var low = 0;
    var high = cumulativeMeters.length - 2;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (cumulativeMeters[mid + 1] < targetMeters) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }

    final segStartMeters = cumulativeMeters[low];
    final segEndMeters = cumulativeMeters[low + 1];
    final segLength = segEndMeters - segStartMeters;
    final t = segLength > 0
        ? ((targetMeters - segStartMeters) / segLength).clamp(0.0, 1.0)
        : 0.0;

    final start = points[low];
    final end = points[low + 1];
    final position = LatLng(
      start.latitude + (end.latitude - start.latitude) * t,
      start.longitude + (end.longitude - start.longitude) * t,
    );

    final from = direction >= 0 ? start : end;
    final to = direction >= 0 ? end : start;
    final bearing = _bearingDegrees(from, to);

    return _TrackSample(position: position, bearingDegrees: bearing);
  }

  static double _bearingDegrees(LatLng from, LatLng to) {
    final dLat = to.latitude - from.latitude;
    final dLng = to.longitude - from.longitude;
    if (dLat == 0 && dLng == 0) return 0;
    final radians = math.atan2(dLng, dLat);
    return (radians * 180 / math.pi + 360) % 360;
  }
}
