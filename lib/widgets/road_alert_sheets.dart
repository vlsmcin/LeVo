import 'package:flutter/material.dart';

import '../models/community_alert.dart';

/// Waze-style modal bottom sheet to report a new road hazard or corridor issue.
class RoadAlertComposerSheet extends StatefulWidget {
  const RoadAlertComposerSheet({
    super.key,
    required this.streetLabel,
    required this.onPickLocationOnMap,
    required this.onSubmit,
    this.initialType = RoadAlertType.trafficJam,
  });

  final String streetLabel;
  final VoidCallback onPickLocationOnMap;
  final void Function(RoadAlertType type, String? note) onSubmit;
  final RoadAlertType initialType;

  @override
  State<RoadAlertComposerSheet> createState() => _RoadAlertComposerSheetState();
}

class _RoadAlertComposerSheetState extends State<RoadAlertComposerSheet> {
  late RoadAlertType _selectedType;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    final trimmed = _noteController.text.trim();
    widget.onSubmit(_selectedType, trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xffd6c8b6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xffffedd5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.campaign_rounded,
                        color: Color(0xfff58a1f),
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Adicionar alerta na via',
                            style: TextStyle(
                              color: Color(0xff162f52),
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'Seu aviso aparece na hora para outros passageiros',
                            style: TextStyle(
                              color: Color(0xff5b6b80),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xff49627e),
                      ),
                      tooltip: 'Fechar',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Location bar with "Escolher no mapa" shortcut.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xfffbf7f0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xffeadfce)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.place_rounded,
                        color: Color(0xfff58a1f),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Local do alerta',
                              style: TextStyle(
                                color: Color(0xff6b7c93),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              widget.streetLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xff162f52),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('pick_road_location_on_map_button'),
                        onPressed: widget.onPickLocationOnMap,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xfff58a1f),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.ads_click_rounded, size: 15),
                        label: const Text(
                          'Escolher no mapa',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'O que está acontecendo?',
                  style: TextStyle(
                    color: Color(0xff162f52),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                GridView(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    mainAxisExtent: 96,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final type in RoadAlertType.values)
                      _RoadTypeTile(
                        key: ValueKey('road_type_${type.name}'),
                        type: type,
                        isSelected: _selectedType == type,
                        onTap: () => setState(() => _selectedType = type),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('road_alert_note_field'),
                  controller: _noteController,
                  textInputAction: TextInputAction.done,
                  maxLength: 90,
                  onSubmitted: (_) => _handleSubmit(),
                  decoration: InputDecoration(
                    hintText: 'Adicionar comentário (opcional)...',
                    counterText: '',
                    prefixIcon: Icon(
                      _selectedType.icon,
                      color: _selectedType.color,
                      size: 19,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('submit_road_alert_button'),
                  onPressed: _handleSubmit,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xfff58a1f),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    'Enviar: ${_selectedType.label}',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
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

class _RoadTypeTile extends StatelessWidget {
  const _RoadTypeTile({
    super.key,
    required this.type,
    required this.isSelected,
    required this.onTap,
  });

  final RoadAlertType type;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = type.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.12)
              : const Color(0xfffbf7f0),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? color : const Color(0xffeadfce),
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected ? color : color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                type.icon,
                color: isSelected ? Colors.white : color,
                size: 19,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              type.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isSelected ? color : const Color(0xff162f52),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom map sheet displayed when a user taps a Waze-style road warning pin.
class RoadAlertDetailsSheet extends StatelessWidget {
  const RoadAlertDetailsSheet({
    super.key,
    required this.alert,
    required this.now,
    required this.distanceLabel,
    required this.onConfirm,
    required this.onDismiss,
    required this.onClose,
  });

  final RoadAlert alert;
  final DateTime now;
  final String distanceLabel;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final color = alert.type.color;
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        alert.type.icon,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alert.type.label,
                            style: const TextStyle(
                              color: Color(0xff162f52),
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${alert.streetLabel} · $distanceLabel',
                            style: const TextStyle(
                              color: Color(0xff5b6b80),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Reportado por ${alert.reporterName} · ${alert.timeAgoLabel(now)}',
                            style: const TextStyle(
                              color: Color(0xff6b7c93),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('close_road_alert_sheet_button'),
                      onPressed: onClose,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xff49627e),
                      ),
                      tooltip: 'Fechar alerta',
                    ),
                  ],
                ),
                if (alert.note != null && alert.note!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xfffbf7f0),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xffeadfce)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.format_quote_rounded,
                          color: color,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            alert.note!,
                            style: const TextStyle(
                              color: Color(0xff162f52),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Ainda está acontecendo?',
                  style: TextStyle(
                    color: Color(0xff162f52),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('dismiss_road_alert_button'),
                        onPressed: onDismiss,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xff5b6b80),
                          side: const BorderSide(color: Color(0xffd6c8b6)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text(
                          'Não está mais',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('confirm_road_alert_button'),
                        onPressed: onConfirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: alert.confirmedByMe
                              ? const Color(0xff059669)
                              : const Color(0xff162f52),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(
                          Icons.thumb_up_alt_rounded,
                          size: 15,
                        ),
                        label: Text(
                          'Ainda está lá (${alert.confirmations})',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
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

/// Compact bottom prompt bar shown when the user is picking a road spot on the map.
class RoadLocationPickerBanner extends StatelessWidget {
  const RoadLocationPickerBanner({
    super.key,
    required this.onUseMapCenter,
    required this.onCancel,
  });

  final VoidCallback onUseMapCenter;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff162f52),
    elevation: 12,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xfff58a1f),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.ads_click_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Toque na via para marcar o alerta',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    'Ou mova a mira central até o local exato',
                    style: TextStyle(color: Color(0xffcbd5e1), fontSize: 11.5),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const Key('cancel_road_pick_button'),
              onPressed: onCancel,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xffcbd5e1),
              ),
              child: const Text('Cancelar'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              key: const Key('confirm_center_road_pick_button'),
              onPressed: onUseMapCenter,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xfff58a1f),
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text(
                'Marcar mira',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
