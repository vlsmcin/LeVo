import 'package:latlong2/latlong.dart';

import 'bus_route.dart';

class StopBusArrival {
  const StopBusArrival({required this.route, required this.arrival});

  final BusRoute route;
  final BusArrival arrival;

  double get occupancyRatio {
    if (arrival.capacity <= 0) return 0;
    return (arrival.passengers / arrival.capacity).clamp(0.0, 1.0);
  }

  String get occupancyCountLabel => '${arrival.passengers}/${arrival.capacity}';
}

class BusStop {
  const BusStop({
    required this.id,
    required this.name,
    required this.location,
    required this.nextBuses,
    this.subtitle,
    this.lineRefs = const [],
    this.isLiveOsmData = false,
  });

  final String id;
  final String name;
  final String? subtitle;
  final LatLng location;
  final List<String> lineRefs;
  final List<StopBusArrival> nextBuses;
  final bool isLiveOsmData;

  StopBusArrival? get soonestBus => nextBuses.isEmpty ? null : nextBuses.first;

  bool servesRoute(BusRoute route) => nextBuses.any(
    (bus) =>
        bus.route.name == route.name &&
        bus.route.origin == route.origin &&
        bus.route.destination == route.destination,
  );
}
