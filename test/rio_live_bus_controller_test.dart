import 'package:deslota/data/mock_bus_repository.dart';
import 'package:deslota/models/city_mode.dart';
import 'package:deslota/services/rio_live_bus_controller.dart';
import 'package:deslota/services/rio_smtr_bus_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeRioSmtrService extends RioSmtrBusService {
  _FakeRioSmtrService(this.responses);

  final List<List<RioLiveVehicle>> responses;
  bool shouldThrow = false;
  int _index = 0;

  @override
  Future<List<RioLiveVehicle>> fetchVehicles({
    required List<String> serviceCodes,
    bool filterToCopacabana = true,
  }) async {
    if (shouldThrow) {
      throw const RioSmtrException('offline');
    }
    final current = responses[_index.clamp(0, responses.length - 1)];
    _index++;
    return current;
  }
}

void main() {
  group('RioLiveBusController', () {
    test(
      'populates live vehicles, glides smoothly between fixes, preserves user reports, and handles offline errors',
      () async {
        final routes = const MockBusRepository(
          city: TransitCity.rioCopacabana,
        ).routes;

        final now = DateTime.utc(2026, 12, 9, 1, 22, 0);
        final fakeService = _FakeRioSmtrService([
          [
            RioLiveVehicle(
              idVeiculo: 'B31084',
              servico: '483',
              sentido: 'volta',
              position: const LatLng(-22.9720, -43.1870),
              speedKmh: 0.0,
              bearingDegrees: 45,
              timestamp: now.subtract(const Duration(seconds: 10)),
            ),
            RioLiveVehicle(
              idVeiculo: 'B71007',
              servico: '456',
              sentido: 'ida',
              position: const LatLng(-22.9718, -43.1898),
              speedKmh: 28.0,
              bearingDegrees: 200,
              timestamp: now.subtract(const Duration(seconds: 12)),
            ),
          ],
          [
            RioLiveVehicle(
              idVeiculo: 'B31084',
              servico: '483',
              sentido: 'volta',
              position: const LatLng(-22.9700, -43.1850),
              speedKmh: 25.0,
              bearingDegrees: 48,
              timestamp: now,
            ),
            RioLiveVehicle(
              idVeiculo: 'B71007',
              servico: '456',
              sentido: 'ida',
              position: const LatLng(-22.9740, -43.1912),
              speedKmh: 30.0,
              bearingDegrees: 198,
              timestamp: now,
            ),
          ],
        ]);

        final controller = RioLiveBusController(
          routes: routes,
          smtrService: fakeService,
          glideDuration: const Duration(seconds: 2),
          clock: () => now,
        );
        addTearDown(controller.dispose);

        await controller.refreshNow();

        expect(controller.buses, hasLength(2));
        final bus483 = controller.buses.firstWhere(
          (b) => b.busNumber == 'B31084',
        );
        expect(bus483.route.code, equals('483'));
        expect(bus483.isStopped, isTrue); // speedKmh == 0.0
        expect(controller.statusNotice, isNull);

        // User submits passenger report on live vehicle.
        controller.reportPassengers(bus483.id, 21);
        expect(
          controller.buses
              .firstWhere((b) => b.id == bus483.id)
              .passengers,
          equals(21),
        );

        // Second live poll moves B31084 north; glide starts from old position.
        await controller.refreshNow();
        final midCheck0 = controller.buses.firstWhere((b) => b.id == bus483.id);
        expect(midCheck0.passengers, equals(21)); // User report preserved!
        expect(midCheck0.isStopped, isFalse);
        expect(midCheck0.position.latitude, closeTo(-22.9720, 1e-6));

        // Halfway through 2s glide: position is strictly between old and new fix.
        controller.advanceAnimation(const Duration(seconds: 1));
        final midGlide = controller.buses.firstWhere((b) => b.id == bus483.id);
        expect(midGlide.position.latitude, greaterThan(-22.9720));
        expect(midGlide.position.latitude, lessThan(-22.9700));

        // After full glide, bus arrives at the exact new GPS coordinate.
        controller.advanceAnimation(const Duration(seconds: 1));
        final endGlide = controller.buses.firstWhere((b) => b.id == bus483.id);
        expect(endGlide.position.latitude, closeTo(-22.9700, 1e-6));

        // Offline error retains last known buses and exposes statusNotice.
        fakeService.shouldThrow = true;
        await controller.refreshNow();
        expect(controller.buses, hasLength(2));
        expect(controller.statusNotice, isNotNull);
      },
    );
  });
}
