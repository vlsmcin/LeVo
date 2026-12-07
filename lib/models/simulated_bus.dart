import 'package:latlong2/latlong.dart';

import 'bus_route.dart';

class SimulatedBus {
  const SimulatedBus({
    required this.id,
    required this.route,
    required this.busName,
    required this.busNumber,
    required this.passengers,
    required this.capacity,
    required this.progress,
    required this.direction,
    required this.position,
    required this.bearingDegrees,
    required this.speedMetersPerSecond,
    required this.minutesFromNow,
    required this.updated,
    this.dwellRemainingSeconds = 0,
    this.hasUserReport = false,
    this.userReportCooldownSeconds = 0,
  });

  final String id;
  final BusRoute route;
  final String busName;
  final String busNumber;
  final int passengers;
  final int capacity;

  /// Normalized progress along [route.path], in `[0.0, 1.0]`.
  final double progress;

  /// `+1` for origin → destination, `-1` for destination → origin.
  final int direction;

  final LatLng position;
  final double bearingDegrees;
  final double speedMetersPerSecond;
  final int minutesFromNow;
  final String updated;

  /// Seconds remaining before departing from the current bus stop (`0` = moving).
  final double dwellRemainingSeconds;

  final bool hasUserReport;
  final double userReportCooldownSeconds;

  bool get isStopped => dwellRemainingSeconds > 0;

  Occupancy get occupancy => occupancyFromCount(passengers, capacity);

  double get occupancyRatio {
    if (capacity <= 0) return 0;
    return (passengers / capacity).clamp(0.0, 1.0);
  }

  String get directionLabel => direction >= 0
      ? '${route.origin} → ${route.destination}'
      : '${route.destination} → ${route.origin}';

  BusArrival toBusArrival() => BusArrival(
    minutesFromNow: minutesFromNow,
    occupancy: occupancy,
    updated: updated,
    busName: busName,
    busNumber: busNumber,
    passengers: passengers,
    capacity: capacity,
  );

  SimulatedBus copyWith({
    int? passengers,
    double? progress,
    int? direction,
    LatLng? position,
    double? bearingDegrees,
    int? minutesFromNow,
    String? updated,
    double? dwellRemainingSeconds,
    bool? hasUserReport,
    double? userReportCooldownSeconds,
  }) => SimulatedBus(
    id: id,
    route: route,
    busName: busName,
    busNumber: busNumber,
    passengers: passengers ?? this.passengers,
    capacity: capacity,
    progress: progress ?? this.progress,
    direction: direction ?? this.direction,
    position: position ?? this.position,
    bearingDegrees: bearingDegrees ?? this.bearingDegrees,
    speedMetersPerSecond: speedMetersPerSecond,
    minutesFromNow: minutesFromNow ?? this.minutesFromNow,
    updated: updated ?? this.updated,
    dwellRemainingSeconds: dwellRemainingSeconds ?? this.dwellRemainingSeconds,
    hasUserReport: hasUserReport ?? this.hasUserReport,
    userReportCooldownSeconds:
        userReportCooldownSeconds ?? this.userReportCooldownSeconds,
  );
}
