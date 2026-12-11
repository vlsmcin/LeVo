import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/services/route_polyline_index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('RoutePolylineIndex', () {
    final route483 = const MockBusRepository(
      city: TransitCity.rioCopacabana,
    ).routes.first;
    final index = RoutePolylineIndex.fromRoute(route483);

    test('snaps noisy off-line Copacabana GPS pings directly onto polyline', () {
      // Point ~95 m southeast of Av. N. Sra. de Copacabana toward beach sand.
      const noisyPoint = LatLng(-22.9718, -43.1859);
      final snap = index.snap(
        noisyPoint,
        bearingDegrees: 45,
        sentido: 'volta',
        isOneWayLoop: true,
      );

      expect(snap.perpendicularDistanceMeters, inInclusiveRange(30.0, 200.0));

      // Re-snapping the snappedPoint should have ~0 m perpendicular error.
      final verify = index.snap(snap.snappedPoint);
      expect(verify.perpendicularDistanceMeters, lessThan(0.5));
    });

    test(
      'disambiguates parallel Copacabana one-way avenues using bearing and sentido',
      () {
        // Midpoint sitting right between Rua Barata Ribeiro (southbound ~210°)
        // and Av. N. Sra. de Copacabana (northbound ~45°) near Siqueira Campos.
        const midBlockPoint = LatLng(-22.9715, -43.1884);

        final idaSnap = index.snap(
          midBlockPoint,
          bearingDegrees: 210,
          sentido: 'ida',
          isOneWayLoop: true,
        );
        final voltaSnap = index.snap(
          midBlockPoint,
          bearingDegrees: 42,
          sentido: 'volta',
          isOneWayLoop: true,
        );

        // Southbound Barata Ribeiro lies in the first half (0 .. turnaroundMeters);
        // Northbound Av. N. Sra. de Copacabana lies in the second half.
        expect(idaSnap.arcMeters, lessThan(index.turnaroundMeters));
        expect(voltaSnap.arcMeters, greaterThan(index.turnaroundMeters));
        // Barata Ribeiro is further west (more negative longitude) than Copacabana Ave.
        expect(
          idaSnap.snappedPoint.longitude,
          lessThan(voltaSnap.snappedPoint.longitude),
        );
      },
    );
  });
}
