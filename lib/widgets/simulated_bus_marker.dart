import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/simulated_bus.dart';

class SimulatedBusMarker extends StatelessWidget {
  const SimulatedBusMarker({
    super.key,
    required this.bus,
    required this.isHighlighted,
    required this.isDimmed,
    required this.onTap,
  });

  final SimulatedBus bus;
  final bool isHighlighted;
  final bool isDimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final occupancy = bus.occupancy;
    final fullnessColor = occupancy.color;

    return Center(
      child: Semantics(
        button: true,
        label:
            '${bus.route.name}, ${bus.passengers} pessoas, lotação ${occupancy.label}${bus.isStopped ? ', parado no ponto' : ''}',
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: isDimmed ? 0.30 : 1.0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: EdgeInsets.fromLTRB(
                isHighlighted ? 5 : 4,
                isHighlighted ? 4 : 3,
                isHighlighted ? 6 : 5,
                isHighlighted ? 4 : 3,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: fullnessColor,
                  width: isHighlighted ? 2.4 : 1.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isHighlighted
                        ? fullnessColor.withValues(alpha: 0.42)
                        : const Color(0x330f2948),
                    blurRadius: isHighlighted ? 10 : 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: fullnessColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.directions_bus_filled_rounded,
                        color: fullnessColor,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${bus.passengers}',
                      style: TextStyle(
                        color: fullnessColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: bus.route.color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        bus.route.code,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
