import 'package:latlong2/latlong.dart';

import '../data/rio_copacabana_paths.dart';
import '../services/location_service.dart';

enum TransitCity { recife, rioCopacabana }

extension TransitCityDetails on TransitCity {
  String get label => switch (this) {
    TransitCity.recife => 'Recife',
    TransitCity.rioCopacabana => 'Rio · Copacabana',
  };

  String get shortLabel => switch (this) {
    TransitCity.recife => 'Recife',
    TransitCity.rioCopacabana => 'Copacabana',
  };

  String get modeBadge => switch (this) {
    TransitCity.recife => 'Simulado',
    TransitCity.rioCopacabana => 'Ao vivo',
  };

  bool get isLiveGps => this == TransitCity.rioCopacabana;

  LatLng get defaultCenter => switch (this) {
    TransitCity.recife => LocationService.recifeCenter,
    TransitCity.rioCopacabana => RioCopacabanaPaths.copacabanaCenter,
  };

  double get defaultZoom => switch (this) {
    TransitCity.recife => 14.5,
    TransitCity.rioCopacabana => 14.8,
  };
}
