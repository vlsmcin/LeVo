import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum Occupancy { light, moderate, full, intense }

Occupancy occupancyFromCount(int passengers, int capacity) {
  if (capacity <= 0) return Occupancy.light;
  final ratio = passengers / capacity;
  if (ratio > 1) return Occupancy.intense;
  if (ratio > .75) return Occupancy.full;
  if (ratio > .5) return Occupancy.moderate;
  return Occupancy.light;
}

extension OccupancyDetails on Occupancy {
  String get label => switch (this) {
    Occupancy.light => 'Leve',
    Occupancy.moderate => 'Moderado',
    Occupancy.full => 'Cheio',
    Occupancy.intense => 'Intenso',
  };

  String get quickReportLabel => switch (this) {
    Occupancy.light => 'Leve',
    Occupancy.moderate => 'Moderado',
    Occupancy.full => 'Cheio',
    Occupancy.intense => 'Superlotado',
  };

  int representativeCount(int capacity) {
    final safeCapacity = capacity > 0 ? capacity : 72;
    return switch (this) {
      Occupancy.light => (safeCapacity * 0.30).round(),
      Occupancy.moderate => (safeCapacity * 0.62).round(),
      Occupancy.full => (safeCapacity * 0.88).round(),
      Occupancy.intense => safeCapacity + 6,
    };
  }

  String get description => switch (this) {
    Occupancy.light => 'Há assentos livres',
    Occupancy.moderate => 'Em pé, com folga',
    Occupancy.full => 'Em pé, apertado',
    Occupancy.intense => 'Superlotado, difícil embarcar',
  };

  Color get color => switch (this) {
    Occupancy.light => const Color(0xff059669),
    Occupancy.moderate => const Color(0xffb45309),
    Occupancy.full => const Color(0xffc2410c),
    Occupancy.intense => const Color(0xffdc2626),
  };
}

class BusArrival {
  const BusArrival({
    required this.minutesFromNow,
    required this.occupancy,
    required this.updated,
    required this.busName,
    required this.busNumber,
    required this.passengers,
    required this.capacity,
  });

  final int minutesFromNow;
  final Occupancy occupancy;
  final String updated;
  final String busName;
  final String busNumber;
  final int passengers;
  final int capacity;
}

class BusRoute {
  const BusRoute({
    required this.name,
    required this.origin,
    required this.destination,
    required this.durationMinutes,
    required this.arrivals,
    this.color = const Color(0xff2563eb),
    this.path = const [],
    this.stopLocations = const [],
    this.isOneWayLoop = false,
  });

  final String name;
  final String origin;
  final String destination;
  final int durationMinutes;
  final List<BusArrival> arrivals;
  final Color color;
  final List<LatLng> path;
  final List<LatLng> stopLocations;

  /// Whether vehicles traverse [path] as a one-way loop (e.g. Copacabana's
  /// Barata Ribeiro -> General Osório -> Av. N. Sra. de Copacabana circulation)
  /// instead of ping-ponging back and forth between terminals.
  final bool isOneWayLoop;

  bool get hasPath => path.length >= 2;

  String get code {
    final match = RegExp(r'\d+').firstMatch(name);
    return match?.group(0) ?? name;
  }

  String get routeSummary => '$origin → $destination';
}
