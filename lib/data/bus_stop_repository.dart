import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/city_mode.dart';
import '../services/overpass_stop_service.dart';
import 'mock_bus_repository.dart';
import 'recife_route_paths.dart';
import 'rio_copacabana_paths.dart';

class StopFetchResult {
  const StopFetchResult({
    required this.stops,
    required this.usedFallback,
    this.notice,
  });

  final List<BusStop> stops;
  final bool usedFallback;
  final String? notice;
}

class BusStopRepository {
  BusStopRepository({
    OverpassStopService? overpassService,
    this.mockBusRepository = const MockBusRepository(),
  }) : _overpassService = overpassService ?? OverpassStopService();

  final OverpassStopService _overpassService;
  final MockBusRepository mockBusRepository;

  TransitCity get city => mockBusRepository.city;

  List<BusRoute> get routes => mockBusRepository.routes;

  /// Returns every curated stop belonging to the active bus lines in the app,
  /// anchored along their route polylines.
  Future<StopFetchResult> fetchLineStops({int refreshSeed = 0}) async =>
      StopFetchResult(
        stops: _buildCuratedLineStops(refreshSeed),
        usedFallback: false,
      );

  Future<StopFetchResult> fetchStopsNear(
    LatLng center, {
    double radiusMeters = 750,
    int limit = 12,
    int refreshSeed = 0,
  }) async {
    try {
      final osmStops = await _overpassService.fetchStops(
        center: center,
        radiusMeters: radiusMeters,
        limit: limit,
      );
      if (osmStops.isNotEmpty) {
        final mapped = osmStops
            .map(
              (stop) => _enrichStop(
                stop,
                isLiveOsm: true,
                seed: refreshSeed,
                strictLineRefs: false,
              ),
            )
            .toList();
        return StopFetchResult(stops: mapped, usedFallback: false);
      }
      return StopFetchResult(
        stops: _buildCuratedLineStops(refreshSeed),
        usedFallback: true,
        notice:
            'Nenhuma parada encontrada nesta área. Exibindo paradas das linhas.',
      );
    } catch (_) {
      return StopFetchResult(
        stops: _buildCuratedLineStops(refreshSeed),
        usedFallback: true,
        notice:
            'Sem conexão com OpenStreetMap. Exibindo paradas das linhas em Recife.',
      );
    }
  }

  List<BusRoute> searchRoutes(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return routes;
    return routes.where((route) {
      final haystack = _normalize(
        '${route.name} ${route.code} ${route.origin} ${route.destination}',
      );
      return haystack.contains(normalized);
    }).toList();
  }

  List<BusStop> searchStops(List<BusStop> stops, String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return stops;
    return stops.where((stop) {
      final routeText = stop.nextBuses
          .map(
            (bus) =>
                '${bus.route.name} ${bus.route.origin} ${bus.route.destination}',
          )
          .join(' ');
      final haystack = _normalize(
        '${stop.name} ${stop.subtitle ?? ''} ${stop.lineRefs.join(' ')} $routeText',
      );
      return haystack.contains(normalized);
    }).toList();
  }

  List<BusStop> _buildCuratedLineStops(int seed) {
    final sourceStops = switch (city) {
      TransitCity.recife => RecifeRoutePaths.allLineStops,
      TransitCity.rioCopacabana => RioCopacabanaPaths.allLineStops,
    };
    return sourceStops
        .map(
          (stop) => _enrichStop(
            stop,
            isLiveOsm: false,
            seed: seed,
            strictLineRefs: true,
          ),
        )
        .toList();
  }

  BusStop _enrichStop(
    OsmBusStop raw, {
    required bool isLiveOsm,
    required int seed,
    required bool strictLineRefs,
  }) {
    final allRoutes = routes;
    final hash = _stableHash(raw.id);

    final matched = <BusRoute>[];
    for (final ref in raw.lineRefs) {
      for (final route in allRoutes) {
        if (route.code == ref && !matched.contains(route)) {
          matched.add(route);
        }
      }
    }

    if (!strictLineRefs || matched.isEmpty) {
      var cursor = hash % allRoutes.length;
      while (matched.length < allRoutes.length) {
        final candidate = allRoutes[cursor % allRoutes.length];
        if (!matched.contains(candidate)) {
          matched.add(candidate);
        }
        cursor++;
      }
    }

    // Show 2 upcoming departures per serving line on single-line stops,
    // or 1-2 per line on shared transfer stops, sorted by ETA.
    final arrivalsPerRoute = matched.length == 1 ? 3 : 2;
    final arrivals = <StopBusArrival>[];

    for (var routeIdx = 0; routeIdx < matched.length; routeIdx++) {
      final route = matched[routeIdx];
      final takeCount = arrivalsPerRoute.clamp(1, route.arrivals.length);

      for (var slot = 0; slot < takeCount; slot++) {
        final arrivalIndex =
            (hash + routeIdx + slot + seed) % route.arrivals.length;
        final baseArrival = route.arrivals[arrivalIndex];
        final minuteOffset = ((hash + routeIdx * 3 + seed) % 4) + slot * 9;
        final passengerDelta =
            ((hash + routeIdx * 7 + slot * 5 + seed * 3) % 7) - 3;
        final adjustedPassengers = (baseArrival.passengers + passengerDelta)
            .clamp(6, baseArrival.capacity + 12);
        final adjustedMinutes = (baseArrival.minutesFromNow + minuteOffset)
            .clamp(1, 55);

        arrivals.add(
          StopBusArrival(
            route: route,
            arrival: BusArrival(
              minutesFromNow: adjustedMinutes,
              occupancy: occupancyFromCount(
                adjustedPassengers,
                baseArrival.capacity,
              ),
              updated: baseArrival.updated,
              busName: baseArrival.busName,
              busNumber: baseArrival.busNumber,
              passengers: adjustedPassengers,
              capacity: baseArrival.capacity,
            ),
          ),
        );
      }
    }

    arrivals.sort(
      (a, b) => a.arrival.minutesFromNow.compareTo(b.arrival.minutesFromNow),
    );

    final effectiveRefs = raw.lineRefs.isNotEmpty
        ? raw.lineRefs
        : matched.map((route) => route.code).toList();

    return BusStop(
      id: raw.id,
      name: raw.name,
      subtitle: raw.subtitle,
      location: raw.location,
      lineRefs: effectiveRefs,
      nextBuses: arrivals,
      isLiveOsmData: isLiveOsm,
    );
  }

  static int _stableHash(String input) {
    var hash = 5381;
    for (final unit in input.codeUnits) {
      hash = ((hash * 33) ^ unit) & 0x7fffffff;
    }
    return hash;
  }

  static String _normalize(String input) {
    const replacements = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'í': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ç': 'c',
    };
    final lower = input.trim().toLowerCase();
    final buffer = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final char = lower[i];
      buffer.write(replacements[char] ?? char);
    }
    return buffer.toString();
  }
}
