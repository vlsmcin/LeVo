import 'package:flutter/material.dart';

import '../models/city_mode.dart';

class CitySwitcherPill extends StatelessWidget {
  const CitySwitcherPill({
    super.key,
    required this.activeCity,
    required this.busCount,
    required this.isLoadingLive,
    required this.statusNotice,
    required this.onCityChanged,
    required this.onRefreshLive,
  });

  final TransitCity activeCity;
  final int busCount;
  final bool isLoadingLive;
  final String? statusNotice;
  final ValueChanged<TransitCity> onCityChanged;
  final VoidCallback onRefreshLive;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: const Color(0xffeadfce)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x220f2948),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SegmentButton(
              key: const Key('city_tab_rio'),
              label: 'Copacabana',
              isSelected: activeCity == TransitCity.rioCopacabana,
              showLiveDot: true,
              onTap: () => onCityChanged(TransitCity.rioCopacabana),
            ),
            _SegmentButton(
              key: const Key('city_tab_recife'),
              label: 'Recife',
              isSelected: activeCity == TransitCity.recife,
              showLiveDot: false,
              onTap: () => onCityChanged(TransitCity.recife),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: activeCity.isLiveGps
              ? _LiveStatusBadge(
                  busCount: busCount,
                  isLoading: isLoadingLive,
                  statusNotice: statusNotice,
                  onTap: onRefreshLive,
                )
              : _SimulatedBadge(busCount: busCount),
        ),
      ),
    ],
  );
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.showLiveDot,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final bool showLiveDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xff162f52) : Colors.transparent,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLiveDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xff34d399)
                    : const Color(0xff059669),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : const Color(0xff49627e),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

class _LiveStatusBadge extends StatelessWidget {
  const _LiveStatusBadge({
    required this.busCount,
    required this.isLoading,
    required this.statusNotice,
    required this.onTap,
  });

  final int busCount;
  final bool isLoading;
  final String? statusNotice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasError = statusNotice != null && busCount == 0;
    return GestureDetector(
      key: const Key('live_status_badge'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: hasError
              ? const Color(0xfffff7ed)
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: hasError ? const Color(0xfff58a1f) : const Color(0xffd1fae5),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1f0f2948),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: Color(0xff059669),
                ),
              )
            else
              Icon(
                hasError ? Icons.wifi_off_rounded : Icons.sensors_rounded,
                size: 13,
                color: hasError
                    ? const Color(0xffc2410c)
                    : const Color(0xff059669),
              ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                hasError
                    ? 'Offline · tocar'
                    : isLoading && busCount == 0
                    ? 'Buscando GPS...'
                    : 'Ao vivo · $busCount ônibus',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: hasError
                      ? const Color(0xffc2410c)
                      : const Color(0xff065f46),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SimulatedBadge extends StatelessWidget {
  const _SimulatedBadge({required this.busCount});

  final int busCount;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: const Color(0xffeadfce)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1a0f2948),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.route_rounded,
          size: 13,
          color: Color(0xff49627e),
        ),
        const SizedBox(width: 5),
        Text(
          'Simulado · $busCount ônibus',
          style: const TextStyle(
            color: Color(0xff49627e),
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}
