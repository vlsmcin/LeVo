import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:levo/models/city_mode.dart';
import 'package:levo/models/community_alert.dart';
import 'package:levo/services/community_alerts_controller.dart';

void main() {
  group('CommunityAlertsController', () {
    test('seeds initial Waze-style road and bus alerts for Recife and Rio', () {
      final fixedNow = DateTime(2026, 12, 11, 23, 0);
      final controller = CommunityAlertsController(clock: () => fixedNow);

      expect(
        controller.roadAlertsForCity(TransitCity.recife),
        isNotEmpty,
      );
      expect(
        controller.roadAlertsForCity(TransitCity.rioCopacabana),
        isNotEmpty,
      );
      expect(
        controller.busAlertsForBus(TransitCity.recife, '032-021'),
        isNotEmpty,
      );
    });

    test('adds, confirms, and dismisses road warnings', () {
      var now = DateTime(2026, 12, 11, 23, 0);
      final controller = CommunityAlertsController(
        seedInitialAlerts: false,
        clock: () => now,
      );

      final created = controller.addRoadAlert(
        city: TransitCity.recife,
        type: RoadAlertType.roadwork,
        location: const LatLng(-8.0633, -34.8737),
        streetLabel: 'Rua Madre de Deus · Porto Digital',
        note: 'Faixa interditada por obra',
      );

      expect(created.isMine, isTrue);
      expect(created.reporterName, equals('Você'));
      expect(created.confirmations, equals(1));
      expect(created.confirmedByMe, isTrue);
      expect(created.timeAgoLabel(now), equals('agora'));

      now = now.add(const Duration(minutes: 7));
      expect(created.timeAgoLabel(now), equals('há 7 min'));

      // Simulate confirming an alert reported by another user.
      final seeded = CommunityAlertsController(clock: () => now);
      final otherAlert = seeded.roadAlertsForCity(TransitCity.recife).first;
      final beforeCount = otherAlert.confirmations;

      seeded.toggleConfirmRoadAlert(otherAlert.id);
      expect(
        seeded.roadAlertById(otherAlert.id)!.confirmations,
        equals(beforeCount + 1),
      );
      expect(seeded.roadAlertById(otherAlert.id)!.confirmedByMe, isTrue);

      // Toggling again removes user's confirmation.
      seeded.toggleConfirmRoadAlert(otherAlert.id);
      expect(
        seeded.roadAlertById(otherAlert.id)!.confirmations,
        equals(beforeCount),
      );

      // Dismissing ("Não está mais") removes the alert from the map.
      controller.dismissRoadAlert(created.id);
      expect(controller.roadAlertsForCity(TransitCity.recife), isEmpty);
    });

    test('adds bus alerts, prioritizes highest severity, reinforces duplicates, and resolves', () {
      final now = DateTime(2026, 12, 11, 23, 15);
      final controller = CommunityAlertsController(
        seedInitialAlerts: false,
        clock: () => now,
      );

      final dirtyAlert = controller.addBusAlert(
        city: TransitCity.recife,
        busNumber: '107-014',
        routeCode: '107',
        type: BusAlertType.dirty,
        note: 'Lixo nos bancos traseiros',
      );
      expect(dirtyAlert.type, equals(BusAlertType.dirty));
      expect(
        controller.primaryAlertForBus(TransitCity.recife, '107-014')!.type,
        equals(BusAlertType.dirty),
      );

      // Adding a higher-severity 'broken' alert makes it the primary map badge alert.
      final brokenAlert = controller.addBusAlert(
        city: TransitCity.recife,
        busNumber: '107-014',
        routeCode: '107',
        type: BusAlertType.broken,
        note: 'Ônibus parado com pneu furado',
      );
      expect(
        controller.busAlertsForBus(TransitCity.recife, '107-014'),
        hasLength(2),
      );
      expect(
        controller.primaryAlertForBus(TransitCity.recife, '107-014')!.id,
        equals(brokenAlert.id),
      );

      // Resolving the broken alert leaves the dirty alert active.
      controller.resolveBusAlert(brokenAlert.id);
      final remaining = controller.busAlertsForBus(
        TransitCity.recife,
        '107-014',
      );
      expect(remaining, hasLength(1));
      expect(remaining.single.id, equals(dirtyAlert.id));
    });
  });
}
