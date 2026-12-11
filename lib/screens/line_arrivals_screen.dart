import 'package:flutter/material.dart';

import '../data/mock_bus_repository.dart';
import '../models/bus_route.dart';
import '../widgets/arrival_timeline.dart';
import '../widgets/bus_card.dart';
import 'bus_details_screen.dart';

class LineArrivalsScreen extends StatefulWidget {
  const LineArrivalsScreen({
    super.key,
    this.initialRoute,
    this.stopName,
    this.availableRoutes,
  });

  final BusRoute? initialRoute;
  final String? stopName;
  final List<BusRoute>? availableRoutes;

  @override
  State<LineArrivalsScreen> createState() => _LineArrivalsScreenState();
}

class _LineArrivalsScreenState extends State<LineArrivalsScreen> {
  final _repository = const MockBusRepository();
  late final List<BusRoute> _routes;
  late BusRoute _route;
  late TimeOfDay _deadline;
  bool _withoutDeadline = false;
  DateTime _updatedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _routes =
        (widget.availableRoutes != null && widget.availableRoutes!.isNotEmpty)
        ? widget.availableRoutes!
        : _repository.routes;
    _route = _resolveInitialRoute(widget.initialRoute);
    _deadline = TimeOfDay.fromDateTime(
      DateTime.now().add(const Duration(minutes: 60)),
    );
  }

  BusRoute _resolveInitialRoute(BusRoute? candidate) {
    if (candidate == null) return _routes.first;
    for (final route in _routes) {
      if (route.name == candidate.name &&
          route.origin == candidate.origin &&
          route.destination == candidate.destination) {
        return route;
      }
    }
    return _routes.first;
  }

  DateTime get _deadlineDate {
    final now = DateTime.now();
    var deadline = DateTime(
      now.year,
      now.month,
      now.day,
      _deadline.hour,
      _deadline.minute,
    );
    if (deadline.isBefore(now)) {
      deadline = deadline.add(const Duration(days: 1));
    }
    return deadline;
  }

  DateTime _arrivalAt(BusArrival arrival) => _updatedAt.add(
    Duration(minutes: arrival.minutesFromNow + _route.durationMinutes),
  );

  String _formatTime(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  int? get _deadlineInMinutes =>
      _withoutDeadline ? null : _deadlineDate.difference(_updatedAt).inMinutes;

  int get _bestIndex {
    final eligible = <int>[];
    for (var i = 0; i < _route.arrivals.length; i++) {
      final arrival = _route.arrivals[i];
      final canMakeIt =
          _deadlineInMinutes == null ||
          arrival.minutesFromNow + _route.durationMinutes <=
              _deadlineInMinutes!;
      if (canMakeIt) eligible.add(i);
    }
    if (eligible.isEmpty) return 0;
    eligible.sort((a, b) {
      final occupancy = _route.arrivals[a].occupancy.index.compareTo(
        _route.arrivals[b].occupancy.index,
      );
      return occupancy == 0 ? a.compareTo(b) : occupancy;
    });
    return eligible.first;
  }

  Future<void> _selectDeadline() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _deadline,
    );
    if (selected != null) setState(() => _deadline = selected);
  }

  @override
  Widget build(BuildContext context) {
    final arrivals = _route.arrivals;
    final bestIndex = _bestIndex;
    final hasEligible =
        _withoutDeadline ||
        arrivals.any(
          (arrival) =>
              arrival.minutesFromNow + _route.durationMinutes <=
              _deadlineInMinutes!,
        );
    final bestArrival = arrivals[bestIndex];
    final bestArrivalTime = _arrivalAt(bestArrival);
    final deadlineText = _formatTime(_deadlineDate);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.stopName ?? _route.name),
        backgroundColor: const Color(0xff162f52),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 36),
          children: [
            _Header(
              onRefresh: () => setState(() => _updatedAt = DateTime.now()),
            ),
            const SizedBox(height: 12),
            _TripForm(
              routes: _routes,
              selectedRoute: _route,
              onRouteChanged: (route) {
                if (route != null) setState(() => _route = route);
              },
              deadline: _deadline,
              deadlineText: deadlineText,
              withoutDeadline: _withoutDeadline,
              onDeadlineTap: _selectDeadline,
              onWithoutDeadlineChanged: (value) =>
                  setState(() => _withoutDeadline = value),
            ),
            const SizedBox(height: 12),
            _Recommendation(
              hasEligible: hasEligible,
              bestIndex: bestIndex,
              arrival: bestArrival,
              arrivalTime: bestArrivalTime,
              deadlineText: deadlineText,
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Quando você chega',
              child: ArrivalTimeline(
                arrivals: arrivals,
                arrivalTimes: arrivals.map(_arrivalAt).toList(),
                deadline: _withoutDeadline ? null : _deadlineDate,
              ),
            ),
            for (var i = 0; i < arrivals.length; i++)
              BusCard(
                order: i + 1,
                route: _route,
                arrival: arrivals[i],
                arrivalTime: _arrivalAt(arrivals[i]),
                isBest: hasEligible && i == bestIndex,
                missesDeadline:
                    !_withoutDeadline &&
                    arrivals[i].minutesFromNow + _route.durationMinutes >
                        _deadlineInMinutes!,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => BusDetailsScreen(
                      route: _route,
                      arrival: arrivals[i],
                      arrivalTime: _arrivalAt(arrivals[i]),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'Linhas, horários e lotações deste protótipo são fictícios.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xff5b6b80),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onRefresh});
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
    decoration: BoxDecoration(
      color: const Color(0xff162f52),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Qual ônibus pegar?',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Veja a lotação de cada ônibus e a que horas você chega.',
                style: TextStyle(color: Color(0xffb6c3d6), fontSize: 13),
              ),
              SizedBox(height: 12),
              Chip(
                label: Text('Protótipo com dados simulados'),
                labelStyle: TextStyle(color: Color(0xff7dd3fc), fontSize: 12),
                backgroundColor: Color(0xff1e293b),
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh, color: Colors.white),
          tooltip: 'Atualizar dados',
        ),
      ],
    ),
  );
}

class _TripForm extends StatelessWidget {
  const _TripForm({
    required this.routes,
    required this.selectedRoute,
    required this.onRouteChanged,
    required this.deadline,
    required this.deadlineText,
    required this.withoutDeadline,
    required this.onDeadlineTap,
    required this.onWithoutDeadlineChanged,
  });
  final List<BusRoute> routes;
  final BusRoute selectedRoute;
  final ValueChanged<BusRoute?> onRouteChanged;
  final TimeOfDay deadline;
  final String deadlineText;
  final bool withoutDeadline;
  final VoidCallback onDeadlineTap;
  final ValueChanged<bool> onWithoutDeadlineChanged;

  @override
  Widget build(BuildContext context) => _SectionCard(
    title: 'Sua viagem',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Sua linha',
          style: TextStyle(color: Color(0xff5b6b80), fontSize: 13),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<BusRoute>(
          initialValue: selectedRoute,
          isExpanded: true,
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: routes
              .map(
                (route) => DropdownMenuItem(
                  value: route,
                  child: Text(
                    '${route.name}: ${route.origin} até ${route.destination}',
                  ),
                ),
              )
              .toList(),
          onChanged: onRouteChanged,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(Icons.circle, size: 10, color: Color(0xfff58a1f)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                selectedRoute.origin,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            const Expanded(child: Divider()),
            const SizedBox(width: 8),
            Text(
              selectedRoute.destination,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.circle, size: 10, color: Color(0xfff58a1f)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: InkWell(
                onTap: withoutDeadline ? null : onDeadlineTap,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Preciso chegar até',
                    suffixIcon: Icon(Icons.schedule),
                  ),
                  child: Text(deadlineText),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CheckboxListTile(
                value: withoutDeadline,
                onChanged: (value) => onWithoutDeadlineChanged(value ?? false),
                title: const Text(
                  'Sem horário limite',
                  style: TextStyle(fontSize: 13),
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Recommendation extends StatelessWidget {
  const _Recommendation({
    required this.hasEligible,
    required this.bestIndex,
    required this.arrival,
    required this.arrivalTime,
    required this.deadlineText,
  });
  final bool hasEligible;
  final int bestIndex;
  final BusArrival arrival;
  final DateTime arrivalTime;
  final String deadlineText;

  @override
  Widget build(BuildContext context) {
    final arrivalText =
        '${arrivalTime.hour.toString().padLeft(2, '0')}:${arrivalTime.minute.toString().padLeft(2, '0')}';
    final title = !hasEligible
        ? 'Nenhum ônibus chega até $deadlineText'
        : bestIndex == 0
        ? 'Embarque no 1º ônibus'
        : 'Aguarde o ${bestIndex + 1}º ônibus';
    final body = !hasEligible
        ? 'O 1º é o mais rápido: você chega às $arrivalText.'
        : 'Lotação ${arrival.occupancy.label.toLowerCase()} e chegada às $arrivalText.';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xff162f52),
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(
            color: hasEligible
                ? const Color(0xfff58a1f)
                : const Color(0xfff59e0b),
            width: 6,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(color: Color(0xffcbd5e1), fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Color(0xffdde4ee)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );
}
