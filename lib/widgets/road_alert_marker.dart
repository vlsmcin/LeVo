import 'package:flutter/material.dart';

import '../models/community_alert.dart';

/// Waze-inspired map pin representing a user-reported road hazard or warning.
class RoadAlertMarker extends StatelessWidget {
  const RoadAlertMarker({
    super.key,
    required this.alert,
    required this.isSelected,
    required this.onTap,
  });

  final RoadAlert alert;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeSize = isSelected ? 40.0 : 34.0;
    final color = alert.type.color;

    return Center(
      child: Semantics(
        button: true,
        label:
            'Alerta na via: ${alert.type.label}, ${alert.streetLabel}, ${alert.confirmations} confirmações',
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 50,
            height: 52,
            child: Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                // Pointer tail anchored at the bottom of the bubble.
                Positioned(
                  top: badgeSize - 5,
                  child: CustomPaint(
                    size: const Size(12, 8),
                    painter: _PinTailPainter(
                      fillColor: Colors.white,
                      innerColor: color,
                    ),
                  ),
                ),
                // Main circular Waze-style bubble.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xff162f52)
                          : Colors.white,
                      width: isSelected ? 3.0 : 2.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isSelected
                            ? color.withValues(alpha: 0.48)
                            : const Color(0x400f2948),
                        blurRadius: isSelected ? 9 : 6,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    alert.type.icon,
                    color: Colors.white,
                    size: isSelected ? 20 : 17,
                  ),
                ),
                // Confirmation counter pill in the top-right corner.
                if (alert.confirmations > 1 || alert.isMine)
                  Positioned(
                    top: -2,
                    right: 1,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xff162f52),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: Colors.white, width: 1.3),
                        ),
                        child: Text(
                          alert.confirmations > 1
                              ? '+${alert.confirmations}'
                              : '★',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                          ),
                        ),
                      ),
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

class _PinTailPainter extends CustomPainter {
  const _PinTailPainter({required this.fillColor, required this.innerColor});

  final Color fillColor;
  final Color innerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(outer, Paint()..color = fillColor);

    final inner = Path()
      ..moveTo(2.2, 0)
      ..lineTo(size.width / 2, size.height - 2.4)
      ..lineTo(size.width - 2.2, 0)
      ..close();
    canvas.drawPath(inner, Paint()..color = innerColor);
  }

  @override
  bool shouldRepaint(covariant _PinTailPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.innerColor != innerColor;
}
