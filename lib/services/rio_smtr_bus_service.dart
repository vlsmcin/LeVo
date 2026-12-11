import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../data/rio_copacabana_paths.dart';

class RioLiveVehicle {
  const RioLiveVehicle({
    required this.idVeiculo,
    required this.servico,
    required this.sentido,
    required this.position,
    required this.speedKmh,
    required this.bearingDegrees,
    required this.timestamp,
  });

  final String idVeiculo;
  final String servico;
  final String sentido;
  final LatLng position;
  final double speedKmh;
  final double bearingDegrees;
  final DateTime timestamp;
}

class RioSmtrException implements Exception {
  const RioSmtrException(this.message);
  final String message;

  @override
  String toString() => 'RioSmtrException: $message';
}

/// Client for Rio de Janeiro SMTR's official keyless real-time bus GPS API
/// (`https://its.mobilidade.rio/v1/geolocalizacao/veiculos`).
class RioSmtrBusService {
  RioSmtrBusService({
    http.Client? client,
    Uri? endpoint,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _endpoint = endpoint ?? defaultEndpoint,
       _clock = clock ?? DateTime.now;

  static final Uri defaultEndpoint = Uri.parse(
    'https://its.mobilidade.rio/v1/geolocalizacao/veiculos',
  );

  final http.Client _client;
  final bool _ownsClient;
  final Uri _endpoint;
  final DateTime Function() _clock;

  Future<List<RioLiveVehicle>> fetchVehicles({
    required List<String> serviceCodes,
    bool filterToCopacabana = true,
  }) async {
    if (serviceCodes.isEmpty) return const [];

    final nowUtc = _clock().toUtc();
    Object? lastError;
    var anySucceeded = false;
    final vehicles = <RioLiveVehicle>[];

    final results = await Future.wait(
      serviceCodes.map((code) async {
        try {
          final list = await _fetchService(
            serviceCode: code,
            nowUtc: nowUtc,
            filterToCopacabana: filterToCopacabana,
          );
          return (vehicles: list, error: null);
        } catch (error) {
          return (vehicles: const <RioLiveVehicle>[], error: error);
        }
      }),
    );

    for (final result in results) {
      if (result.error == null) {
        anySucceeded = true;
        vehicles.addAll(result.vehicles);
      } else {
        lastError = result.error;
      }
    }

    if (!anySucceeded && lastError != null) {
      throw RioSmtrException(
        'Falha ao consultar GPS ao vivo da SMTR Rio: $lastError',
      );
    }

    return vehicles;
  }

  Future<List<RioLiveVehicle>> _fetchService({
    required String serviceCode,
    required DateTime nowUtc,
    required bool filterToCopacabana,
  }) async {
    final mergedById = <String, RioLiveVehicle>{};

    // Query current UTC minute first.
    final currentMinute = _formatUtcMinute(nowUtc);
    final currentList = await _fetchMinute(serviceCode, currentMinute);
    _mergeLatest(mergedById, currentList);

    // At the start of a new UTC minute (< 25s) or if the current bucket is still
    // warming up, merge with the previous completed minute so no buses blink out.
    if (nowUtc.second < 25 || mergedById.isEmpty) {
      final prevMinute = _formatUtcMinute(
        nowUtc.subtract(const Duration(minutes: 1)),
      );
      final prevList = await _fetchMinute(serviceCode, prevMinute);
      _mergeLatest(mergedById, prevList);
    }

    // Final safety fallback to -2 minutes if both recent buckets were empty.
    if (mergedById.isEmpty) {
      final fallbackMinute = _formatUtcMinute(
        nowUtc.subtract(const Duration(minutes: 2)),
      );
      final fallbackList = await _fetchMinute(serviceCode, fallbackMinute);
      _mergeLatest(mergedById, fallbackList);
    }

    final result = mergedById.values.where((vehicle) {
      if (!filterToCopacabana) return true;
      return RioCopacabanaPaths.isInCopacabanaArea(vehicle.position);
    }).toList();

    result.sort((a, b) => a.idVeiculo.compareTo(b.idVeiculo));
    return result;
  }

  Future<List<RioLiveVehicle>> _fetchMinute(
    String serviceCode,
    String minutoUtc,
  ) async {
    final uri = _endpoint.replace(
      queryParameters: {
        'modo': 'onibus',
        'servico': serviceCode,
        'minuto_utc': minutoUtc,
        'limit': '500',
      },
    );

    final response = await _client
        .get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'DeslotaApp/0.1 (Flutter; SMTR Rio GPS client)',
          },
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw RioSmtrException('HTTP ${response.statusCode}');
    }

    return parseResponse(response.body);
  }

  static List<RioLiveVehicle> parseResponse(String responseBody) {
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map<String, dynamic>) return const [];

    final rawData = decoded['data'];
    if (rawData is! List) return const [];

    final vehicles = <RioLiveVehicle>[];
    for (final item in rawData) {
      if (item is! Map<String, dynamic>) continue;

      final idVeiculo = item['id_veiculo']?.toString().trim();
      final servico = item['servico']?.toString().trim();
      final lat = (item['latitude'] as num?)?.toDouble();
      final lng = (item['longitude'] as num?)?.toDouble();
      if (idVeiculo == null ||
          idVeiculo.isEmpty ||
          servico == null ||
          servico.isEmpty ||
          lat == null ||
          lng == null) {
        continue;
      }

      final speedKmh = (item['velocidade'] as num?)?.toDouble() ?? 0.0;
      final bearing = (item['direcao'] as num?)?.toDouble() ?? 0.0;
      final sentido = (item['sentido']?.toString().trim() ?? '').toLowerCase();
      final timestamp =
          DateTime.tryParse(item['datetime']?.toString() ?? '') ??
          DateTime.tryParse(item['datetime_servidor']?.toString() ?? '') ??
          DateTime.now().toUtc();

      vehicles.add(
        RioLiveVehicle(
          idVeiculo: idVeiculo,
          servico: servico,
          sentido: sentido,
          position: LatLng(lat, lng),
          speedKmh: speedKmh < 0 ? 0.0 : speedKmh,
          bearingDegrees: bearing,
          timestamp: timestamp.toUtc(),
        ),
      );
    }

    return vehicles;
  }

  static void _mergeLatest(
    Map<String, RioLiveVehicle> target,
    List<RioLiveVehicle> incoming,
  ) {
    for (final vehicle in incoming) {
      final existing = target[vehicle.idVeiculo];
      if (existing == null || vehicle.timestamp.isAfter(existing.timestamp)) {
        target[vehicle.idVeiculo] = vehicle;
      }
    }
  }

  static String _formatUtcMinute(DateTime utcTime) {
    final y = utcTime.year.toString().padLeft(4, '0');
    final m = utcTime.month.toString().padLeft(2, '0');
    final d = utcTime.day.toString().padLeft(2, '0');
    final hh = utcTime.hour.toString().padLeft(2, '0');
    final mm = utcTime.minute.toString().padLeft(2, '0');
    return '$y-$m-${d}T$hh:$mm:00Z';
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
