import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';
import 'arrival_eta_calculator.dart';
import 'route_polyline_index.dart';

/// Travel direction (`Sentido`) selected in the Live Line Hub.
enum LineDirection {
  /// From [BusRoute.origin] toward [BusRoute.destination] (`+1` / `Ida`).
  outbound,

  /// From [BusRoute.destination] toward [BusRoute.origin] (`-1` / `Volta`).
  inbound;

  int get sign => this == LineDirection.outbound ? 1 : -1;

  String labelFor(BusRoute route) => this == LineDirection.outbound
      ? 'Sentido ${route.destination}'
      : 'Sentido ${route.origin}';

  String shortDestinationFor(BusRoute route) =>
      this == LineDirection.outbound ? route.destination : route.origin;

  String terminalsSummaryFor(BusRoute route) => this == LineDirection.outbound
      ? '${route.origin} → ${route.destination}'
      : '${route.destination} → ${route.origin}';
}

/// A stop ordered along a specific [LineDirection] leg of a [BusRoute].
class OrderedLineStop {
  const OrderedLineStop({
    required this.stop,
    required this.legMeters,
    required this.isTerminal,
  });

  final BusStop stop;

  /// Monotonically increasing distance (meters) from the start of this leg.
  final double legMeters;

  final bool isTerminal;

  /// Transfer lines serving this stop *other* than [currentRouteCode].
  List<String> transferCodesFor(String currentRouteCode) => [
    for (final code in stop.lineRefs)
      if (code != currentRouteCode) code,
  ];
}

/// Position of an active [SimulatedBus] along a [LineDirection] thermometer leg.
class ThermometerBusPlacement {
  const ThermometerBusPlacement({
    required this.bus,
    required this.stopIndex,
    required this.isAtStop,
    required this.segmentProgress,
    required this.legMeters,
  });

  final SimulatedBus bus;

  /// Index in [LineLegSnapshot.stops]:
  /// - When [isAtStop] is `true`, the vehicle is halted/right at `stops[stopIndex]`.
  /// - When [isAtStop] is `false`, the vehicle is moving between
  ///   `stops[stopIndex]` and `stops[stopIndex + 1]`.
  final int stopIndex;

  final bool isAtStop;

  /// Normalized progress `[0.0, 1.0]` between `stops[stopIndex]` and
  /// `stops[stopIndex + 1]` when [isAtStop] is `false`.
  final double segmentProgress;

  final double legMeters;
}

/// A [RoadAlert] located along a [BusRoute]'s street corridor.
class CorridorRoadAlert {
  const CorridorRoadAlert({
    required this.alert,
    required this.perpendicularMeters,
    this.nearestStopIndex,
    this.nearestStopName,
  });

  final RoadAlert alert;
  final double perpendicularMeters;
  final int? nearestStopIndex;
  final String? nearestStopName;
}

enum RecommendationTone { goFirst, waitBetter, cautionAlert }

/// Smart boarding advice comparing live ETA, occupancy, and vehicle alerts.
class LineBusRecommendation {
  const LineBusRecommendation({
    required this.recommendedIndex,
    required this.headline,
    required this.explanation,
    required this.tone,
  });

  final int recommendedIndex;
  final String headline;
  final String explanation;
  final RecommendationTone tone;
}

/// Computed spatial snapshot for a [BusRoute] and active [LineDirection].
class LineLegSnapshot {
  const LineLegSnapshot({
    required this.direction,
    required this.stops,
    required this.busPlacements,
    required this.outboundBusCount,
    required this.inboundBusCount,
    required this.corridorAlerts,
  });

  final LineDirection direction;
  final List<OrderedLineStop> stops;
  final List<ThermometerBusPlacement> busPlacements;
  final int outboundBusCount;
  final int inboundBusCount;
  final List<CorridorRoadAlert> corridorAlerts;

  int get totalActiveBuses => outboundBusCount + inboundBusCount;

  int countForDirection(LineDirection target) =>
      target == LineDirection.outbound ? outboundBusCount : inboundBusCount;

  List<ThermometerBusPlacement> busesAtStop(int stopIndex) => [
    for (final p in busPlacements)
      if (p.isAtStop && p.stopIndex == stopIndex) p,
  ];

  List<ThermometerBusPlacement> busesAfterStop(int stopIndex) => [
    for (final p in busPlacements)
      if (!p.isAtStop && p.stopIndex == stopIndex) p,
  ];

  List<CorridorRoadAlert> alertsNearStop(int stopIndex) => [
    for (final c in corridorAlerts)
      if (c.nearestStopIndex == stopIndex) c,
  ];
}

/// Pure geometric & recommendation calculator powering the Live Line Hub.
class LineHubCalculator {
  LineHubCalculator({
    ArrivalEtaCalculator? etaCalculator,
    this.corridorAlertThresholdMeters = 150.0,
  }) : _etaCalculator = etaCalculator ?? ArrivalEtaCalculator();

  static const Distance _distance = Distance();

  final ArrivalEtaCalculator _etaCalculator;
  final double corridorAlertThresholdMeters;

  static bool stopServesRoute(BusStop stop, BusRoute route) =>
      stop.lineRefs.contains(route.code) || stop.servesRoute(route);

  /// Determines which [LineDirection] a [SimulatedBus] is currently travelling on.
  LineDirection directionForBus(BusRoute route, SimulatedBus bus) {
    if (!route.isOneWayLoop || !route.hasPath) {
      return bus.direction >= 0
          ? LineDirection.outbound
          : LineDirection.inbound;
    }
    final index = _etaCalculator.polylineIndexFor(route);
    if (index.totalMeters <= 0) {
      return bus.direction >= 0
          ? LineDirection.outbound
          : LineDirection.inbound;
    }
    final arcMeters = _resolveBusArcMeters(index, route, bus);
    return arcMeters <= index.turnaroundMeters + 35.0
        ? LineDirection.outbound
        : LineDirection.inbound;
  }

  /// Infers the exclusive [LineDirection] for [stop] on one-way loop routes,
  /// returning `null` if [stop] serves both directions (bi-directional lines or
  /// the shared turnaround terminal on a loop).
  LineDirection? exclusiveDirectionForStop(BusRoute route, BusStop stop) {
    if (!route.isOneWayLoop || !route.hasPath) return null;
    final index = _etaCalculator.polylineIndexFor(route);
    if (index.totalMeters <= 0) return null;

    final hint = _inferStopSentidoHint(stop);
    final snap = index.snap(
      stop.location,
      sentido: hint,
      isOneWayLoop: true,
    );
    if ((snap.arcMeters - index.turnaroundMeters).abs() <= 90.0 &&
        hint == null) {
      return null;
    }
    if (hint == 'volta') return LineDirection.inbound;
    if (hint == 'ida') return LineDirection.outbound;
    return snap.arcMeters <= index.turnaroundMeters
        ? LineDirection.outbound
        : LineDirection.inbound;
  }

  /// Picks the closest stop in [legStops] to [referenceLocation], falling back
  /// to the first stop on the leg when [referenceLocation] is `null`.
  BusStop? resolveNearestStopOnLeg(
    List<OrderedLineStop> legStops,
    LatLng? referenceLocation,
  ) {
    if (legStops.isEmpty) return null;
    if (referenceLocation == null) return legStops.first.stop;

    OrderedLineStop best = legStops.first;
    var bestMeters = double.infinity;
    for (final candidate in legStops) {
      final d = _distance.as(
        LengthUnit.Meter,
        referenceLocation,
        candidate.stop.location,
      );
      if (d < bestMeters) {
        bestMeters = d;
        best = candidate;
      }
    }
    return best.stop;
  }

  /// Builds the ordered stop list, positioned live vehicles, directional fleet
  /// counts, and snapped corridor road alerts for [route] in [direction].
  LineLegSnapshot buildSnapshot({
    required BusRoute route,
    required LineDirection direction,
    required List<BusStop> allStops,
    required List<SimulatedBus> fleetBuses,
    List<RoadAlert> cityRoadAlerts = const [],
  }) {
    final index = _etaCalculator.polylineIndexFor(route);
    final routeStops = allStops
        .where((stop) => stopServesRoute(stop, route))
        .toList();

    final orderedStops = _buildOrderedStops(
      route: route,
      index: index,
      direction: direction,
      routeStops: routeStops,
    );

    final routeBuses = fleetBuses
        .where((bus) => bus.route.code == route.code)
        .toList();

    var outboundCount = 0;
    var inboundCount = 0;
    final legBuses = <({SimulatedBus bus, double legMeters})>[];

    for (final bus in routeBuses) {
      final arcMeters = index.totalMeters > 0
          ? _resolveBusArcMeters(index, route, bus)
          : 0.0;
      final busDir = route.isOneWayLoop && index.totalMeters > 0
          ? (arcMeters <= index.turnaroundMeters + 35.0
                ? LineDirection.outbound
                : LineDirection.inbound)
          : (bus.direction >= 0
                ? LineDirection.outbound
                : LineDirection.inbound);

      if (busDir == LineDirection.outbound) {
        outboundCount++;
      } else {
        inboundCount++;
      }

      if (busDir == direction) {
        final double legMeters;
        if (route.isOneWayLoop) {
          legMeters = direction == LineDirection.outbound
              ? arcMeters
              : math.max(0.0, arcMeters - index.turnaroundMeters);
        } else {
          legMeters = direction == LineDirection.outbound
              ? arcMeters
              : math.max(0.0, index.totalMeters - arcMeters);
        }
        legBuses.add((bus: bus, legMeters: legMeters));
      }
    }

    final placements = _placeBusesAlongStops(
      orderedStops: orderedStops,
      legBuses: legBuses,
    );

    final corridorAlerts = _matchCorridorAlerts(
      route: route,
      index: index,
      orderedStops: orderedStops,
      cityRoadAlerts: cityRoadAlerts,
    );

    return LineLegSnapshot(
      direction: direction,
      stops: orderedStops,
      busPlacements: placements,
      outboundBusCount: outboundCount,
      inboundBusCount: inboundCount,
      corridorAlerts: corridorAlerts,
    );
  }

  /// Generates a clear boarding recommendation across [upcoming] vehicles at
  /// the selected stop, balancing wait time against occupancy and bus alerts.
  LineBusRecommendation? recommendBus({
    required List<UpcomingLineBus> upcoming,
    required List<BusAlert> Function(String busNumber) alertsForBus,
  }) {
    if (upcoming.isEmpty) return null;

    final first = upcoming.first;
    final firstAlerts = alertsForBus(first.bus.busNumber);
    final firstScore = _discomfortScore(first, firstAlerts);
    final firstHasBroken = firstAlerts.any(
      (a) => a.type == BusAlertType.broken,
    );
    final firstEtaLabel = first.arrival.minutesFromNow == 0
        ? 'agora'
        : 'em ${first.arrival.minutesFromNow} min';

    if (upcoming.length == 1) {
      if (firstHasBroken) {
        return LineBusRecommendation(
          recommendedIndex: 0,
          headline: 'Atenção: alerta de pane neste ônibus',
          explanation:
              'Ônibus ${first.bus.busNumber} tem relato de pane e é o único veículo próximo no trecho.',
          tone: RecommendationTone.cautionAlert,
        );
      }
      return LineBusRecommendation(
        recommendedIndex: 0,
        headline: 'Embarque no próximo ônibus ($firstEtaLabel)',
        explanation: _describeVehicleState(first, firstAlerts),
        tone: first.bus.occupancy == Occupancy.intense
            ? RecommendationTone.cautionAlert
            : RecommendationTone.goFirst,
      );
    }

    final maxExtraWait =
        (firstHasBroken || first.bus.occupancy == Occupancy.intense)
        ? 15
        : (firstScore >= 2 ? 10 : 0);

    int? bestIndex;
    var bestNetUtility = -999;

    if (maxExtraWait > 0) {
      for (var i = 1; i < upcoming.length; i++) {
        final candidate = upcoming[i];
        final candidateAlerts = alertsForBus(candidate.bus.busNumber);
        final candidateHasBroken = candidateAlerts.any(
          (a) => a.type == BusAlertType.broken,
        );
        if (candidateHasBroken) continue;

        final extraWait = math.max(
          0,
          candidate.arrival.minutesFromNow - first.arrival.minutesFromNow,
        );
        if (extraWait > maxExtraWait) continue;

        final candidateScore = _discomfortScore(candidate, candidateAlerts);
        final improvement = firstScore - candidateScore;
        if (improvement < 2) continue;

        final netUtility = improvement * 3 - (extraWait ~/ 3);
        if (netUtility > bestNetUtility) {
          bestNetUtility = netUtility;
          bestIndex = i;
        }
      }
    }

    if (bestIndex != null) {
      final chosen = upcoming[bestIndex];
      final extraWait = math.max(
        0,
        chosen.arrival.minutesFromNow - first.arrival.minutesFromNow,
      );
      final waitLabel = extraWait == 0
          ? 'mesmo horário'
          : '+$extraWait min de espera';
      final firstIssue = _describeFirstBusIssue(first, firstAlerts);

      return LineBusRecommendation(
        recommendedIndex: bestIndex,
        headline: 'Aguarde o ${bestIndex + 1}º ônibus ($waitLabel)',
        explanation:
            '$firstIssue. O ${bestIndex + 1}º (${chosen.bus.busNumber}) vem com lotação ${chosen.bus.occupancy.label.toLowerCase()} (${chosen.bus.passengers}/${chosen.bus.capacity}).',
        tone: firstHasBroken
            ? RecommendationTone.cautionAlert
            : RecommendationTone.waitBetter,
      );
    }

    if (firstHasBroken) {
      final second = upcoming[1];
      return LineBusRecommendation(
        recommendedIndex: 0,
        headline: 'Atenção ao 1º ônibus (${first.bus.busNumber})',
        explanation:
            'Há relato de pane neste veículo, mas o próximo só passa em ${second.arrival.minutesFromNow} min.',
        tone: RecommendationTone.cautionAlert,
      );
    }

    if (firstScore >= 3) {
      final second = upcoming[1];
      final extraWait = math.max(
        0,
        second.arrival.minutesFromNow - first.arrival.minutesFromNow,
      );
      final reason = extraWait > maxExtraWait
          ? 'mas o próximo só passa em +$extraWait min.'
          : 'e o próximo (${second.bus.busNumber}) também vem ${second.bus.occupancy.label.toLowerCase()}.';
      return LineBusRecommendation(
        recommendedIndex: 0,
        headline: 'Embarque no 1º ônibus ($firstEtaLabel)',
        explanation:
            'Ônibus ${first.bus.busNumber} está ${first.bus.occupancy.quickReportLabel.toLowerCase()} (${first.bus.passengers}/${first.bus.capacity}), $reason',
        tone: RecommendationTone.goFirst,
      );
    }

    return LineBusRecommendation(
      recommendedIndex: 0,
      headline: 'Embarque no 1º ônibus ($firstEtaLabel)',
      explanation: _describeVehicleState(first, firstAlerts),
      tone: RecommendationTone.goFirst,
    );
  }

  List<OrderedLineStop> _buildOrderedStops({
    required BusRoute route,
    required RoutePolylineIndex index,
    required LineDirection direction,
    required List<BusStop> routeStops,
  }) {
    if (routeStops.isEmpty) return const [];

    if (!route.hasPath || index.totalMeters <= 0) {
      final list = direction == LineDirection.outbound
          ? routeStops
          : routeStops.reversed.toList();
      return [
        for (var i = 0; i < list.length; i++)
          OrderedLineStop(
            stop: list[i],
            legMeters: i * 400.0,
            isTerminal: i == 0 || i == list.length - 1,
          ),
      ];
    }

    if (!route.isOneWayLoop) {
      final snapped = <({BusStop stop, double legMeters})>[
        for (final stop in routeStops)
          (
            stop: stop,
            legMeters: direction == LineDirection.outbound
                ? index.snap(stop.location).arcMeters
                : math.max(
                    0.0,
                    index.totalMeters - index.snap(stop.location).arcMeters,
                  ),
          ),
      ]..sort((a, b) => a.legMeters.compareTo(b.legMeters));

      return [
        for (var i = 0; i < snapped.length; i++)
          OrderedLineStop(
            stop: snapped[i].stop,
            legMeters: snapped[i].legMeters,
            isTerminal: i == 0 || i == snapped.length - 1,
          ),
      ];
    }

    // One-way loop route (e.g. Copacabana): partition stops into outbound
    // (`0..turnaroundMeters`) and inbound (`turnaroundMeters..totalMeters`).
    final legEntries = <({BusStop stop, double legMeters})>[];
    final allSnapped = <({BusStop stop, double arcMeters})>[];

    for (final stop in routeStops) {
      final hint = _inferStopSentidoHint(stop);
      final arcMeters = index
          .snap(stop.location, sentido: hint, isOneWayLoop: true)
          .arcMeters;
      allSnapped.add((stop: stop, arcMeters: arcMeters));

      final isTurnaroundShared =
          hint == null && (arcMeters - index.turnaroundMeters).abs() <= 90.0;
      final belongsToOutbound =
          isTurnaroundShared ||
          hint == 'ida' ||
          (hint == null && arcMeters <= index.turnaroundMeters);
      final belongsToInbound =
          isTurnaroundShared ||
          hint == 'volta' ||
          (hint == null && arcMeters > index.turnaroundMeters);

      if (direction == LineDirection.outbound && belongsToOutbound) {
        legEntries.add((stop: stop, legMeters: arcMeters));
      } else if (direction == LineDirection.inbound && belongsToInbound) {
        final legMeters = isTurnaroundShared
            ? 0.0
            : math.max(0.0, arcMeters - index.turnaroundMeters);
        legEntries.add((stop: stop, legMeters: legMeters));
      }
    }

    final effective = legEntries.isNotEmpty
        ? legEntries
        : [
            for (final item in allSnapped)
              (stop: item.stop, legMeters: item.arcMeters),
          ];
    effective.sort((a, b) => a.legMeters.compareTo(b.legMeters));

    return [
      for (var i = 0; i < effective.length; i++)
        OrderedLineStop(
          stop: effective[i].stop,
          legMeters: effective[i].legMeters,
          isTerminal: i == 0 || i == effective.length - 1,
        ),
    ];
  }

  List<ThermometerBusPlacement> _placeBusesAlongStops({
    required List<OrderedLineStop> orderedStops,
    required List<({SimulatedBus bus, double legMeters})> legBuses,
  }) {
    if (orderedStops.isEmpty || legBuses.isEmpty) return const [];

    final placements = <ThermometerBusPlacement>[];
    for (final entry in legBuses) {
      final bus = entry.bus;
      final meters = entry.legMeters;

      if (orderedStops.length == 1) {
        placements.add(
          ThermometerBusPlacement(
            bus: bus,
            stopIndex: 0,
            isAtStop: true,
            segmentProgress: 0.0,
            legMeters: meters,
          ),
        );
        continue;
      }

      var nearestIdx = 0;
      var nearestDist = double.infinity;
      for (var i = 0; i < orderedStops.length; i++) {
        final d = (orderedStops[i].legMeters - meters).abs();
        if (d < nearestDist) {
          nearestDist = d;
          nearestIdx = i;
        }
      }

      if (nearestDist <= 45.0 || (bus.isStopped && nearestDist <= 80.0)) {
        placements.add(
          ThermometerBusPlacement(
            bus: bus,
            stopIndex: nearestIdx,
            isAtStop: true,
            segmentProgress: 0.0,
            legMeters: meters,
          ),
        );
      } else if (meters <= orderedStops.first.legMeters) {
        placements.add(
          ThermometerBusPlacement(
            bus: bus,
            stopIndex: 0,
            isAtStop: true,
            segmentProgress: 0.0,
            legMeters: meters,
          ),
        );
      } else if (meters >= orderedStops.last.legMeters) {
        placements.add(
          ThermometerBusPlacement(
            bus: bus,
            stopIndex: orderedStops.length - 1,
            isAtStop: true,
            segmentProgress: 1.0,
            legMeters: meters,
          ),
        );
      } else {
        var segIndex = 0;
        for (var i = 0; i < orderedStops.length - 1; i++) {
          if (meters >= orderedStops[i].legMeters &&
              meters <= orderedStops[i + 1].legMeters) {
            segIndex = i;
            break;
          }
        }
        final segStart = orderedStops[segIndex].legMeters;
        final segSpan = orderedStops[segIndex + 1].legMeters - segStart;
        final progress = segSpan > 1.0
            ? ((meters - segStart) / segSpan).clamp(0.05, 0.95)
            : 0.5;
        placements.add(
          ThermometerBusPlacement(
            bus: bus,
            stopIndex: segIndex,
            isAtStop: false,
            segmentProgress: progress,
            legMeters: meters,
          ),
        );
      }
    }

    placements.sort((a, b) => a.legMeters.compareTo(b.legMeters));
    return placements;
  }

  List<CorridorRoadAlert> _matchCorridorAlerts({
    required BusRoute route,
    required RoutePolylineIndex index,
    required List<OrderedLineStop> orderedStops,
    required List<RoadAlert> cityRoadAlerts,
  }) {
    if (cityRoadAlerts.isEmpty || !route.hasPath || index.totalMeters <= 0) {
      return const [];
    }

    final matched = <CorridorRoadAlert>[];
    for (final alert in cityRoadAlerts) {
      final snap = index.snap(alert.location);
      if (snap.perpendicularDistanceMeters > corridorAlertThresholdMeters) {
        continue;
      }

      int? nearestStopIdx;
      String? nearestStopName;
      var bestStopMeters = double.infinity;
      for (var i = 0; i < orderedStops.length; i++) {
        final d = _distance.as(
          LengthUnit.Meter,
          alert.location,
          orderedStops[i].stop.location,
        );
        if (d < bestStopMeters) {
          bestStopMeters = d;
          nearestStopIdx = i;
          nearestStopName = orderedStops[i].stop.name;
        }
      }

      matched.add(
        CorridorRoadAlert(
          alert: alert,
          perpendicularMeters: snap.perpendicularDistanceMeters,
          nearestStopIndex: bestStopMeters <= 260.0 ? nearestStopIdx : null,
          nearestStopName: bestStopMeters <= 260.0 ? nearestStopName : null,
        ),
      );
    }

    matched.sort(
      (a, b) => b.alert.confirmations.compareTo(a.alert.confirmations),
    );
    return matched;
  }

  static double _resolveBusArcMeters(
    RoutePolylineIndex index,
    BusRoute route,
    SimulatedBus bus,
  ) {
    final candidateMeters =
        (bus.progress.clamp(0.0, 1.0)) * index.totalMeters;
    if (!route.isOneWayLoop) {
      return candidateMeters;
    }

    final sampled = index.sampleMeters(candidateMeters, wrapLoop: true).position;
    final dLat = (sampled.latitude - bus.position.latitude).abs();
    final dLng = (sampled.longitude - bus.position.longitude).abs();
    if (dLat < 0.00015 && dLng < 0.00015) {
      return candidateMeters;
    }

    return index
        .snap(
          bus.position,
          bearingDegrees: bus.bearingDegrees,
          sentido: bus.direction < 0 ? 'volta' : 'ida',
          isOneWayLoop: true,
        )
        .arcMeters;
  }

  static String? _inferStopSentidoHint(BusStop stop) {
    final text = '${stop.id} ${stop.name} ${stop.subtitle ?? ''}'.toLowerCase();
    if (text.contains('-volta') ||
        text.contains('(volta)') ||
        text.contains('sent. botafogo') ||
        text.contains('sent. penha') ||
        text.contains('sent. norte') ||
        text.contains('sent. aterro') ||
        text.contains('sent. centro') ||
        text.contains('voluntários') ||
        text.contains('voluntarios') ||
        text.contains('n. sra. de copacabana') ||
        text.contains('nossa senhora de copacabana') ||
        text.contains('francisco sá') ||
        text.contains('francisco sa')) {
      return 'volta';
    }
    if (text.contains('-ida') ||
        text.contains('(ida)') ||
        text.contains('sent. copacabana') ||
        text.contains('sent. ipanema') ||
        text.contains('barata ribeiro') ||
        text.contains('raul pompéia') ||
        text.contains('raul pompeia') ||
        text.contains('prudente de morais') ||
        text.contains('rainha elizabeth') ||
        text.contains('são clemente') ||
        text.contains('sao clemente')) {
      return 'ida';
    }
    return null;
  }

  static int _discomfortScore(UpcomingLineBus item, List<BusAlert> alerts) {
    var score = switch (item.bus.occupancy) {
      Occupancy.light => 0,
      Occupancy.moderate => 1,
      Occupancy.full => 3,
      Occupancy.intense => 5,
    };
    for (final alert in alerts) {
      score += switch (alert.type) {
        BusAlertType.broken => 8,
        BusAlertType.noAc || BusAlertType.dirty => 2,
        BusAlertType.delayed || BusAlertType.other => 1,
      };
    }
    return score;
  }

  static String _describeVehicleState(
    UpcomingLineBus item,
    List<BusAlert> alerts,
  ) {
    final base =
        'Ônibus ${item.bus.busNumber} com lotação ${item.bus.occupancy.label.toLowerCase()} (${item.bus.passengers}/${item.bus.capacity} pessoas)';
    if (alerts.isEmpty) {
      return '$base e sem alertas reportados.';
    }
    final labels = alerts
        .take(2)
        .map((a) => a.type.shortLabel.toLowerCase())
        .join(' e ');
    return '$base · alerta de $labels.';
  }

  static String _describeFirstBusIssue(
    UpcomingLineBus first,
    List<BusAlert> alerts,
  ) {
    final hasBroken = alerts.any((a) => a.type == BusAlertType.broken);
    if (hasBroken) {
      return 'O 1º (${first.bus.busNumber}) tem relato de ônibus quebrado';
    }
    final crowdHeavy =
        first.bus.occupancy == Occupancy.full ||
        first.bus.occupancy == Occupancy.intense;
    if (crowdHeavy && alerts.isNotEmpty) {
      return 'O 1º (${first.bus.busNumber}) está ${first.bus.occupancy.quickReportLabel.toLowerCase()} e com alerta de ${alerts.first.type.shortLabel.toLowerCase()}';
    }
    if (crowdHeavy) {
      return 'O 1º (${first.bus.busNumber}) está ${first.bus.occupancy.quickReportLabel.toLowerCase()} (${first.bus.passengers}/${first.bus.capacity})';
    }
    if (alerts.isNotEmpty) {
      return 'O 1º (${first.bus.busNumber}) tem alerta de ${alerts.first.type.shortLabel.toLowerCase()}';
    }
    return 'O 1º (${first.bus.busNumber}) vem com lotação ${first.bus.occupancy.label.toLowerCase()}';
  }
}
