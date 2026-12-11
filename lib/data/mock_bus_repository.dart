import '../models/bus_route.dart';
import '../models/city_mode.dart';
import 'recife_route_paths.dart';
import 'rio_copacabana_paths.dart';

class MockBusRepository {
  const MockBusRepository({this.city = TransitCity.recife});

  final TransitCity city;

  List<BusRoute> get routes => switch (city) {
    TransitCity.recife => _recifeRoutes,
    TransitCity.rioCopacabana => _rioCopacabanaRoutes,
  };

  static const List<BusRoute> _recifeRoutes = [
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

  static const List<BusRoute> _rioCopacabanaRoutes = [
    BusRoute(
      name: 'Linha 483',
      origin: 'Penha',
      destination: 'General Osório',
      durationMinutes: 42,
      color: RioCopacabanaPaths.line483Color,
      path: RioCopacabanaPaths.line483,
      stopLocations: RioCopacabanaPaths.copacabanaStopLocations,
      arrivals: [
        BusArrival(
          minutesFromNow: 3,
          occupancy: Occupancy.moderate,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Marcopolo Torino S',
          busNumber: 'B31084',
          passengers: 44,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 9,
          occupancy: Occupancy.full,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Caio Apache VIP',
          busNumber: 'B31020',
          passengers: 63,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 18,
          occupancy: Occupancy.light,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Marcopolo Torino S',
          busNumber: 'B31055',
          passengers: 26,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 29,
          occupancy: Occupancy.moderate,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Neobus Mega Plus',
          busNumber: 'B31004',
          passengers: 48,
          capacity: 72,
        ),
      ],
    ),
    BusRoute(
      name: 'Linha 456',
      origin: 'Norte Shopping',
      destination: 'General Osório',
      durationMinutes: 46,
      color: RioCopacabanaPaths.line456Color,
      path: RioCopacabanaPaths.line456,
      stopLocations: RioCopacabanaPaths.copacabanaStopLocations,
      arrivals: [
        BusArrival(
          minutesFromNow: 5,
          occupancy: Occupancy.light,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Caio Apache VIP',
          busNumber: 'B71007',
          passengers: 28,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 14,
          occupancy: Occupancy.moderate,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Marcopolo Torino S',
          busNumber: 'B71055',
          passengers: 47,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 26,
          occupancy: Occupancy.full,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Neobus Mega Plus',
          busNumber: 'B32668',
          passengers: 65,
          capacity: 72,
        ),
        BusArrival(
          minutesFromNow: 39,
          occupancy: Occupancy.light,
          updated: 'GPS SMTR · Copacabana',
          busName: 'Caio Apache VIP',
          busNumber: 'B71019',
          passengers: 22,
          capacity: 72,
        ),
      ],
    ),
  ];
}
