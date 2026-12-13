import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/community_alert.dart';
import '../services/arrival_eta_calculator.dart';

class BusCard extends StatelessWidget {
  const BusCard({
    super.key,
    required this.order,
    required this.upcomingBus,
    required this.referenceTime,
    required this.isRecommended,
    required this.alerts,
    required this.onTap,
    this.onFocusOnMap,
  });

  final int order;
  final UpcomingLineBus upcomingBus;
  final DateTime referenceTime;
  final bool isRecommended;
  final List<BusAlert> alerts;
  final VoidCallback onTap;
  final VoidCallback? onFocusOnMap;

  @override
  Widget build(BuildContext context) {
    final bus = upcomingBus.bus;
    final arrival = upcomingBus.arrival;
    final occupancy = bus.occupancy;
    final etaDateTime = referenceTime.add(
      Duration(minutes: arrival.minutesFromNow),
    );
    final etaClock =
        '${etaDateTime.hour.toString().padLeft(2, '0')}:${etaDateTime.minute.toString().padLeft(2, '0')}';
    final etaLabel = arrival.minutesFromNow == 0
        ? 'agora'
        : 'em ${arrival.minutesFromNow} min';

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: isRecommended ? const Color(0xfffff7ed) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: isRecommended
                ? const Color(0xfff58a1f)
                : const Color(0xffeadfce),
            width: isRecommended ? 1.8 : 1.0,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isRecommended
                            ? const Color(0xfff58a1f)
                            : const Color(0xff162f52),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '$orderº',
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
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Ônibus ${bus.busNumber}',
                                style: const TextStyle(
                                  color: Color(0xff162f52),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: bus.isStopped
                                      ? const Color(0xfffef3c7)
                                      : const Color(0xffdcfce7),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  bus.isStopped ? 'No ponto' : 'Em trânsito',
                                  style: TextStyle(
                                    color: bus.isStopped
                                        ? const Color(0xffb45309)
                                        : const Color(0xff059669),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (isRecommended)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xfff58a1f),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: const Text(
                                    'Melhor escolha',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bus.busName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xff5b6b80),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          etaLabel,
                          style: TextStyle(
                            color: arrival.minutesFromNow == 0
                                ? const Color(0xff059669)
                                : const Color(0xff162f52),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'às $etaClock',
                          style: const TextStyle(
                            color: Color(0xff5b6b80),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Icon(
                      Icons.people_alt_rounded,
                      size: 16,
                      color: occupancy.color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${bus.passengers}/${bus.capacity} pessoas',
                      style: TextStyle(
                        color: occupancy.color,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 8),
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
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        occupancy.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xff5b6b80),
                          fontSize: 11.5,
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
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final alert in alerts)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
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
                                size: 13,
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
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        arrival.updated,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xff6b7c93),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (onFocusOnMap != null)
                      TextButton.icon(
                        key: ValueKey('bus_card_map_button_${bus.id}'),
                        onPressed: onFocusOnMap,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xff162f52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.my_location_rounded, size: 14),
                        label: const Text(
                          'Ver no mapa',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Color(0xff6b7c93),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
