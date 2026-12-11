import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';

class PolylineSnapResult {
  const PolylineSnapResult({
    required this.arcMeters,
    required this.snappedPoint,
    required this.segmentBearingDegrees,
    required this.perpendicularDistanceMeters,
  });

  /// Arc-length position along the polyline in `[0, totalMeters]`.
  final double arcMeters;

  /// Exact coordinate snapped onto the polyline segment.
  final LatLng snappedPoint;

  /// Forward bearing (degrees `[0, 360)`) of the matched polyline segment.
  final double segmentBearingDegrees;

  /// Physical perpendicular distance (meters) from raw GPS point to [snappedPoint].
  final double perpendicularDistanceMeters;
}

/// Lightweight, allocation-minimal 1D spatial index for a [BusRoute] polyline.
///
/// Uses local WGS84 equirectangular planar coordinates (`Float64List`) so
/// per-poll GPS map-matching runs with zero trigonometric calls in inner loops,
/// and `sampleMeters` runs in `O(log N)` binary search.
class RoutePolylineIndex {
  RoutePolylineIndex._(
    this._vx,
    this._vy,
    this._originLat,
    this._originLng,
    this._metersPerDegLat,
    this._metersPerDegLng, {
    required this.points,
    required this.cumulativeMeters,
    required this.segmentBearings,
    required this.totalMeters,
    required this.turnaroundMeters,
    required this.stopMeters,
  });

  factory RoutePolylineIndex.fromRoute(BusRoute route) {
    final points = route.path;
    final n = points.length;
    if (n == 0) {
      return RoutePolylineIndex._(
        Float64List(0),
        Float64List(0),
        0,
        0,
        110700,
        102000,
        points: const [],
        cumulativeMeters: Float64List(0),
        segmentBearings: Float64List(0),
        totalMeters: 0,
        turnaroundMeters: 0,
        stopMeters: const [],
      );
    }

    final originLat = points.first.latitude;
    final originLng = points.first.longitude;
    final refLatRad = originLat * math.pi / 180.0;
    final metersPerDegLat = 111132.954 - 559.822 * math.cos(2.0 * refLatRad);
    final metersPerDegLng = 111412.84 * math.cos(refLatRad);

    final vx = Float64List(n);
    final vy = Float64List(n);
    final cumulative = Float64List(n);
    final bearings = Float64List(math.max(0, n - 1));

    var total = 0.0;
    var farthestTurnDistSq = -1.0;
    var turnaroundMeters = 0.0;

    for (var i = 0; i < n; i++) {
      final pt = points[i];
      final x = (pt.longitude - originLng) * metersPerDegLng;
      final y = (pt.latitude - originLat) * metersPerDegLat;
      vx[i] = x;
      vy[i] = y;

      if (i > 0) {
        final dx = x - vx[i - 1];
        final dy = y - vy[i - 1];
        total += math.sqrt(dx * dx + dy * dy);
        cumulative[i] = total;
        bearings[i - 1] = _bearingFromPlanar(dx, dy);
      }

      final distFromOriginSq = x * x + y * y;
      if (distFromOriginSq > farthestTurnDistSq) {
        farthestTurnDistSq = distFromOriginSq;
        turnaroundMeters = total;
      }
    }

    final temp = RoutePolylineIndex._(
      vx,
      vy,
      originLat,
      originLng,
      metersPerDegLat,
      metersPerDegLng,
      points: points,
      cumulativeMeters: cumulative,
      segmentBearings: bearings,
      totalMeters: total,
      turnaroundMeters: turnaroundMeters,
      stopMeters: const [],
    );

    final stops = <double>[];
    if (total > 0) {
      for (final stopLoc in route.stopLocations) {
        stops.add(temp.snap(stopLoc).arcMeters);
      }
      stops.sort();
    }

    return RoutePolylineIndex._(
      vx,
      vy,
      originLat,
      originLng,
      metersPerDegLat,
      metersPerDegLng,
      points: points,
      cumulativeMeters: cumulative,
      segmentBearings: bearings,
      totalMeters: total,
      turnaroundMeters: turnaroundMeters,
      stopMeters: List<double>.unmodifiable(stops),
    );
  }

  final List<LatLng> points;
  final Float64List _vx;
  final Float64List _vy;
  final Float64List cumulativeMeters;
  final Float64List segmentBearings;
  final double totalMeters;

  /// Arc-length at the loop's far turnaround point (e.g. Praça General Osório),
  /// separating `ida` (`0..turnaroundMeters`) from `volta` (`turnaroundMeters..totalMeters`).
  final double turnaroundMeters;

  final List<double> stopMeters;

  final double _originLat;
  final double _originLng;
  final double _metersPerDegLat;
  final double _metersPerDegLng;

  /// Snaps [rawPoint] onto the best matching segment of this route polyline,
  /// using [bearingDegrees], [sentido] (`ida` / `volta`), and optional
  /// [previousMeters] to disambiguate parallel one-way streets and crossings.
  PolylineSnapResult snap(
    LatLng rawPoint, {
    double? bearingDegrees,
    String? sentido,
    double? previousMeters,
    bool isOneWayLoop = false,
  }) {
    if (points.isEmpty) {
      return PolylineSnapResult(
        arcMeters: 0,
        snappedPoint: rawPoint,
        segmentBearingDegrees: 0,
        perpendicularDistanceMeters: 0,
      );
    }
    if (points.length == 1 || totalMeters <= 0) {
      final dx = (rawPoint.longitude - _originLng) * _metersPerDegLng;
      final dy = (rawPoint.latitude - _originLat) * _metersPerDegLat;
      return PolylineSnapResult(
        arcMeters: 0,
        snappedPoint: points.first,
        segmentBearingDegrees: 0,
        perpendicularDistanceMeters: math.sqrt(dx * dx + dy * dy),
      );
    }

    final tx = (rawPoint.longitude - _originLng) * _metersPerDegLng;
    final ty = (rawPoint.latitude - _originLat) * _metersPerDegLat;

    final normalizedSentido = sentido?.trim().toLowerCase();
    final checkIda = isOneWayLoop && normalizedSentido == 'ida';
    final checkVolta = isOneWayLoop && normalizedSentido == 'volta';

    var bestScore = double.infinity;
    var bestPerpMeters = double.infinity;
    var bestArcMeters = 0.0;
    var bestSegIndex = 0;
    var bestT = 0.0;

    final segCount = points.length - 1;
    for (var i = 0; i < segCount; i++) {
      final ax = _vx[i];
      final ay = _vy[i];
      final abx = _vx[i + 1] - ax;
      final aby = _vy[i + 1] - ay;
      final lenSq = abx * abx + aby * aby;

      var t = 0.0;
      if (lenSq > 0) {
        t = ((tx - ax) * abx + (ty - ay) * aby) / lenSq;
        if (t < 0.0) {
          t = 0.0;
        } else if (t > 1.0) {
          t = 1.0;
        }
      }

      final dx = tx - (ax + abx * t);
      final dy = ty - (ay + aby * t);
      final perpMeters = math.sqrt(dx * dx + dy * dy);
      final segMeters =
          cumulativeMeters[i] +
          (cumulativeMeters[i + 1] - cumulativeMeters[i]) * t;

      var score = perpMeters;

      if (bearingDegrees != null) {
        final angleDiff = angularDifference(bearingDegrees, segmentBearings[i]);
        if (angleDiff > 95.0) {
          score += 260.0;
        } else {
          score += angleDiff * 0.25;
        }
      }

      if (checkIda && segMeters > turnaroundMeters + 140.0) {
        score += 180.0;
      } else if (checkVolta && segMeters < turnaroundMeters - 140.0) {
        score += 180.0;
      }

      if (previousMeters != null && isOneWayLoop) {
        final loopDist = signedLoopDelta(previousMeters, segMeters).abs();
        if (loopDist > 1200.0) {
          score += 110.0;
        }
      }

      if (score < bestScore) {
        bestScore = score;
        bestPerpMeters = perpMeters;
        bestArcMeters = segMeters;
        bestSegIndex = i;
        bestT = t;
      }
    }

    final a = points[bestSegIndex];
    final b = points[bestSegIndex + 1];
    final snappedPoint = LatLng(
      a.latitude + (b.latitude - a.latitude) * bestT,
      a.longitude + (b.longitude - a.longitude) * bestT,
    );

    return PolylineSnapResult(
      arcMeters: bestArcMeters.clamp(0.0, totalMeters),
      snappedPoint: snappedPoint,
      segmentBearingDegrees: segmentBearings[bestSegIndex],
      perpendicularDistanceMeters: bestPerpMeters,
    );
  }

  /// Samples exact coordinate and forward bearing at [arcMeters] in `O(log N)`.
  ({LatLng position, double bearingDegrees}) sampleMeters(
    double arcMeters, {
    int direction = 1,
    bool wrapLoop = false,
  }) {
    if (points.isEmpty) {
      return (position: const LatLng(0, 0), bearingDegrees: 0.0);
    }
    if (points.length == 1 || totalMeters <= 0) {
      return (position: points.first, bearingDegrees: 0.0);
    }

    final double targetMeters;
    if (wrapLoop) {
      final mod = arcMeters % totalMeters;
      targetMeters = mod < 0 ? mod + totalMeters : mod;
    } else {
      targetMeters = arcMeters.clamp(0.0, totalMeters);
    }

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

    final segStart = cumulativeMeters[low];
    final segLen = cumulativeMeters[low + 1] - segStart;
    final t = segLen > 0
        ? ((targetMeters - segStart) / segLen).clamp(0.0, 1.0)
        : 0.0;

    final start = points[low];
    final end = points[low + 1];
    final pos = LatLng(
      start.latitude + (end.latitude - start.latitude) * t,
      start.longitude + (end.longitude - start.longitude) * t,
    );

    var bearing = segmentBearings[low];
    if (!wrapLoop && direction < 0) {
      bearing = (bearing + 180.0) % 360.0;
    }

    return (position: pos, bearingDegrees: bearing);
  }

  /// Shortest signed displacement along `[0, totalMeters)` loop from
  /// [fromMeters] to [toMeters], in `(-totalMeters / 2, +totalMeters / 2]`.
  double signedLoopDelta(double fromMeters, double toMeters) {
    if (totalMeters <= 0) return 0.0;
    final half = totalMeters * 0.5;
    var delta = (toMeters - fromMeters) % totalMeters;
    if (delta > half) {
      delta -= totalMeters;
    } else if (delta <= -half) {
      delta += totalMeters;
    }
    return delta;
  }

  /// Wraps [arcMeters] into `[0, totalMeters)`.
  double wrapMeters(double arcMeters) {
    if (totalMeters <= 0) return 0.0;
    final mod = arcMeters % totalMeters;
    return mod < 0 ? mod + totalMeters : mod;
  }

  /// Counts stops strictly between [startMeters] and [endMeters] (with a 40 m
  /// margin around endpoints).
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

  static double _bearingFromPlanar(double dxMeters, double dyMeters) {
    if (dxMeters == 0 && dyMeters == 0) return 0.0;
    final radians = math.atan2(dxMeters, dyMeters);
    return (radians * 180.0 / math.pi + 360.0) % 360.0;
  }

  static double angularDifference(double a, double b) {
    final diff = (a - b).abs() % 360.0;
    return diff > 180.0 ? 360.0 - diff : diff;
  }
}
