import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/community_alert.dart';
import '../models/simulated_bus.dart';

/// Quick bottom sheet shown on the map when a user taps a bus marker,
/// displaying line, bus name/number, occupancy, active community alerts, and
/// Waze-style 1-tap bus reporting without immediately leaving the map.
class BusPreviewSheet extends StatefulWidget {
  const BusPreviewSheet({
    super.key,
    required this.bus,
    required this.alerts,
    required this.now,
    required this.onReportPassengers,
    required this.onReportAlert,
    required this.onConfirmAlert,
    required this.onResolveAlert,
    required this.onOpenDetails,
    required this.onOpenLine,
    required this.onClose,
  });

  final SimulatedBus bus;
  final List<BusAlert> alerts;
  final DateTime now;
  final ValueChanged<int> onReportPassengers;
  final void Function(BusAlertType type, String? note) onReportAlert;
  final ValueChanged<String> onConfirmAlert;
  final ValueChanged<String> onResolveAlert;
  final VoidCallback onOpenDetails;
  final VoidCallback onOpenLine;
  final VoidCallback onClose;

  @override
  State<BusPreviewSheet> createState() => _BusPreviewSheetState();
}

class _BusPreviewSheetState extends State<BusPreviewSheet> {
  BusAlertType? _selectedType;
  bool _showExactCountInput = false;
  final TextEditingController _noteController = TextEditingController();
  late final TextEditingController _exactCountController;
  final GlobalKey _composerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _exactCountController = TextEditingController(
      text: '${widget.bus.passengers}',
    );
  }

  @override
  void didUpdateWidget(covariant BusPreviewSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bus.id != widget.bus.id) {
      _exactCountController.text = '${widget.bus.passengers}';
      _showExactCountInput = false;
      _selectedType = null;
      _noteController.clear();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _exactCountController.dispose();
    super.dispose();
  }

  void _reportQuickOccupancy(Occupancy level) {
    final passengers = level.representativeCount(widget.bus.capacity);
    _exactCountController.text = '$passengers';
    widget.onReportPassengers(passengers);
  }

  void _submitExactPassengers() {
    final parsed = int.tryParse(_exactCountController.text.trim());
    if (parsed == null || parsed < 0) return;
    widget.onReportPassengers(parsed);
    FocusScope.of(context).unfocus();
    setState(() => _showExactCountInput = false);
  }

  void _toggleType(BusAlertType type) {
    setState(() {
      if (_selectedType == type) {
        _selectedType = null;
        _noteController.clear();
      } else {
        _selectedType = type;
      }
    });
    if (_selectedType != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _composerKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  void _submitBusAlert() {
    final type = _selectedType;
    if (type == null) return;
    final trimmed = _noteController.text.trim();
    widget.onReportAlert(type, trimmed.isEmpty ? null : trimmed);
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedType = null;
      _noteController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final bus = widget.bus;
    final occupancy = bus.occupancy;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.58;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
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
                  // Header: Drag handle + Line + Bus Name & Number + Close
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: bus.route.color,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Text(
                                bus.route.code,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          bus.route.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xff162f52),
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: bus.isStopped
                                              ? const Color(0xfffef3c7)
                                              : const Color(0xffdcfce7),
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                        ),
                                        child: Text(
                                          bus.isStopped
                                              ? 'No ponto'
                                              : 'Em trânsito',
                                          style: TextStyle(
                                            color: bus.isStopped
                                                ? const Color(0xffb45309)
                                                : const Color(0xff059669),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${bus.busName} · Ônibus ${bus.busNumber}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xff162f52),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    bus.directionLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xff5b6b80),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: const Key('close_bus_preview_sheet_button'),
                              onPressed: widget.onClose,
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xff49627e),
                              ),
                              tooltip: 'Fechar ônibus',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xffeadfce)),
                  // Scrollable body: Occupancy + Active Alerts + Waze Report Chips
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Compact occupancy card
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xfffbf7f0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xffeadfce),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.people_alt_rounded,
                                      size: 17,
                                      color: occupancy.color,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${bus.passengers}/${bus.capacity} pessoas',
                                      style: TextStyle(
                                        color: occupancy.color,
                                        fontSize: 13.5,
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
                                        color: occupancy.color.withValues(
                                          alpha: 0.14,
                                        ),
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
                                    const Spacer(),
                                    Flexible(
                                      child: Text(
                                        bus.updated,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xff6b7c93),
                                          fontSize: 11,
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
                                    minHeight: 6,
                                    backgroundColor: const Color(0xffeadfce),
                                    color: occupancy.color,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Row(
                                  children: [
                                    const Text(
                                      'Informar lotação agora:',
                                      style: TextStyle(
                                        color: Color(0xff49627e),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const Spacer(),
                                    InkWell(
                                      key: const Key(
                                        'toggle_exact_passengers_button',
                                      ),
                                      onTap: () => setState(() {
                                        _showExactCountInput =
                                            !_showExactCountInput;
                                        if (_showExactCountInput) {
                                          _exactCountController.text =
                                              '${bus.passengers}';
                                        }
                                      }),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        child: Text(
                                          _showExactCountInput
                                              ? 'Ocultar nº'
                                              : 'Nº exato',
                                          style: const TextStyle(
                                            color: Color(0xfff58a1f),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                QuickOccupancyBar(
                                  activeOccupancy: occupancy,
                                  keyPrefix: 'quick_occupancy',
                                  onSelected: _reportQuickOccupancy,
                                ),
                                if (_showExactCountInput) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          key: const Key(
                                            'preview_exact_passengers_field',
                                          ),
                                          controller: _exactCountController,
                                          keyboardType: TextInputType.number,
                                          textInputAction: TextInputAction.done,
                                          onSubmitted: (_) =>
                                              _submitExactPassengers(),
                                          style: const TextStyle(fontSize: 13),
                                          decoration: const InputDecoration(
                                            hintText: 'Quantas pessoas?',
                                            suffixText: 'pessoas',
                                            isDense: true,
                                            fillColor: Colors.white,
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton(
                                        key: const Key(
                                          'preview_save_passengers_button',
                                        ),
                                        onPressed: _submitExactPassengers,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xfff58a1f,
                                          ),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                        ),
                                        child: const Text(
                                          'Salvar',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // Active community alerts on this bus
                          if (widget.alerts.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: Color(0xfff58a1f),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Alertas neste ônibus (${widget.alerts.length})',
                                  style: const TextStyle(
                                    color: Color(0xff162f52),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            for (final alert in widget.alerts) ...[
                              BusAlertCard(
                                alert: alert,
                                now: widget.now,
                                onConfirm: () =>
                                    widget.onConfirmAlert(alert.id),
                                onResolve: () =>
                                    widget.onResolveAlert(alert.id),
                              ),
                              const SizedBox(height: 6),
                            ],
                          ],
                          const SizedBox(height: 10),
                          const Text(
                            'Reportar aviso neste ônibus',
                            style: TextStyle(
                              color: Color(0xff162f52),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              for (final type in BusAlertType.values)
                                BusAlertChoiceChip(
                                  key: ValueKey('bus_alert_chip_${type.name}'),
                                  type: type,
                                  isSelected: _selectedType == type,
                                  onTap: () => _toggleType(type),
                                ),
                            ],
                          ),
                          if (_selectedType != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              key: _composerKey,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xfffff7ed),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _selectedType!.color.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '${_selectedType!.label} · ${_selectedType!.description}',
                                    style: TextStyle(
                                      color: _selectedType!.color,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          key: const Key(
                                            'bus_alert_note_field',
                                          ),
                                          controller: _noteController,
                                          textInputAction: TextInputAction.send,
                                          onSubmitted: (_) => _submitBusAlert(),
                                          style: const TextStyle(fontSize: 13),
                                          decoration: const InputDecoration(
                                            hintText:
                                                'Detalhe opcional (ex: pneu furado)...',
                                            isDense: true,
                                            fillColor: Colors.white,
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                  horizontal: 11,
                                                  vertical: 10,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton(
                                        key: const Key(
                                          'submit_bus_alert_button',
                                        ),
                                        onPressed: _submitBusAlert,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xfff58a1f,
                                          ),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                        ),
                                        child: const Text(
                                          'Alertar',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xffeadfce)),
                  // Footer navigation actions: Details/Occupancy & Route page
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key(
                              'open_bus_details_from_preview_button',
                            ),
                            onPressed: widget.onOpenDetails,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xff162f52),
                              side: const BorderSide(color: Color(0xffd6c8b6)),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(
                              Icons.people_outline_rounded,
                              size: 17,
                            ),
                            label: const Text(
                              'Lotação e detalhes',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('open_line_from_preview_button'),
                            onPressed: widget.onOpenLine,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xff162f52),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.alt_route_rounded, size: 17),
                            label: const Text(
                              'Ver linha',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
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

/// Selectable Waze-style chip for reporting a bus condition.
class BusAlertChoiceChip extends StatelessWidget {
  const BusAlertChoiceChip({
    super.key,
    required this.type,
    required this.isSelected,
    required this.onTap,
  });

  final BusAlertType type;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = type.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected
              ? color
              : color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: 0.35),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              type.icon,
              size: 14.5,
              color: isSelected ? Colors.white : color,
            ),
            const SizedBox(width: 5),
            Text(
              type.shortLabel,
              style: TextStyle(
                color: isSelected ? Colors.white : color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Displays a community-reported [BusAlert] with Waze-style confirm & resolve actions.
class BusAlertCard extends StatelessWidget {
  const BusAlertCard({
    super.key,
    required this.alert,
    required this.now,
    required this.onConfirm,
    required this.onResolve,
  });

  final BusAlert alert;
  final DateTime now;
  final VoidCallback onConfirm;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final color = alert.type.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(alert.type.icon, color: Colors.white, size: 15.5),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.type.label,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'por ${alert.reporterName} · ${alert.timeAgoLabel(now)}',
                      style: const TextStyle(
                        color: Color(0xff5b6b80),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: ValueKey('resolve_bus_alert_${alert.id}'),
                onTap: onResolve,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    'Resolvido',
                    style: TextStyle(
                      color: Color(0xff5b6b80),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                key: ValueKey('confirm_bus_alert_${alert.id}'),
                onTap: onConfirm,
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: alert.confirmedByMe
                        ? const Color(0xff059669)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: alert.confirmedByMe
                          ? const Color(0xff059669)
                          : const Color(0xffd6c8b6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.thumb_up_alt_rounded,
                        size: 12,
                        color: alert.confirmedByMe
                            ? Colors.white
                            : const Color(0xff162f52),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${alert.confirmations}',
                        style: TextStyle(
                          color: alert.confirmedByMe
                              ? Colors.white
                              : const Color(0xff162f52),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (alert.note != null && alert.note!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '“${alert.note!}”',
              style: const TextStyle(
                color: Color(0xff162f52),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 1-tap occupancy bar (`Leve`, `Moderado`, `Cheio`, `Superlotado`) that feeds
/// directly into the bus passenger counter as a single source of truth.
class QuickOccupancyBar extends StatelessWidget {
  const QuickOccupancyBar({
    super.key,
    required this.activeOccupancy,
    required this.onSelected,
    this.keyPrefix = 'quick_occupancy',
  });

  final Occupancy activeOccupancy;
  final ValueChanged<Occupancy> onSelected;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < Occupancy.values.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: _QuickOccupancyPill(
            key: ValueKey('${keyPrefix}_${Occupancy.values[i].name}'),
            level: Occupancy.values[i],
            isActive: Occupancy.values[i] == activeOccupancy,
            onTap: () => onSelected(Occupancy.values[i]),
          ),
        ),
      ],
    ],
  );
}

class _QuickOccupancyPill extends StatelessWidget {
  const _QuickOccupancyPill({
    super.key,
    required this.level,
    required this.isActive,
    required this.onTap,
  });

  final Occupancy level;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = level.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? color : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? color : color.withValues(alpha: 0.40),
            width: isActive ? 1.6 : 1.1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            level.quickReportLabel,
            maxLines: 1,
            style: TextStyle(
              color: isActive ? Colors.white : color,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}
