import 'package:flutter/material.dart';

import '../models/bus_route.dart';

class ArrivalTimeline extends StatelessWidget {
  const ArrivalTimeline({
    super.key,
    required this.arrivals,
    required this.arrivalTimes,
    required this.deadline,
  });

  final List<BusArrival> arrivals;
  final List<DateTime> arrivalTimes;
  final DateTime? deadline;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 92,
    child: CustomPaint(
      painter: _TimelinePainter(
        arrivals: arrivals,
        arrivalTimes: arrivalTimes,
        deadline: deadline,
        textColor: Theme.of(context).colorScheme.onSurface,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.arrivals,
    required this.arrivalTimes,
    required this.deadline,
    required this.textColor,
  });
  final List<BusArrival> arrivals;
  final List<DateTime> arrivalTimes;
  final DateTime? deadline;
  final Color textColor;

  String _time(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  void paint(Canvas canvas, Size size) {
    final allTimes = [...arrivalTimes, if (deadline != null) deadline!];
    final first = allTimes
        .reduce((a, b) => a.isBefore(b) ? a : b)
        .subtract(const Duration(minutes: 8));
    final last = allTimes
        .reduce((a, b) => a.isAfter(b) ? a : b)
        .add(const Duration(minutes: 8));
    final range = last.difference(first).inMilliseconds.toDouble();
    double x(DateTime time) =>
        14 +
        (time.difference(first).inMilliseconds / range) * (size.width - 28);
    final linePaint = Paint()
      ..color = textColor.withValues(alpha: .25)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(14, 48), Offset(size.width - 14, 48), linePaint);

    if (deadline != null) {
      final deadlineX = x(deadline!);
      final deadlinePaint = Paint()
        ..color = const Color(0xfff58a1f)
        ..strokeWidth = 2;
      for (var y = 14; y < 82; y += 7)
        canvas.drawLine(
          Offset(deadlineX, y.toDouble()),
          Offset(deadlineX, y + 3),
          deadlinePaint,
        );
      _text(
        canvas,
        'limite ${_time(deadline!)}',
        Offset(deadlineX, 0),
        10,
        textColor,
        alignCenter: true,
      );
    }

    for (var i = 0; i < arrivals.length; i++) {
      final center = Offset(x(arrivalTimes[i]), 48);
      final circlePaint = Paint()..color = arrivals[i].occupancy.color;
      canvas.drawCircle(center, 13, circlePaint);
      _text(
        canvas,
        '${i + 1}',
        Offset(center.dx, 41),
        12,
        Colors.white,
        alignCenter: true,
        weight: FontWeight.bold,
      );
      _text(
        canvas,
        _time(arrivalTimes[i]),
        Offset(center.dx, 68),
        10,
        textColor,
        alignCenter: true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset offset,
    double size,
    Color color, {
    bool alignCenter = false,
    FontWeight weight = FontWeight.normal,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
      textAlign: alignCenter ? TextAlign.center : TextAlign.left,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        alignCenter ? offset.dx - painter.width / 2 : offset.dx,
        offset.dy,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter oldDelegate) =>
      oldDelegate.arrivalTimes != arrivalTimes ||
      oldDelegate.deadline != deadline;
}
