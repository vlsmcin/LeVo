import 'package:flutter/foundation.dart';

import '../models/simulated_bus.dart';

/// Unified fleet state contract for both simulated fleets (Recife) and live
/// real-time GPS fleets (Rio de Janeiro / Copacabana).
abstract class BusFleetController extends ChangeNotifier {
  List<SimulatedBus> get buses;

  bool get isRunning;

  bool get isLiveGps;

  bool get isLoadingLive => false;

  String? get statusNotice => null;

  DateTime? get lastSyncAt => null;

  void start();

  void stop();

  Future<void> refreshNow() async {}

  void reportPassengers(String busId, int passengers);

  void reportPassengersByNumber(String busNumber, int passengers);
}
