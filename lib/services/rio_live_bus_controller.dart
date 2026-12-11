import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/simulated_bus.dart';
import 'bus_fleet_controller.dart';
import 'rio_smtr_bus_service.dart';

/// Live GPS fleet controller for Rio de Janeiro (Copacabana) backed by SMTR.
///
/// Polls real vehicle positions periodically and smoothly interpolates markers
/// between consecutive GPS fixes while maintaining simulated/crowdsourced
/// passenger counts per vehicle.
class RioLiveBusController extends BusFleetController {
  RioLiveBusController({
    required List<BusRoute> routes,
    RioSmtrBusService? smtrService,
    this.pollInterval = const Duration(seconds: 15),
    this.glideDuration = const Duration(milliseconds: 2500),
    this.animationTick = const Duration(milliseconds: 100),
    DateTime Function()? clock,
  }) : _routesByCode = {for (final route in routes) route.code: route},
       _smtrService = smtrService ?? RioSmtrBusService(),
       _ownsService = smtrService == null,
       _clock = clock ?? DateTime.now;

  static const int _defaultCapacity = 72;
  static const List<String> _busModels = [
    'Marcopolo Torino S',
    'Caio Apache VIP',
    'Neobus Mega Plus',
  ];

  final Map<String, BusRoute> _routesByCode;
  final RioSmtrBusService _smtrService;
  final bool _ownsService;
  final Duration pollInterval;
  final Duration glideDuration;
  final Duration animationTick;
  final DateTime Function() _clock;

  final Map<String, _LiveVehicleState> _vehiclesById = {};
  List<SimulatedBus> _buses = const [];

  Timer? _pollTimer;
  Timer? _animationTimer;
  bool _isRunning = false;
  bool _isLoadingLive = false;
  bool _isDisposed = false;
  String? _statusNotice;
  DateTime? _lastSyncAt;
  int _pollCounter = 0;

  @override
  List<SimulatedBus> get buses => _buses;

  @override
  bool get isRunning => _isRunning;

  @override
  bool get isLiveGps => true;

  @override
  bool get isLoadingLive => _isLoadingLive;

  @override
  String? get statusNotice => _statusNotice;

  @override
  DateTime? get lastSyncAt => _lastSyncAt;

  @override
  void start() {
    if (_isRunning || _isDisposed) return;
    _isRunning = true;
    unawaited(refreshNow());
    _pollTimer = Timer.periodic(pollInterval, (_) {
      unawaited(refreshNow());
    });
  }

  @override
  void stop() {
    _isRunning = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _stopAnimationTimer();
  }

  @override
  Future<void> refreshNow() async {
    if (_isDisposed || _isLoadingLive) return;
    _isLoadingLive = true;
    notifyListeners();

    try {
      final liveVehicles = await _smtrService.fetchVehicles(
        serviceCodes: _routesByCode.keys.toList(),
        filterToCopacabana: true,
      );
      if (_isDisposed) return;

      _pollCounter++;
      _applySnapshot(liveVehicles);
      _lastSyncAt = _clock();
      _statusNotice = liveVehicles.isEmpty
          ? 'Nenhum ônibus ${_routesByCode.keys.join('/')} em Copacabana agora'
          : null;
    } catch (_) {
      if (_isDisposed) return;
      _statusNotice = 'Sem conexão com GPS do Rio (SMTR)';
    } finally {
      if (!_isDisposed) {
        _isLoadingLive = false;
        notifyListeners();
      }
    }
  }

  void _applySnapshot(List<RioLiveVehicle> incoming) {
    final nowUtc = _clock().toUtc();
    final activeIds = <String>{};
    var needsGlide = false;
    final glideSeconds =
        glideDuration.inMicroseconds / Duration.microsecondsPerSecond;

    for (final vehicle in incoming) {
      final route = _routesByCode[vehicle.servico];
      if (route == null) continue;

      final busId = '${route.code}_${vehicle.idVeiculo}';
      activeIds.add(busId);

      final isStoppedNow = vehicle.speedKmh <= 1.0;
      final existing = _vehiclesById[busId];

      if (existing == null) {
        final hash = _stableHash(vehicle.idVeiculo);
        final initialPassengers = 16 + (hash % 53); // 16..68 realistic baseline
        _vehiclesById[busId] = _LiveVehicleState(
          id: busId,
          route: route,
          busName: _busModels[hash % _busModels.length],
          busNumber: vehicle.idVeiculo,
          fromPosition: vehicle.position,
          toPosition: vehicle.position,
          currentPosition: vehicle.position,
          bearingDegrees: vehicle.bearingDegrees,
          speedKmh: vehicle.speedKmh,
          direction: vehicle.sentido == 'volta' ? -1 : 1,
          passengers: initialPassengers,
          capacity: _defaultCapacity,
          lastGpsTimestamp: vehicle.timestamp,
          elapsedSeconds: glideSeconds,
          glideSeconds: glideSeconds,
          hasUserReport: false,
          wasStopped: isStoppedNow,
        );
      } else {
        final moved =
            existing.toPosition.latitude != vehicle.position.latitude ||
            existing.toPosition.longitude != vehicle.position.longitude;
        var nextPassengers = existing.passengers;

        // Gently fluctuate occupancy when a live bus stops (unless user reported).
        if (!existing.hasUserReport && isStoppedNow && !existing.wasStopped) {
          final hash = _stableHash('${vehicle.idVeiculo}_$_pollCounter');
          final delta = (hash % 7) - 3; // -3..+3
          nextPassengers = (existing.passengers + delta).clamp(
            6,
            existing.capacity + 6,
          );
        }

        existing
          ..fromPosition = existing.currentPosition
          ..toPosition = vehicle.position
          ..bearingDegrees = vehicle.bearingDegrees
          ..speedKmh = vehicle.speedKmh
          ..direction = vehicle.sentido == 'volta' ? -1 : 1
          ..passengers = nextPassengers
          ..lastGpsTimestamp = vehicle.timestamp
          ..wasStopped = isStoppedNow
          ..elapsedSeconds = moved && glideSeconds > 0 ? 0.0 : glideSeconds
          ..glideSeconds = glideSeconds;

        if (!moved || glideSeconds <= 0) {
          existing.currentPosition = vehicle.position;
        } else {
          needsGlide = true;
        }
      }
    }

    // Remove vehicles that left Copacabana on a non-empty snapshot.
    if (incoming.isNotEmpty) {
      _vehiclesById.removeWhere((id, _) => !activeIds.contains(id));
    }

    _rebuildBuses(nowUtc);

    if (needsGlide && _isRunning) {
      _startAnimationTimer();
    } else if (!needsGlide) {
      _stopAnimationTimer();
    }
  }

  /// Advances smooth GPS glide interpolation by [dt]. Exposed for tests.
  void advanceAnimation(Duration dt) {
    final dtSeconds = dt.inMicroseconds / Duration.microsecondsPerSecond;
    if (dtSeconds <= 0 || _vehiclesById.isEmpty) return;

    var anyAnimating = false;
    for (final state in _vehiclesById.values) {
      if (state.elapsedSeconds < state.glideSeconds && state.glideSeconds > 0) {
        state.elapsedSeconds = math.min(
          state.glideSeconds,
          state.elapsedSeconds + dtSeconds,
        );
        final rawT = (state.elapsedSeconds / state.glideSeconds).clamp(
          0.0,
          1.0,
        );
        // Ease-out cubic glide for natural motion between GPS updates.
        final eased = 1.0 - math.pow(1.0 - rawT, 3).toDouble();
        state.currentPosition = LatLng(
          state.fromPosition.latitude +
              (state.toPosition.latitude - state.fromPosition.latitude) * eased,
          state.fromPosition.longitude +
              (state.toPosition.longitude - state.fromPosition.longitude) *
                  eased,
        );
        if (state.elapsedSeconds < state.glideSeconds) {
          anyAnimating = true;
        }
      }
    }

    _rebuildBuses(_clock().toUtc());
    notifyListeners();

    if (!anyAnimating) {
      _stopAnimationTimer();
    }
  }

  void _startAnimationTimer() {
    if (_animationTimer?.isActive ?? false) return;
    _animationTimer = Timer.periodic(animationTick, (_) {
      advanceAnimation(animationTick);
    });
  }

  void _stopAnimationTimer() {
    _animationTimer?.cancel();
    _animationTimer = null;
  }

  void _rebuildBuses(DateTime nowUtc) {
    final list =
        _vehiclesById.values
            .map(
              (state) => SimulatedBus(
                id: state.id,
                route: state.route,
                busName: state.busName,
                busNumber: state.busNumber,
                passengers: state.passengers,
                capacity: state.capacity,
                progress: 0.5,
                direction: state.direction,
                position: state.currentPosition,
                bearingDegrees: state.bearingDegrees,
                speedMetersPerSecond: state.speedKmh / 3.6,
                minutesFromNow: 3,
                updated: state.hasUserReport
                    ? 'GPS ao vivo · seu relato'
                    : _formatGpsAge(nowUtc, state.lastGpsTimestamp),
                dwellRemainingSeconds: state.speedKmh <= 1.0 ? 1.0 : 0.0,
                hasUserReport: state.hasUserReport,
              ),
            )
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));

    _buses = List<SimulatedBus>.unmodifiable(list);
  }

  @override
  void reportPassengers(String busId, int passengers) {
    final clamped = passengers.clamp(0, 150);
    final state = _vehiclesById[busId];
    if (state == null) return;
    state
      ..passengers = clamped
      ..hasUserReport = true;
    _rebuildBuses(_clock().toUtc());
    notifyListeners();
  }

  @override
  void reportPassengersByNumber(String busNumber, int passengers) {
    final clamped = passengers.clamp(0, 150);
    var changed = false;
    for (final state in _vehiclesById.values) {
      if (state.busNumber == busNumber) {
        state
          ..passengers = clamped
          ..hasUserReport = true;
        changed = true;
      }
    }
    if (changed) {
      _rebuildBuses(_clock().toUtc());
      notifyListeners();
    }
  }

  static String _formatGpsAge(DateTime nowUtc, DateTime gpsUtc) {
    final diffSeconds = math.max(0, nowUtc.difference(gpsUtc).inSeconds);
    if (diffSeconds < 15) return 'GPS ao vivo · agora';
    if (diffSeconds < 60) return 'GPS ao vivo · há ${diffSeconds}s';
    final minutes = diffSeconds ~/ 60;
    return 'GPS ao vivo · há $minutes min';
  }

  static int _stableHash(String input) {
    var hash = 5381;
    for (final unit in input.codeUnits) {
      hash = ((hash * 33) ^ unit) & 0x7fffffff;
    }
    return hash;
  }

  @override
  void dispose() {
    _isDisposed = true;
    stop();
    if (_ownsService) {
      _smtrService.dispose();
    }
    super.dispose();
  }
}

class _LiveVehicleState {
  _LiveVehicleState({
    required this.id,
    required this.route,
    required this.busName,
    required this.busNumber,
    required this.fromPosition,
    required this.toPosition,
    required this.currentPosition,
    required this.bearingDegrees,
    required this.speedKmh,
    required this.direction,
    required this.passengers,
    required this.capacity,
    required this.lastGpsTimestamp,
    required this.elapsedSeconds,
    required this.glideSeconds,
    required this.hasUserReport,
    required this.wasStopped,
  });

  final String id;
  final BusRoute route;
  final String busName;
  final String busNumber;
  LatLng fromPosition;
  LatLng toPosition;
  LatLng currentPosition;
  double bearingDegrees;
  double speedKmh;
  int direction;
  int passengers;
  final int capacity;
  DateTime lastGpsTimestamp;
  double elapsedSeconds;
  double glideSeconds;
  bool hasUserReport;
  bool wasStopped;
}
