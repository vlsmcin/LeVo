import '../models/bus_route.dart';
import 'recife_route_paths.dart';

class MockBusRepository {
  const MockBusRepository();

  List<BusRoute> get routes => const [
    BusRoute(
      name: 'Linha 207',
      origin: 'Barro',
      destination: 'Macaxeira',
      durationMinutes: 38,
      color: RecifeRoutePaths.line207Color,
      path: RecifeRoutePaths.line207,
      stopLocations: RecifeRoutePaths.line207Stops,
      arrivals: [
        BusArrival(
          minutesFromNow: 4,
          occupancy: Occupancy.full,
          updated: 'há 1 min, 14 relatos',
          busName: 'Marcopolo Torino',
          busNumber: '305-014',
          passengers: 68,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 11,
          occupancy: Occupancy.light,
          updated: 'há 3 min, 9 relatos',
          busName: 'Caio Apache VIP',
          busNumber: '305-022',
          passengers: 31,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 23,
          occupancy: Occupancy.moderate,
          updated: 'há 2 min, 6 relatos',
          busName: 'Marcopolo Torino',
          busNumber: '305-009',
          passengers: 49,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 36,
          occupancy: Occupancy.intense,
          updated: 'há 4 min, 11 relatos',
          busName: 'Caio Apache VIP',
          busNumber: '305-018',
          passengers: 76,
          capacity: 72,
        ),
      ],
    ),
    BusRoute(
      name: 'Linha 522',
      origin: 'Dois Irmãos',
      destination: 'Centro',
      durationMinutes: 30,
      color: RecifeRoutePaths.line522Color,
      path: RecifeRoutePaths.line522,
      stopLocations: RecifeRoutePaths.line522Stops,
      arrivals: [
        BusArrival(
          minutesFromNow: 6,
          occupancy: Occupancy.light,
          updated: 'há 1 min, 8 relatos',
          busName: 'Neobus Mega',
          busNumber: '220-007',
          passengers: 24,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 16,
          occupancy: Occupancy.moderate,
          updated: 'há 3 min, 6 relatos',
          busName: 'Marcopolo Torino',
          busNumber: '220-013',
          passengers: 44,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 28,
          occupancy: Occupancy.full,
          updated: 'há 2 min, 9 relatos',
          busName: 'Caio Apache VIP',
          busNumber: '220-021',
          passengers: 64,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 42,
          occupancy: Occupancy.light,
          updated: 'há 8 min, 2 relatos',
          busName: 'Marcopolo Torino',
          busNumber: '220-004',
          passengers: 19,
          capacity: 72,
        ),
      ],
    ),
  ];
}
