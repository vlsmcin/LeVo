import 'package:flutter/material.dart';

import '../models/bus_route.dart';
import '../models/bus_stop.dart';

class RouteSearchBar extends StatelessWidget {
  const RouteSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.query,
    required this.isOpen,
    required this.isLoading,
    required this.matchingRoutes,
    required this.matchingStops,
    required this.activeRouteFilter,
    required this.distanceLabelForStop,
    required this.onQueryChanged,
    required this.onClear,
    required this.onRouteSelected,
    required this.onOpenRouteArrivals,
    required this.onClearRouteFilter,
    required this.onStopSelected,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String query;
  final bool isOpen;
  final bool isLoading;
  final List<BusRoute> matchingRoutes;
  final List<BusStop> matchingStops;
  final BusRoute? activeRouteFilter;
  final String Function(BusStop stop) distanceLabelForStop;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClear;
  final ValueChanged<BusRoute> onRouteSelected;
  final ValueChanged<BusRoute> onOpenRouteArrivals;
  final VoidCallback onClearRouteFilter;
  final ValueChanged<BusStop> onStopSelected;

  @override
  Widget build(BuildContext context) {
    final showSuggestions = isOpen;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isOpen ? const Color(0xfff58a1f) : const Color(0xffeadfce),
              width: isOpen ? 1.8 : 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x260f2948),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: TextField(
            key: const Key('route_search_field'),
            controller: controller,
            focusNode: focusNode,
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar linha, destino ou parada...',
              hintStyle: const TextStyle(
                color: Color(0xff6b7c93),
                fontSize: 15,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xfff58a1f),
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isLoading)
                    const Padding(
                      padding: EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xfff58a1f),
                        ),
                      ),
                    ),
                  if (query.isNotEmpty)
                    IconButton(
                      key: const Key('clear_search_button'),
                      onPressed: onClear,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xff49627e),
                        size: 20,
                      ),
                      tooltip: 'Limpar busca',
                    ),
                ],
              ),
            ),
          ),
        ),
        if (activeRouteFilter != null && !showSuggestions) ...[
          const SizedBox(height: 8),
          _ActiveRoutePill(
            route: activeRouteFilter!,
            onOpenArrivals: () => onOpenRouteArrivals(activeRouteFilter!),
            onClear: onClearRouteFilter,
          ),
        ],
        if (showSuggestions) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 320),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xffeadfce)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x290f2948),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: matchingRoutes.isEmpty && matchingStops.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Nenhuma linha ou parada encontrada.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xff5b6b80), fontSize: 14),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shrinkWrap: true,
                    children: [
                      if (matchingRoutes.isNotEmpty) ...[
                        const _SectionLabel(label: 'LINHAS E TRAJETOS'),
                        for (final route in matchingRoutes.take(4))
                          _RouteSuggestionTile(
                            route: route,
                            onSelectFilter: () => onRouteSelected(route),
                            onOpenArrivals: () => onOpenRouteArrivals(route),
                          ),
                      ],
                      if (matchingRoutes.isNotEmpty && matchingStops.isNotEmpty)
                        const Divider(height: 12, color: Color(0xffeadfce)),
                      if (matchingStops.isNotEmpty) ...[
                        const _SectionLabel(label: 'PARADAS NO MAPA'),
                        for (final stop in matchingStops.take(4))
                          _StopSuggestionTile(
                            stop: stop,
                            distanceLabel: distanceLabelForStop(stop),
                            onTap: () => onStopSelected(stop),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _ActiveRoutePill extends StatelessWidget {
  const _ActiveRoutePill({
    required this.route,
    required this.onOpenArrivals,
    required this.onClear,
  });

  final BusRoute route;
  final VoidCallback onOpenArrivals;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
    decoration: BoxDecoration(
      color: const Color(0xff162f52),
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [
        BoxShadow(
          color: Color(0x260f2948),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xfff58a1f),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            route.code,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            route.routeSummary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextButton(
          onPressed: onOpenArrivals,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xffffc17d),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text(
            'Ver linha',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
        IconButton(
          onPressed: onClear,
          icon: const Icon(Icons.close, color: Color(0xffcbd5e1), size: 18),
          visualDensity: VisualDensity.compact,
          tooltip: 'Remover filtro de linha',
        ),
      ],
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
    child: Text(
      label,
      style: const TextStyle(
        color: Color(0xff5b6b80),
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    ),
  );
}

class _RouteSuggestionTile extends StatelessWidget {
  const _RouteSuggestionTile({
    required this.route,
    required this.onSelectFilter,
    required this.onOpenArrivals,
  });

  final BusRoute route;
  final VoidCallback onSelectFilter;
  final VoidCallback onOpenArrivals;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onSelectFilter,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xff162f52),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              route.code,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  route.name,
                  style: const TextStyle(
                    color: Color(0xff162f52),
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  route.routeSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xff5b6b80),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpenArrivals,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xfff58a1f),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Horários',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

class _StopSuggestionTile extends StatelessWidget {
  const _StopSuggestionTile({
    required this.stop,
    required this.distanceLabel,
    required this.onTap,
  });

  final BusStop stop;
  final String distanceLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xfff5ecdf),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.directions_bus_filled_rounded,
              color: Color(0xff162f52),
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stop.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xff162f52),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  [
                    if (stop.subtitle != null) stop.subtitle!,
                    distanceLabel,
                    '${stop.nextBuses.length} linhas',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xff5b6b80),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
