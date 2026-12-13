import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/city_mode.dart';
import '../models/community_alert.dart';
import '../services/community_alerts_controller.dart';
import '../widgets/bus_preview_sheet.dart';

class BusDetailsScreen extends StatefulWidget {
  const BusDetailsScreen({
    super.key,
    required this.route,
    required this.arrival,
    required this.arrivalTime,
    this.onPassengersReported,
    this.alertsController,
    this.city,
  });

  final BusRoute route;
  final BusArrival arrival;
  final DateTime arrivalTime;
  final ValueChanged<int>? onPassengersReported;
  final CommunityAlertsController? alertsController;
  final TransitCity? city;

  @override
  State<BusDetailsScreen> createState() => _BusDetailsScreenState();
}

class _BusDetailsScreenState extends State<BusDetailsScreen> {
  late final TextEditingController _passengersController;
  final TextEditingController _alertNoteController = TextEditingController();
  late int _passengers;
  BusAlertType? _selectedAlertType;

  BusRoute get route => widget.route;
  BusArrival get arrival => widget.arrival;
  DateTime get arrivalTime => widget.arrivalTime;

  @override
  void initState() {
    super.initState();
    _passengers = arrival.passengers;
    _passengersController = TextEditingController(text: '$_passengers');
  }

  @override
  void dispose() {
    _passengersController.dispose();
    _alertNoteController.dispose();
    super.dispose();
  }

  void _submitBusConditionAlert() {
    final controller = widget.alertsController;
    final city = widget.city;
    final type = _selectedAlertType;
    if (controller == null || city == null || type == null) return;

    final note = _alertNoteController.text.trim();
    controller.addBusAlert(
      city: city,
      busNumber: arrival.busNumber,
      routeCode: route.code,
      type: type,
      note: note.isEmpty ? null : note,
    );
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedAlertType = null;
      _alertNoteController.clear();
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Alerta "${type.label}" compartilhado com outros passageiros!',
          ),
        ),
      );
  }

  Occupancy _occupancyFor(int passengers) =>
      occupancyFromCount(passengers, arrival.capacity);

  void _submitReport() {
    final passengers = int.tryParse(_passengersController.text.trim());
    if (passengers == null || passengers < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe uma quantidade válida de pessoas.'),
        ),
      );
      return;
    }
    setState(() => _passengers = passengers);
    widget.onPassengersReported?.call(passengers);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Relato enviado. Obrigado!')),
      );
  }

  String get _arrivalLabel =>
      '${arrivalTime.hour.toString().padLeft(2, '0')}:${arrivalTime.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final occupancyStatus = _occupancyFor(_passengers);
    final occupancy = (_passengers / arrival.capacity).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes do ônibus'),
        backgroundColor: const Color(0xff162f52),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 32),
        children: [
          Text(
            route.name.toUpperCase(),
            style: const TextStyle(
              color: Color(0xfff58a1f),
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            arrival.busName,
            style: const TextStyle(
              color: Color(0xff162f52),
              fontSize: 30,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ônibus ${arrival.busNumber}',
            style: const TextStyle(color: Color(0xff49627e), fontSize: 16),
          ),
          const SizedBox(height: 20),
          _InfoCard(
            title: 'Lotação agora',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$_passengers',
                      style: TextStyle(
                        color: occupancyStatus.color,
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        ' passageiros',
                        style: TextStyle(
                          color: Color(0xff49627e),
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${arrival.capacity} lugares',
                      style: const TextStyle(
                        color: Color(0xff49627e),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: occupancy,
                    minHeight: 12,
                    backgroundColor: const Color(0xffeadfce),
                    color: occupancyStatus.color,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${occupancyStatus.label} · ${occupancyStatus.description}',
                  style: TextStyle(
                    color: occupancyStatus.color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'Número',
                  value: arrival.busNumber,
                  icon: Icons.directions_bus_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  label: 'Chegada',
                  value: _arrivalLabel,
                  icon: Icons.schedule_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoCard(
            title: 'Você está neste ônibus?',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Escolha a lotação em 1 toque ou informe o número exato de pessoas.',
                  style: TextStyle(color: Color(0xff49627e), fontSize: 13),
                ),
                const SizedBox(height: 10),
                QuickOccupancyBar(
                  activeOccupancy: occupancyStatus,
                  keyPrefix: 'details_occupancy',
                  onSelected: (level) {
                    final count = level.representativeCount(arrival.capacity);
                    setState(() {
                      _passengers = count;
                      _passengersController.text = '$count';
                    });
                    widget.onPassengersReported?.call(count);
                    FocusScope.of(context).unfocus();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Lotação atualizada: ${level.quickReportLabel} ($count pessoas)',
                          ),
                        ),
                      );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('passenger_count_field'),
                        controller: _passengersController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Pessoas no ônibus',
                          suffixText: 'pessoas',
                        ),
                        onSubmitted: (_) => _submitReport(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('submit_passengers_button'),
                      onPressed: _submitReport,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xfff58a1f),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                      ),
                      child: const Text('Enviar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.alertsController != null && widget.city != null) ...[
            const SizedBox(height: 14),
            ListenableBuilder(
              listenable: widget.alertsController!,
              builder: (context, _) {
                final alerts = widget.alertsController!.busAlertsForBus(
                  widget.city!,
                  arrival.busNumber,
                );
                return _InfoCard(
                  title: 'Alertas dos passageiros',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Avise se o ônibus está quebrado, sujo, sem ar ou com outro problema.',
                        style: TextStyle(
                          color: Color(0xff49627e),
                          fontSize: 13,
                        ),
                      ),
                      if (alerts.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final alert in alerts) ...[
                          BusAlertCard(
                            alert: alert,
                            now: widget.alertsController!.now,
                            onConfirm: () => widget.alertsController!
                                .toggleConfirmBusAlert(alert.id),
                            onResolve: () => widget.alertsController!
                                .resolveBusAlert(alert.id),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final type in BusAlertType.values)
                            BusAlertChoiceChip(
                              key: ValueKey('details_bus_chip_${type.name}'),
                              type: type,
                              isSelected: _selectedAlertType == type,
                              onTap: () => setState(() {
                                if (_selectedAlertType == type) {
                                  _selectedAlertType = null;
                                  _alertNoteController.clear();
                                } else {
                                  _selectedAlertType = type;
                                }
                              }),
                            ),
                        ],
                      ),
                      if (_selectedAlertType != null) ...[
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('details_bus_alert_note_field'),
                          controller: _alertNoteController,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _submitBusConditionAlert(),
                          decoration: const InputDecoration(
                            labelText: 'Comentário (opcional)',
                            hintText: 'Ex: banco molhado, pneu furado...',
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const Key('details_submit_bus_alert_button'),
                          onPressed: _submitBusConditionAlert,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xfff58a1f),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          icon: const Icon(Icons.campaign_rounded, size: 18),
                          label: Text(
                            'Publicar alerta: ${_selectedAlertType!.label}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 14),
          _InfoCard(
            title: 'Sobre este trajeto',
            child: Row(
              children: [
                const Icon(Icons.trip_origin, color: Color(0xfff58a1f)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${route.origin} até ${route.destination}',
                    style: const TextStyle(
                      color: Color(0xff162f52),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${route.durationMinutes} min',
                  style: const TextStyle(
                    color: Color(0xff49627e),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Lotação atualizada ${arrival.updated}. '
            '${widget.city?.isLiveGps == true ? 'GPS em tempo real (SMTR) e relatos da comunidade.' : 'Simulação em tempo real e relatos da comunidade.'}',
            style: const TextStyle(color: Color(0xff49627e), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffeadfce)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x180f2948),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0xff162f52),
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xfff5ecdf),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xfff58a1f), size: 25),
        const SizedBox(height: 12),
        Text(
          label,
          style: const TextStyle(color: Color(0xff49627e), fontSize: 12),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: Color(0xff162f52),
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    ),
  );
}
