import 'package:flutter/material.dart';

import '../models/bus_route.dart';

class BusCard extends StatelessWidget {
  const BusCard({
    super.key,
    required this.order,
    required this.route,
    required this.arrival,
    required this.arrivalTime,
    required this.isBest,
    required this.missesDeadline,
    required this.onTap,
  });

  final int order;
  final BusRoute route;
  final BusArrival arrival;
  final DateTime arrivalTime;
  final bool isBest;
  final bool missesDeadline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final arrivalLabel =
        '${arrivalTime.hour.toString().padLeft(2, '0')}:${arrivalTime.minute.toString().padLeft(2, '0')}';
    final nowLabel = arrival.minutesFromNow == 0
        ? 'agora'
        : 'em ${arrival.minutesFromNow} min';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: EdgeInsets.all(isBest ? 13 : 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: isBest ? const Color(0xfff58a1f) : const Color(0xffeadfce),
            width: isBest ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$orderº ônibus',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${route.name}, passa na sua parada $nowLabel',
                        style: const TextStyle(
                          color: Color(0xff5b6b80),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isBest)
                  const _Badge(
                    label: 'Melhor escolha',
                    color: Color(0xfff58a1f),
                  ),
                if (!isBest && missesDeadline)
                  const _Badge(
                    label: 'Passa do seu horário',
                    color: Color(0xfffee2e2),
                    textColor: Color(0xff991b1b),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Signal(occupancy: arrival.occupancy),
                const SizedBox(width: 12),
                Text(
                  arrival.occupancy.label,
                  style: TextStyle(
                    color: arrival.occupancy.color,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    arrival.occupancy.description,
                    style: const TextStyle(
                      color: Color(0xff5b6b80),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    'Chega em ${route.destination} às',
                    style: const TextStyle(
                      color: Color(0xff5b6b80),
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  arrivalLabel,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Lotação atualizada ${arrival.updated}',
              style: const TextStyle(color: Color(0xff5b6b80), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, this.textColor});
  final String label;
  final Color color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: textColor ?? const Color(0xff04293d),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Signal extends StatelessWidget {
  const _Signal({required this.occupancy});
  final Occupancy occupancy;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: List.generate(
      4,
      (index) => Container(
        width: 10,
        height: 10 + index * 8,
        margin: const EdgeInsets.only(right: 4),
        decoration: BoxDecoration(
          color: index <= occupancy.index
              ? occupancy.color
              : const Color(0xffdde4ee),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    ),
  );
}
