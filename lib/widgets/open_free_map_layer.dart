import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;

/// Clean,  basemap powered by OpenFreeMap's Bright vector
/// style (zero API key, crisp screen-space street labels and pastel landuse).
/// Falls back automatically to Esri World Light Gray Canvas if the vector
/// style cannot be loaded.
class OpenFreeMapLayer extends StatefulWidget {
  const OpenFreeMapLayer({
    super.key,
    this.styleUri = 'https://tiles.openfreemap.org/styles/bright',
  });

  final String styleUri;

  @override
  State<OpenFreeMapLayer> createState() => _OpenFreeMapLayerState();
}

class _OpenFreeMapLayerState extends State<OpenFreeMapLayer> {
  vt.Style? _style;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _loadStyle();
  }

  Future<void> _loadStyle() async {
    try {
      final style = await vt.StyleReader(uri: widget.styleUri).read();
      if (_disposed || !mounted) {
        style.dispose();
        return;
      }
      setState(() => _style = style);
    } catch (_) {
      // Keep the light-gray raster fallback active if OpenFreeMap is unreachable.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _style?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    if (style != null) {
      return vt.VectorTileLayer(
        theme: style.theme,
        tileProviders: style.providers,
        rasterSources: style.rasterSources,
        sprites: style.sprites,
        glyphs: style.glyphs,
      );
    }

    return Stack(
      children: [
        TileLayer(
          urlTemplate:
              'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}',
          maxNativeZoom: 16,
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'com.example.deslota',
        ),
        TileLayer(
          urlTemplate:
              'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
          maxNativeZoom: 16,
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'com.example.deslota',
        ),
      ],
    );
  }
}
