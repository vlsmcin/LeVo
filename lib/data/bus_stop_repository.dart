import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../services/overpass_stop_service.dart';
import 'mock_bus_repository.dart';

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

  List<BusRoute> get routes => mockBusRepository.routes;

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
            .map((stop) => _enrichStop(stop, isLiveOsm: true, seed: refreshSeed))
            .toList();
        return StopFetchResult(stops: mapped, usedFallback: false);
      }
      return StopFetchResult(
        stops: _buildFallbackStops(refreshSeed),
        usedFallback: true,
        notice: 'Nenhuma parada encontrada nesta área. Exibindo paradas de Recife.',
      );
    } catch (_) {
      return StopFetchResult(
        stops: _buildFallbackStops(refreshSeed),
        usedFallback: true,
        notice: 'Sem conexão com OpenStreetMap. Exibindo paradas de demonstração.',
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
          .map((bus) => '${bus.route.name} ${bus.route.origin} ${bus.route.destination}')
          .join(' ');
      final haystack = _normalize(
        '${stop.name} ${stop.subtitle ?? ''} ${stop.lineRefs.join(' ')} $routeText',
      );
      return haystack.contains(normalized);
    }).toList();
  }

  List<BusStop> _buildFallbackStops(int seed) => _fallbackRecifeStops
      .map((stop) => _enrichStop(stop, isLiveOsm: false, seed: seed))
      .toList();

  BusStop _enrichStop(
    OsmBusStop raw, {
    required bool isLiveOsm,
    required int seed,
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

    final targetCount = 3 + (hash % 2); // 3 or 4 upcoming buses per stop
    var cursor = hash % allRoutes.length;
    while (matched.length < targetCount && matched.length < allRoutes.length) {
      final candidate = allRoutes[cursor % allRoutes.length];
      if (!matched.contains(candidate)) {
        matched.add(candidate);
      }
      cursor++;
    }

    final arrivals = <StopBusArrival>[];
    for (var i = 0; i < matched.length; i++) {
      final route = matched[i];
      final arrivalIndex = (hash + i + seed) % route.arrivals.length;
      final baseArrival = route.arrivals[arrivalIndex];
      final minuteOffset = (hash + i * 3 + seed) % 5;
      final passengerDelta = ((hash + i * 7 + seed * 3) % 9) - 4;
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

  static const List<OsmBusStop> _fallbackRecifeStops = [
    OsmBusStop(
      id: 'mock:boa-vista-1',
      name: 'Parada Conde da Boa Vista — Soledade',
      subtitle: 'Av. Conde da Boa Vista',
      location: LatLng(-8.0578, -34.8856),
      lineRefs: ['207', '2450', '522'],
    ),
    OsmBusStop(
      id: 'mock:derby',
      name: 'Estação BRT Derby',
      subtitle: 'Praça do Derby',
      location: LatLng(-8.0554, -34.8992),
      lineRefs: ['1982', '2450', '522'],
    ),
    OsmBusStop(
      id: 'mock:parque-13-maio',
      name: 'Parada Parque 13 de Maio',
      subtitle: 'Rua do Hospício, Boa Vista',
      location: LatLng(-8.0586, -34.8812),
      lineRefs: ['522', '1982', '207'],
    ),
    OsmBusStop(
      id: 'mock:agamenon',
      name: 'Parada Av. Agamenon Magalhães',
      subtitle: 'Sentido Boa Viagem / Derby',
      location: LatLng(-8.0537, -34.8904),
      lineRefs: ['060', '207', '202'],
    ),
    OsmBusStop(
      id: 'mock:guararapes',
      name: 'Parada Av. Guararapes',
      subtitle: 'Santo Antônio, Centro',
      location: LatLng(-8.0628, -34.8794),
      lineRefs: ['522', '2450', '1982'],
    ),
    OsmBusStop(
      id: 'mock:espinheiro',
      name: 'Parada Rua do Espinheiro',
      subtitle: 'Espinheiro',
      location: LatLng(-8.0439, -34.8937),
      lineRefs: ['522', '060', '202'],
    ),
    OsmBusStop(
      id: 'mock:barro',
      name: 'Terminal Integrado do Barro',
      subtitle: 'Av. Dr. José Rufino, Barro',
      location: LatLng(-8.0886, -34.9457),
      lineRefs: ['207', '202', '060'],
    ),
    OsmBusStop(
      id: 'mock:macaxeira',
      name: 'Terminal Integrado da Macaxeira',
      subtitle: 'Av. Norte Miguel Arraes, Macaxeira',
      location: LatLng(-8.0155, -34.9301),
      lineRefs: ['207', '202', '060'],
    ),
  ];
}
