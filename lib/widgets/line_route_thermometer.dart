import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';
import '../services/line_hub_calculator.dart';

/// Vertical metro-style route thermometer displaying all ordered stops on the
/// active [LineDirection] leg along with live positioned vehicles, transfer
/// badges, and nearby corridor road alerts.
class LineRouteThermometer extends StatelessWidget {
  const LineRouteThermometer({
    super.key,
    required this.route,
    required this.snapshot,
    required this.selectedStopId,
    required this.selectedStopSoonestEtaLabel,
    required this.alertsForBus,
    required this.onSelectStop,
    required this.onFocusStopOnMap,
    required this.onSelectBus,
    required this.onFocusBusOnMap,
    this.distanceLabelForStop,
  });

  final BusRoute route;
  final LineLegSnapshot snapshot;
  final String? selectedStopId;
  final String? selectedStopSoonestEtaLabel;
  final List<BusAlert> Function(String busNumber) alertsForBus;
  final ValueChanged<BusStop> onSelectStop;
  final ValueChanged<BusStop> onFocusStopOnMap;
  final ValueChanged<SimulatedBus> onSelectBus;
  final ValueChanged<SimulatedBus> onFocusBusOnMap;
  final String? Function(BusStop stop)? distanceLabelForStop;

  @override
  Widget build(BuildContext context) {
    final stops = snapshot.stops;
    if (stops.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Nenhuma parada cadastrada para este sentido.',
          style: TextStyle(color: Color(0xff5b6b80), fontSize: 13),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < stops.length; i++) ...[
          _ThermometerStopSection(
            route: route,
            orderedStop: stops[i],
            index: i,
            totalStops: stops.length,
            isSelected: stops[i].stop.id == selectedStopId,
            soonestEtaLabel: stops[i].stop.id == selectedStopId
                ? selectedStopSoonestEtaLabel
                : null,
            distanceLabel: distanceLabelForStop?.call(stops[i].stop),
            busesAtStop: snapshot.busesAtStop(i),
            hasTrailingBuses: snapshot.busesAfterStop(i).isNotEmpty,
            nearbyRoadAlerts: snapshot.alertsNearStop(i),
            alertsForBus: alertsForBus,
            onSelectStop: () => onSelectStop(stops[i].stop),
            onFocusStopOnMap: () => onFocusStopOnMap(stops[i].stop),
            onSelectBus: onSelectBus,
            onFocusBusOnMap: onFocusBusOnMap,
          ),
          if (i < stops.length - 1 &&
              snapshot.busesAfterStop(i).isNotEmpty)
            _ThermometerInTransitSection(
              routeColor: route.color,
              placements: snapshot.busesAfterStop(i),
              nextStopName: stops[i + 1].stop.name,
              alertsForBus: alertsForBus,
              onSelectBus: onSelectBus,
              onFocusBusOnMap: onFocusBusOnMap,
            ),
        ],
      ],
    );
  }
}

class _ThermometerStopSection extends StatelessWidget {
  const _ThermometerStopSection({
    required this.route,
    required this.orderedStop,
    required this.index,
    required this.totalStops,
    required this.isSelected,
    required this.soonestEtaLabel,
    required this.distanceLabel,
    required this.busesAtStop,
    required this.hasTrailingBuses,
    required this.nearbyRoadAlerts,
    required this.alertsForBus,
    required this.onSelectStop,
    required this.onFocusStopOnMap,
    required this.onSelectBus,
    required this.onFocusBusOnMap,
  });

  static const double _railCenterX = 16.0;
  static const double _railWidth = 4.5;
  static const double _nodeCenterY = 20.0;

  final BusRoute route;
  final OrderedLineStop orderedStop;
  final int index;
  final int totalStops;
  final bool isSelected;
  final String? soonestEtaLabel;
  final String? distanceLabel;
  final List<ThermometerBusPlacement> busesAtStop;
  final bool hasTrailingBuses;
  final List<CorridorRoadAlert> nearbyRoadAlerts;
  final List<BusAlert> Function(String busNumber) alertsForBus;
  final VoidCallback onSelectStop;
  final VoidCallback onFocusStopOnMap;
  final ValueChanged<SimulatedBus> onSelectBus;
  final ValueChanged<SimulatedBus> onFocusBusOnMap;

  @override
  Widget build(BuildContext context) {
    final stop = orderedStop.stop;
    final isFirst = index == 0;
    final isLast = index == totalStops - 1;
    final transfers = orderedStop.transferCodesFor(route.code);
    final continuesBelow = !isLast || busesAtStop.isNotEmpty || hasTrailingBuses;

    return Stack(
      children: [
        if (!isFirst)
          Positioned(
            left: _railCenterX - _railWidth / 2,
            top: 0,
            height: _nodeCenterY,
            width: _railWidth,
            child: ColoredBox(color: route.color),
          ),
        if (continuesBelow)
          Positioned(
            left: _railCenterX - _railWidth / 2,
            top: _nodeCenterY,
            bottom: 0,
            width: _railWidth,
            child: ColoredBox(color: route.color),
          ),
        Positioned(
          left: 0,
          top: _nodeCenterY - 12,
          width: _railCenterX * 2,
          height: 24,
          child: Center(
            child: _StopNodeDot(
              routeColor: route.color,
              isSelected: isSelected,
              isTerminal: orderedStop.isTerminal,
              isTransfer: transfers.isNotEmpty,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 38),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Material(
                  color: isSelected
                      ? const Color(0xfffff7ed)
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: isSelected
                        ? const BorderSide(
                            color: Color(0xfff58a1f),
                            width: 1.6,
                          )
                        : BorderSide.none,
                  ),
                  child: InkWell(
                    key: ValueKey('thermometer_stop_${stop.id}'),
                    onTap: onSelectStop,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isSelected ? 11 : 6,
                        vertical: isSelected ? 9 : 7,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      stop.name,
                                      style: TextStyle(
                                        color: const Color(0xff162f52),
                                        fontSize: isSelected ||
                                                orderedStop.isTerminal
                                            ? 14
                                            : 13.5,
                                        fontWeight: isSelected ||
                                                orderedStop.isTerminal
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                      ),
                                    ),
                                    if (isSelected)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xfff58a1f),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: const Text(
                                          'Sua parada',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    if (isSelected && soonestEtaLabel != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xff162f52),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          soonestEtaLabel!,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    if (!isSelected && orderedStop.isTerminal)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: route.color.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          isFirst ? 'Início' : 'Terminal',
                                          style: TextStyle(
                                            color: route.color,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (stop.subtitle != null ||
                                    (isSelected && distanceLabel != null)) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if (stop.subtitle != null) stop.subtitle!,
                                      if (isSelected && distanceLabel != null)
                                        distanceLabel!,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xff5b6b80),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                                if (transfers.isNotEmpty ||
                                    nearbyRoadAlerts.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 4,
                                    children: [
                                      for (final code in transfers)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xfff1f5f9),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: const Color(0xffcbd5e1),
                                            ),
                                          ),
                                          child: Text(
                                            'Integração $code',
                                            style: const TextStyle(
                                              color: Color(0xff334155),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      for (final hazard in nearbyRoadAlerts)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: hazard.alert.type.color
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: hazard.alert.type.color
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                hazard.alert.type.icon,
                                                size: 11,
                                                color: hazard.alert.type.color,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                hazard.alert.type.shortLabel,
                                                style: TextStyle(
                                                  color:
                                                      hazard.alert.type.color,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (isSelected)
                            IconButton(
                              key: ValueKey('focus_stop_on_map_${stop.id}'),
                              onPressed: onFocusStopOnMap,
                              icon: const Icon(
                                Icons.map_outlined,
                                size: 18,
                                color: Color(0xff162f52),
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              tooltip: 'Ver parada no mapa',
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              for (final placement in busesAtStop)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _ThermometerBusPill(
                    bus: placement.bus,
                    statusText: placement.bus.isStopped
                        ? 'Parado neste ponto'
                        : 'Passando neste ponto',
                    alerts: alertsForBus(placement.bus.busNumber),
                    onTap: () => onSelectBus(placement.bus),
                    onFocusOnMap: () => onFocusBusOnMap(placement.bus),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThermometerInTransitSection extends StatelessWidget {
  const _ThermometerInTransitSection({
    required this.routeColor,
    required this.placements,
    required this.nextStopName,
    required this.alertsForBus,
    required this.onSelectBus,
    required this.onFocusBusOnMap,
  });

  static const double _railCenterX = 16.0;
  static const double _railWidth = 4.5;

  final Color routeColor;
  final List<ThermometerBusPlacement> placements;
  final String nextStopName;
  final List<BusAlert> Function(String busNumber) alertsForBus;
  final ValueChanged<SimulatedBus> onSelectBus;
  final ValueChanged<SimulatedBus> onFocusBusOnMap;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: _railCenterX - _railWidth / 2,
        top: 0,
        bottom: 0,
        width: _railWidth,
        child: ColoredBox(color: routeColor),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final placement in placements)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  SizedBox(
                    width: _railCenterX * 2,
                    child: Center(
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: placement.bus.occupancy.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x330f2948),
                              blurRadius: 4,
                              offset: Offset(0, 1.5),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 38),
                    child: _ThermometerBusPill(
                      bus: placement.bus,
                      statusText: 'Em trânsito → $nextStopName',
                      alerts: alertsForBus(placement.bus.busNumber),
                      onTap: () => onSelectBus(placement.bus),
                      onFocusOnMap: () => onFocusBusOnMap(placement.bus),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

class _StopNodeDot extends StatelessWidget {
  const _StopNodeDot({
    required this.routeColor,
    required this.isSelected,
    required this.isTerminal,
    required this.isTransfer,
  });

  final Color routeColor;
  final bool isSelected;
  final bool isTerminal;
  final bool isTransfer;

  @override
  Widget build(BuildContext context) {
    if (isSelected) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: const Color(0xfff58a1f),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x330f2948),
              blurRadius: 4,
              offset: Offset(0, 1.5),
            ),
          ],
        ),
        child: const Icon(
          Icons.location_on_rounded,
          color: Colors.white,
          size: 13,
        ),
      );
    }

    final size = isTerminal ? 18.0 : (isTransfer ? 15.0 : 12.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isTerminal ? routeColor : Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: isTerminal ? Colors.white : routeColor,
          width: isTerminal ? 2.5 : 2.8,
        ),
        boxShadow: isTerminal
            ? const [
                BoxShadow(
                  color: Color(0x280f2948),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: isTransfer && !isTerminal
          ? Center(
              child: Container(
                width: 4.5,
                height: 4.5,
                decoration: BoxDecoration(
                  color: routeColor,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}

class _ThermometerBusPill extends StatelessWidget {
  const _ThermometerBusPill({
    required this.bus,
    required this.statusText,
    required this.alerts,
    required this.onTap,
    required this.onFocusOnMap,
  });

  final SimulatedBus bus;
  final String statusText;
  final List<BusAlert> alerts;
  final VoidCallback onTap;
  final VoidCallback onFocusOnMap;

  @override
  Widget build(BuildContext context) {
    final occupancy = bus.occupancy;
    final primaryAlert = alerts.isEmpty ? null : alerts.first;

    return Material(
      color: const Color(0xfffbf7f0),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(
          color: occupancy.color.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: InkWell(
        key: ValueKey('thermometer_bus_${bus.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: occupancy.color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.directions_bus_filled_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Ônibus ${bus.busNumber}',
                          style: const TextStyle(
                            color: Color(0xff162f52),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: occupancy.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${bus.passengers}/${bus.capacity} · ${occupancy.label}',
                            style: TextStyle(
                              color: occupancy.color,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (primaryAlert != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: primaryAlert.type.color.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  primaryAlert.type.icon,
                                  size: 11,
                                  color: primaryAlert.type.color,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  alerts.length > 1
                                      ? '${primaryAlert.type.shortLabel} +${alerts.length - 1}'
                                      : primaryAlert.type.shortLabel,
                                  style: TextStyle(
                                    color: primaryAlert.type.color,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff5b6b80),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('thermometer_focus_bus_${bus.id}'),
                onPressed: onFocusOnMap,
                icon: const Icon(
                  Icons.my_location_rounded,
                  size: 16,
                  color: Color(0xff162f52),
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                tooltip: 'Ver ônibus no mapa',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
