import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';

class SimulatedBusMarker extends StatelessWidget {
  const SimulatedBusMarker({
    super.key,
    required this.bus,
    required this.isHighlighted,
    required this.isDimmed,
    required this.onTap,
    this.isSelected = false,
    this.primaryAlert,
    this.alertCount = 0,
  });

  final SimulatedBus bus;
  final bool isHighlighted;
  final bool isDimmed;
  final VoidCallback onTap;
  final bool isSelected;
  final BusAlert? primaryAlert;
  final int alertCount;

  @override
  Widget build(BuildContext context) {
    final occupancy = bus.occupancy;
    final fullnessColor = occupancy.color;
    final emphasized = isHighlighted || isSelected;
    final busWidth = emphasized ? 26.0 : 22.0;
    final busHeight = emphasized ? 50.0 : 44.0;
    final angleRadians = bus.bearingDegrees * (math.pi / 180.0);
    final alertSemantic = primaryAlert == null
        ? ''
        : ', alerta: ${primaryAlert!.type.label}';

    return Center(
      child: Semantics(
        button: true,
        label:
            '${bus.route.name}, ${bus.passengers} pessoas, lotação ${occupancy.label}${bus.isStopped ? ', parado no ponto' : ''}$alertSemantic',
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: isDimmed ? 0.30 : 1.0,
            child: SizedBox(
              width: 58,
              height: 60,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (isSelected)
                    IgnorePointer(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xfff58a1f).withValues(
                            alpha: 0.18,
                          ),
                          border: Border.all(
                            color: const Color(0xfff58a1f),
                            width: 2.0,
                          ),
                        ),
                      ),
                    ),
                  Transform.rotate(
                    angle: angleRadians,
                    child: CustomPaint(
                      size: Size(busWidth, busHeight),
                      painter: BusDrawingPainter(
                        bodyColor: fullnessColor,
                        routeColor: bus.route.color,
                        isHighlighted: emphasized,
                        isStopped: bus.isStopped,
                      ),
                    ),
                  ),
                  // Upright passenger count directly over the bus roof.
                  IgnorePointer(
                    child: Text(
                      '${bus.passengers}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                        shadows: [
                          Shadow(
                            color: Color(0xCC0F172A),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                          Shadow(
                            color: Color(0x990F172A),
                            blurRadius: 1.5,
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Waze-style floating warning badge when riders reported an issue on this bus.
                  if (primaryAlert != null)
                    Positioned(
                      top: -1,
                      right: 1,
                      child: IgnorePointer(
                        child: Container(
                          key: ValueKey('bus_alert_badge_${bus.id}'),
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: primaryAlert!.type.color,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.6),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x400F172A),
                                blurRadius: 4,
                                offset: Offset(0, 1.5),
                              ),
                            ],
                          ),
                          child: Icon(
                            primaryAlert!.type.icon,
                            color: Colors.white,
                            size: 11.5,
                          ),
                        ),
                      ),
                    ),
                  // Tiny route-code tag tucked below the bus.
                  Positioned(
                    bottom: 0,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: bus.route.color,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: Colors.white,
                            width: 1.1,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x330F172A),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          bus.route.code,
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
      ),
    );
  }
}

/// Top-down vector drawing of a city bus pointing north (0°), colored by
/// passenger fullness with windshield, side mirrors, windows, roof details,
/// headlights, and taillights.
class BusDrawingPainter extends CustomPainter {
  const BusDrawingPainter({
    required this.bodyColor,
    required this.routeColor,
    required this.isHighlighted,
    required this.isStopped,
  });

  final Color bodyColor;
  final Color routeColor;
  final bool isHighlighted;
  final bool isStopped;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.08, h * 0.03, w * 0.84, h * 0.94),
      topLeft: Radius.circular(w * 0.28),
      topRight: Radius.circular(w * 0.28),
      bottomLeft: Radius.circular(w * 0.18),
      bottomRight: Radius.circular(w * 0.18),
    );

    // 1. Soft ground drop shadow.
    final shadowPaint = Paint()
      ..color = isHighlighted
          ? bodyColor.withValues(alpha: 0.45)
          : const Color(0x450F172A)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        isHighlighted ? 3.5 : 2.2,
      );
    canvas.drawRRect(bodyRect.shift(const Offset(0, 2.0)), shadowPaint);

    // 2. Side wing mirrors near the front windshield.
    final mirrorPaint = Paint()..color = const Color(0xFF1E293B);
    final leftMirror = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, h * 0.13, w * 0.11, h * 0.065),
      const Radius.circular(1.5),
    );
    final rightMirror = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.89, h * 0.13, w * 0.11, h * 0.065),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(leftMirror, mirrorPaint);
    canvas.drawRRect(rightMirror, mirrorPaint);

    // 3. White map-contrast halo outline.
    final outlinePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = isHighlighted ? 2.6 : 1.9;
    canvas.drawRRect(bodyRect, outlinePaint);

    // 4. Fullness-colored bus chassis with subtle 3D shading.
    final darkerEdge = Color.lerp(bodyColor, Colors.black, 0.22)!;
    final lighterRoof = Color.lerp(bodyColor, Colors.white, 0.18)!;
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [darkerEdge, bodyColor, lighterRoof, bodyColor, darkerEdge],
        stops: const [0.0, 0.20, 0.50, 0.80, 1.0],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);

    // 5. Recessed roof deck and subtle roof A/C pod.
    final roofRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.20, h * 0.24, w * 0.60, h * 0.59),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(
      roofRect,
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );
    final acPodRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.27, h * 0.63, w * 0.46, h * 0.14),
      Radius.circular(w * 0.08),
    );
    canvas.drawRRect(
      acPodRect,
      Paint()..color = Colors.black.withValues(alpha: 0.14),
    );

    // 6. Subtle side windows along left and right flanks.
    final glassPaint = Paint()..color = const Color(0xFF0F172A);
    final leftWindow = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.25, w * 0.065, h * 0.56),
      const Radius.circular(1.5),
    );
    final rightWindow = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.835, h * 0.25, w * 0.065, h * 0.56),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(leftWindow, glassPaint);
    canvas.drawRRect(rightWindow, glassPaint);

    // 7. Panoramic curved front windshield + glass reflection.
    final windshieldPath = Path()
      ..moveTo(w * 0.17, h * 0.20)
      ..quadraticBezierTo(w * 0.50, h * 0.15, w * 0.83, h * 0.20)
      ..lineTo(w * 0.79, h * 0.085)
      ..quadraticBezierTo(w * 0.50, h * 0.045, w * 0.21, h * 0.085)
      ..close();
    canvas.drawPath(windshieldPath, glassPaint);

    final sheenPath = Path()
      ..moveTo(w * 0.26, h * 0.16)
      ..lineTo(w * 0.45, h * 0.085)
      ..lineTo(w * 0.56, h * 0.085)
      ..lineTo(w * 0.37, h * 0.16)
      ..close();
    canvas.drawPath(
      sheenPath,
      Paint()..color = const Color(0x40BAE6FD),
    );

    // 8. Rear window.
    final rearWindow = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.865, w * 0.56, h * 0.055),
      const Radius.circular(2.0),
    );
    canvas.drawRRect(rearWindow, glassPaint);

    // 9. Front headlights.
    final headlightPaint = Paint()..color = const Color(0xFFFEF08A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, h * 0.032, w * 0.16, h * 0.028),
        const Radius.circular(1.5),
      ),
      headlightPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.032, w * 0.16, h * 0.028),
        const Radius.circular(1.5),
      ),
      headlightPaint,
    );

    // 10. Rear taillights (brighter brake glow when stopped at a stop).
    final taillightPaint = Paint()
      ..color = isStopped
          ? const Color(0xFFFF3B30)
          : const Color(0xCCFCA5A5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, h * 0.94, w * 0.16, h * 0.026),
        const Radius.circular(1.2),
      ),
      taillightPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.94, w * 0.16, h * 0.026),
        const Radius.circular(1.2),
      ),
      taillightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant BusDrawingPainter oldDelegate) =>
      oldDelegate.bodyColor != bodyColor ||
      oldDelegate.routeColor != routeColor ||
      oldDelegate.isHighlighted != isHighlighted ||
      oldDelegate.isStopped != isStopped;
}
