import '../models/bus_route.dart';

class MockBusRepository {
  const MockBusRepository();

  List<BusRoute> get routes => const [
        BusRoute(
          name: 'Linha 305',
          origin: 'Terminal Centro',
          destination: 'Campus Universitário',
          durationMinutes: 38,
          arrivals: [
            BusArrival(minutesFromNow: 4, occupancy: Occupancy.full, updated: 'há 1 min, 14 relatos'),
            BusArrival(minutesFromNow: 11, occupancy: Occupancy.light, updated: 'há 3 min, 9 relatos'),
            BusArrival(minutesFromNow: 23, occupancy: Occupancy.moderate, updated: 'há 2 min, 6 relatos'),
            BusArrival(minutesFromNow: 36, occupancy: Occupancy.light, updated: 'há 7 min, 3 relatos'),
          ],
        ),
        BusRoute(
          name: 'Linha 412',
          origin: 'Bairro Jardim',
          destination: 'Zona Industrial',
          durationMinutes: 45,
          arrivals: [
            BusArrival(minutesFromNow: 3, occupancy: Occupancy.full, updated: 'há 2 min, 11 relatos'),
            BusArrival(minutesFromNow: 14, occupancy: Occupancy.full, updated: 'há 5 min, 7 relatos'),
            BusArrival(minutesFromNow: 30, occupancy: Occupancy.light, updated: 'há 4 min, 5 relatos'),
            BusArrival(minutesFromNow: 47, occupancy: Occupancy.moderate, updated: 'há 9 min, 2 relatos'),
          ],
        ),
        BusRoute(
          name: 'Linha 220',
          origin: 'Estação Norte',
          destination: 'Centro',
          durationMinutes: 30,
          arrivals: [
            BusArrival(minutesFromNow: 6, occupancy: Occupancy.light, updated: 'há 1 min, 8 relatos'),
            BusArrival(minutesFromNow: 16, occupancy: Occupancy.moderate, updated: 'há 3 min, 6 relatos'),
            BusArrival(minutesFromNow: 28, occupancy: Occupancy.light, updated: 'há 6 min, 4 relatos'),
            BusArrival(minutesFromNow: 42, occupancy: Occupancy.light, updated: 'há 8 min, 2 relatos'),
          ],
        ),
        BusRoute(
          name: 'Linha 118',
          origin: 'Vila Nova',
          destination: 'Hospital Municipal',
          durationMinutes: 26,
          arrivals: [
            BusArrival(minutesFromNow: 2, occupancy: Occupancy.moderate, updated: 'há 1 min, 12 relatos'),
            BusArrival(minutesFromNow: 10, occupancy: Occupancy.light, updated: 'há 2 min, 10 relatos'),
            BusArrival(minutesFromNow: 19, occupancy: Occupancy.light, updated: 'há 4 min, 7 relatos'),
            BusArrival(minutesFromNow: 34, occupancy: Occupancy.full, updated: 'há 6 min, 3 relatos'),
          ],
        ),
        BusRoute(
          name: 'Linha 507',
          origin: 'Parque das Flores',
          destination: 'Rodoviária',
          durationMinutes: 52,
          arrivals: [
            BusArrival(minutesFromNow: 8, occupancy: Occupancy.intense, updated: 'há 2 min, 18 relatos'),
            BusArrival(minutesFromNow: 20, occupancy: Occupancy.full, updated: 'há 3 min, 13 relatos'),
            BusArrival(minutesFromNow: 33, occupancy: Occupancy.moderate, updated: 'há 5 min, 9 relatos'),
            BusArrival(minutesFromNow: 49, occupancy: Occupancy.light, updated: 'há 8 min, 4 relatos'),
          ],
        ),
        BusRoute(
          name: 'Linha 631',
          origin: 'Terminal Sul',
          destination: 'Aeroporto',
          durationMinutes: 41,
          arrivals: [
            BusArrival(minutesFromNow: 5, occupancy: Occupancy.light, updated: 'há 1 min, 6 relatos'),
            BusArrival(minutesFromNow: 17, occupancy: Occupancy.light, updated: 'há 4 min, 5 relatos'),
            BusArrival(minutesFromNow: 29, occupancy: Occupancy.moderate, updated: 'há 5 min, 4 relatos'),
            BusArrival(minutesFromNow: 44, occupancy: Occupancy.full, updated: 'há 7 min, 2 relatos'),
          ],
        ),
      ];
}
