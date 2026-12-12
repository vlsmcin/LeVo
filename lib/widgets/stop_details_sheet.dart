import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';
import '../models/community_alert.dart';

class StopDetailsSheet extends StatelessWidget {
  const StopDetailsSheet({
    super.key,
    required this.stop,
    required this.activeRouteFilter,
    required this.updatedAt,
    required this.distanceLabel,
    required this.onRefresh,
    required this.onClose,
    required this.onOpenBusDetails,
    required this.onOpenLineArrivals,
    this.calculatedArrivals,
    this.isLiveGps = false,
    this.busAlertsForNumber,
  });

  final BusStop stop;
  final BusRoute? activeRouteFilter;
  final DateTime updatedAt;
  final String distanceLabel;
  final VoidCallback onRefresh;
  final VoidCallback onClose;
  final void Function(BusStop stop, StopBusArrival busArrival) onOpenBusDetails;
  final void Function(BusStop stop, BusRoute route) onOpenLineArrivals;
  final List<StopBusArrival>? calculatedArrivals;
  final bool isLiveGps;
  final List<BusAlert> Function(String busNumber)? busAlertsForNumber;

  @override
  Widget build(BuildContext context) {
    final displayedBuses =
        (calculatedArrivals != null && calculatedArrivals!.isNotEmpty)
        ? calculatedArrivals!
        : stop.nextBuses;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.50;
    return Material(
      color: Colors.white,
      elevation: 14,
      shadowColor: const Color(0x400f2948),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(top: BorderSide(color: Color(0xffeadfce))),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xffd6c8b6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xff162f52),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.directions_bus_filled_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stop.name,
                                  style: const TextStyle(
                                    color: Color(0xff162f52),
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    if (stop.subtitle != null) stop.subtitle!,
                                    distanceLabel,
                                  ].join(' · '),
                                  style: const TextStyle(
                                    color: Color(0xff5b6b80),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: const Key('refresh_stop_sheet_button'),
                            onPressed: onRefresh,
                            icon: const Icon(
                              Icons.refresh_rounded,
                              color: Color(0xff49627e),
                              size: 20,
                            ),
                            tooltip: 'Atualizar chegadas',
                          ),
                          IconButton(
                            key: const Key('close_stop_sheet_button'),
                            onPressed: onClose,
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xff49627e),
                            ),
                            tooltip: 'Fechar parada',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text(
                            'Próximos ônibus nesta parada',
                            style: TextStyle(
                              color: Color(0xff162f52),
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            isLiveGps
                                ? 'ETA por GPS · vel. média'
                                : 'ETA por vel. média',
                            style: const TextStyle(
                              color: Color(0xff6b7c93),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xffeadfce)),
                Flexible(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    shrinkWrap: true,
                    itemCount: displayedBuses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final bus = displayedBuses[index];
                      final isHighlighted =
                          activeRouteFilter != null &&
                          bus.route.name == activeRouteFilter!.name &&
                          bus.route.origin == activeRouteFilter!.origin;
                      final busAlerts =
                          busAlertsForNumber?.call(bus.arrival.busNumber) ??
                          const <BusAlert>[];
                      return _StopBusCard(
                        bus: bus,
                        alerts: busAlerts,
                        updatedAt: updatedAt,
                        isHighlighted: isHighlighted,
                        onTapBus: () => onOpenBusDetails(stop, bus),
                        onTapLine: () => onOpenLineArrivals(stop, bus.route),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StopBusCard extends StatelessWidget {
  const _StopBusCard({
    required this.bus,
    required this.alerts,
    required this.updatedAt,
    required this.isHighlighted,
    required this.onTapBus,
    required this.onTapLine,
  });

  final StopBusArrival bus;
  final List<BusAlert> alerts;
  final DateTime updatedAt;
  final bool isHighlighted;
  final VoidCallback onTapBus;
  final VoidCallback onTapLine;

  @override
  Widget build(BuildContext context) {
    final arrival = bus.arrival;
    final occupancy = arrival.occupancy;
    final etaTime = updatedAt.add(Duration(minutes: arrival.minutesFromNow));
    final etaClock =
        '${etaTime.hour.toString().padLeft(2, '0')}:${etaTime.minute.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: onTapBus,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isHighlighted ? const Color(0xfffff7ed) : const Color(0xfffbf7f0),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isHighlighted
                ? const Color(0xfff58a1f)
                : const Color(0xffeadfce),
            width: isHighlighted ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: bus.route.color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    bus.route.code,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bus.route.name,
                        style: const TextStyle(
                          color: Color(0xff162f52),
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        bus.route.routeSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xff5b6b80),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      arrival.minutesFromNow == 0
                          ? 'agora'
                          : 'em ${arrival.minutesFromNow} min',
                      style: TextStyle(
                        color: arrival.minutesFromNow == 0
                            ? const Color(0xff059669)
                            : const Color(0xff162f52),
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      etaClock,
                      style: const TextStyle(
                        color: Color(0xff5b6b80),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.people_alt_rounded, size: 16, color: occupancy.color),
                const SizedBox(width: 6),
                Text(
                  '${arrival.passengers}/${arrival.capacity} pessoas',
                  style: TextStyle(
                    color: occupancy.color,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: occupancy.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    occupancy.label,
                    style: TextStyle(
                      color: occupancy.color,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: bus.occupancyRatio,
                minHeight: 7,
                backgroundColor: const Color(0xffeadfce),
                color: occupancy.color,
              ),
            ),
            if (alerts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final alert in alerts)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: alert.type.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: alert.type.color.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            alert.type.icon,
                            size: 12.5,
                            color: alert.type.color,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            alert.confirmations > 1
                                ? '${alert.type.shortLabel} (${alert.confirmations})'
                                : alert.type.shortLabel,
                            style: TextStyle(
                              color: alert.type.color,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${arrival.busName} · ${arrival.busNumber}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xff5b6b80),
                      fontSize: 11,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onTapLine,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xfff58a1f),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Ver linha',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(Icons.arrow_forward_rounded, size: 14),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
