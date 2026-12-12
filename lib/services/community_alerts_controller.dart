import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/city_mode.dart';
import '../models/community_alert.dart';

/// Waze-style community alerts store managing both road/corridor hazards
/// ([RoadAlert]) and vehicle-specific condition reports ([BusAlert]).
class CommunityAlertsController extends ChangeNotifier {
  CommunityAlertsController({
    bool seedInitialAlerts = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (seedInitialAlerts) {
      _seedCommunityReports();
    }
  }

  final DateTime Function() _clock;
  final List<RoadAlert> _roadAlerts = [];
  final List<BusAlert> _busAlerts = [];
  int _nextId = 1;

  DateTime get now => _clock();

  List<RoadAlert> get allRoadAlerts => List<RoadAlert>.unmodifiable(_roadAlerts);

  List<BusAlert> get allBusAlerts => List<BusAlert>.unmodifiable(_busAlerts);

  List<RoadAlert> roadAlertsForCity(TransitCity city) => _roadAlerts
      .where((alert) => alert.city == city)
      .toList(growable: false);

  RoadAlert? roadAlertById(String id) {
    for (final alert in _roadAlerts) {
      if (alert.id == id) return alert;
    }
    return null;
  }

  List<BusAlert> busAlertsForBus(TransitCity city, String busNumber) {
    final matches = _busAlerts
        .where((a) => a.city == city && a.busNumber == busNumber)
        .toList();
    matches.sort((a, b) {
      final severityCmp = b.type.severity.compareTo(a.type.severity);
      if (severityCmp != 0) return severityCmp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return matches;
  }

  BusAlert? primaryAlertForBus(TransitCity city, String busNumber) {
    final alerts = busAlertsForBus(city, busNumber);
    return alerts.isEmpty ? null : alerts.first;
  }

  RoadAlert addRoadAlert({
    required TransitCity city,
    required RoadAlertType type,
    required LatLng location,
    required String streetLabel,
    String? note,
  }) {
    final trimmedNote = note?.trim();
    final created = RoadAlert(
      id: 'road_alert_${_nextId++}',
      city: city,
      type: type,
      location: location,
      streetLabel: streetLabel.trim().isEmpty
          ? 'Via marcada no mapa'
          : streetLabel.trim(),
      note: (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
      reporterName: 'Você',
      createdAt: _clock(),
      confirmations: 1,
      confirmedByMe: true,
      isMine: true,
    );
    _roadAlerts.insert(0, created);
    notifyListeners();
    return created;
  }

  void toggleConfirmRoadAlert(String alertId) {
    for (var i = 0; i < _roadAlerts.length; i++) {
      final current = _roadAlerts[i];
      if (current.id != alertId) continue;
      final nextConfirmed = !current.confirmedByMe;
      final nextCount = nextConfirmed
          ? current.confirmations + 1
          : (current.confirmations > 1 ? current.confirmations - 1 : 1);
      _roadAlerts[i] = current.copyWith(
        confirmedByMe: nextConfirmed,
        confirmations: nextCount,
      );
      notifyListeners();
      return;
    }
  }

  void dismissRoadAlert(String alertId) {
    final before = _roadAlerts.length;
    _roadAlerts.removeWhere((alert) => alert.id == alertId);
    if (_roadAlerts.length != before) {
      notifyListeners();
    }
  }

  BusAlert addBusAlert({
    required TransitCity city,
    required String busNumber,
    required String routeCode,
    required BusAlertType type,
    String? note,
  }) {
    final trimmedNote = note?.trim();
    final cleanNote =
        (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote;

    // If an active report of the same type already exists on this bus (except
    // distinct 'other' notes), reinforce it Waze-style instead of duplicating.
    if (type != BusAlertType.other || cleanNote == null) {
      for (var i = 0; i < _busAlerts.length; i++) {
        final existing = _busAlerts[i];
        if (existing.city == city &&
            existing.busNumber == busNumber &&
            existing.type == type) {
          final updated = existing.copyWith(
            confirmations: existing.confirmedByMe
                ? existing.confirmations
                : existing.confirmations + 1,
            confirmedByMe: true,
            note: cleanNote ?? existing.note,
          );
          _busAlerts[i] = updated;
          notifyListeners();
          return updated;
        }
      }
    }

    final created = BusAlert(
      id: 'bus_alert_${_nextId++}',
      city: city,
      busNumber: busNumber,
      routeCode: routeCode,
      type: type,
      note: cleanNote,
      reporterName: 'Você',
      createdAt: _clock(),
      confirmations: 1,
      confirmedByMe: true,
      isMine: true,
    );
    _busAlerts.insert(0, created);
    notifyListeners();
    return created;
  }

  void toggleConfirmBusAlert(String alertId) {
    for (var i = 0; i < _busAlerts.length; i++) {
      final current = _busAlerts[i];
      if (current.id != alertId) continue;
      final nextConfirmed = !current.confirmedByMe;
      final nextCount = nextConfirmed
          ? current.confirmations + 1
          : (current.confirmations > 1 ? current.confirmations - 1 : 1);
      _busAlerts[i] = current.copyWith(
        confirmedByMe: nextConfirmed,
        confirmations: nextCount,
      );
      notifyListeners();
      return;
    }
  }

  void resolveBusAlert(String alertId) {
    final before = _busAlerts.length;
    _busAlerts.removeWhere((alert) => alert.id == alertId);
    if (_busAlerts.length != before) {
      notifyListeners();
    }
  }

  void _seedCommunityReports() {
    final baseTime = _clock();

    // Seed Recife community road warnings along Linha 107 / Linha 032 corridors.
    _roadAlerts.addAll([
      RoadAlert(
        id: 'seed_road_recife_1',
        city: TransitCity.recife,
        type: RoadAlertType.trafficJam,
        location: const LatLng(-8.0659, -34.8772),
        streetLabel: 'Av. Martins de Barros · Ponte Maurício de Nassau',
        note: 'Faixa lenta sentido Bairro do Recife',
        reporterName: 'Mariana S.',
        createdAt: baseTime.subtract(const Duration(minutes: 6)),
        confirmations: 5,
      ),
      RoadAlert(
        id: 'seed_road_recife_2',
        city: TransitCity.recife,
        type: RoadAlertType.roadwork,
        location: const LatLng(-8.0579, -34.8723),
        streetLabel: 'Cais do Apolo · Próx. CESAR School',
        note: 'Meia pista em manutenção, ônibus desviando devagar',
        reporterName: 'Rafael M.',
        createdAt: baseTime.subtract(const Duration(minutes: 14)),
        confirmations: 3,
      ),
      // Seed Rio · Copacabana community road warnings along BRS corridors.
      RoadAlert(
        id: 'seed_road_rio_1',
        city: TransitCity.rioCopacabana,
        type: RoadAlertType.trafficJam,
        location: const LatLng(-22.9683, -43.1852),
        streetLabel: 'Rua Barata Ribeiro · Cardeal Arcoverde',
        note: 'Retenção na faixa BRS sentido Ipanema',
        reporterName: 'Juliana C.',
        createdAt: baseTime.subtract(const Duration(minutes: 5)),
        confirmations: 6,
      ),
      RoadAlert(
        id: 'seed_road_rio_2',
        city: TransitCity.rioCopacabana,
        type: RoadAlertType.hazard,
        location: const LatLng(-22.9756, -43.1899),
        streetLabel: 'Av. N. Sra. de Copacabana · Posto 5',
        note: 'Caminhão de entrega ocupando faixa da direita',
        reporterName: 'Bruno T.',
        createdAt: baseTime.subtract(const Duration(minutes: 11)),
        confirmations: 4,
      ),
    ]);

    // Seed community bus condition reports on simulated / fallback vehicles.
    _busAlerts.addAll([
      BusAlert(
        id: 'seed_bus_recife_1',
        city: TransitCity.recife,
        busNumber: '107-009',
        routeCode: '107',
        type: BusAlertType.noAc,
        note: 'Ar-condicionado desligado desde o TI Recife',
        reporterName: 'Lucas P.',
        createdAt: baseTime.subtract(const Duration(minutes: 4)),
        confirmations: 4,
      ),
      BusAlert(
        id: 'seed_bus_recife_2',
        city: TransitCity.recife,
        busNumber: '032-021',
        routeCode: '032',
        type: BusAlertType.dirty,
        note: 'Piso molhado e lixo perto da porta traseira',
        reporterName: 'Camila R.',
        createdAt: baseTime.subtract(const Duration(minutes: 9)),
        confirmations: 3,
      ),
      BusAlert(
        id: 'seed_bus_rio_1',
        city: TransitCity.rioCopacabana,
        busNumber: 'B31020',
        routeCode: '483',
        type: BusAlertType.noAc,
        note: 'Ar fraco e janelas travadas',
        reporterName: 'Pedro H.',
        createdAt: baseTime.subtract(const Duration(minutes: 7)),
        confirmations: 3,
      ),
    ]);
  }
}
