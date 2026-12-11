import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationResult {
  const LocationResult({
    required this.position,
    required this.isUserLocation,
    this.statusMessage,
  });

  final LatLng position;
  final bool isUserLocation;
  final String? statusMessage;
}

class LocationService {
  const LocationService();

  /// Default fallback: Porto Digital / NERD Building, Bairro do Recife (PE).
  static const LatLng recifeCenter = LatLng(-8.0632, -34.8734);

  static const Distance _distance = Distance();

  Future<LocationResult> resolveInitialLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          position: recifeCenter,
          isUserLocation: false,
          statusMessage: 'GPS desativado. Mostrando paradas em Recife.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return const LocationResult(
          position: recifeCenter,
          isUserLocation: false,
          statusMessage: 'Localização não permitida. Mostrando Recife.',
        );
      }

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      return LocationResult(
        position: LatLng(current.latitude, current.longitude),
        isUserLocation: true,
      );
    } catch (_) {
      return const LocationResult(
        position: recifeCenter,
        isUserLocation: false,
        statusMessage: 'Não foi possível obter o GPS. Mostrando Recife.',
      );
    }
  }

  double distanceMeters(LatLng from, LatLng to) =>
      _distance.as(LengthUnit.Meter, from, to);

  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    final km = (meters / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return '$km km';
  }
}
