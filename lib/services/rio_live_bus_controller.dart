import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/bus_route.dart';
import '../models/simulated_bus.dart';
import 'bus_fleet_controller.dart';
import 'rio_smtr_bus_service.dart';
import 'route_polyline_index.dart';

/// Live GPS fleet controller for Rio de Janeiro (Copacabana) backed by SMTR.
///
/// Features:
/// - **Route-snapping guardrail**: Snaps noisy urban-canyon GPS pings onto the
///   corresponding route polyline (respecting `ida` vs `volta` one-way legs)
///   and rejects extreme off-corridor GPS spikes.
/// - **1D Smart Walk (dead-reckoning)**: Keeps moving buses walking smoothly
///   along the street polyline between 15-second polls using damped API speed,
///   reconciling smoothly onto the actual new GPS position on each poll without
///   reversing backwards on one-way avenues.
/// - **Lightweight execution**: Uses a `400 ms` (~2.5 Hz) ticker with a `1.5 m`
///   movement gate and auto-sleeps whenever all vehicles are stationary.
class RioLiveBusController extends BusFleetController {
  RioLiveBusController({
    required List<BusRoute> routes,
    RioSmtrBusService? smtrService,
    this.pollInterval = const Duration(seconds: 15),
    this.glideDuration = const Duration(milliseconds: 3500),
    this.animationTick = const Duration(milliseconds: 400),
    this.maxSnapDistanceMeters = 450.0,
    this.maxWalkAheadMeters = 180.0,
    this.minNotifyMoveMeters = 1.5,
    DateTime Function()? clock,
  }) : _routesByCode = {for (final route in routes) route.code: route},
       _indicesByCode = {
         for (final route in routes)
           if (route.hasPath) route.code: RoutePolylineIndex.fromRoute(route),
       },
       _smtrService = smtrService ?? RioSmtrBusService(),
       _ownsService = smtrService == null,
       _clock = clock ?? DateTime.now;

  static const int _defaultCapacity = 72;
  static const double _stoppedThresholdKmh = 1.8;
  static const double _walkDampingFactor = 0.85;
  static const double _maxHoldOvershootMeters = 90.0;
  static const double _teleportThresholdMeters = 600.0;

  static const List<String> _busModels = [
    'Marcopolo Torino S',
    'Caio Apache VIP',
    'Neobus Mega Plus',
  ];

  final Map<String, BusRoute> _routesByCode;
  final Map<String, RoutePolylineIndex> _indicesByCode;
  final RioSmtrBusService _smtrService;
  final bool _ownsService;
  final Duration pollInterval;

  /// Smooth catch-up window when reconciling rendered walk position to a new
  /// API GPS fix.
  final Duration glideDuration;

  /// Lightweight tick interval for 1D polyline smart-walk (`400 ms` = 2.5 Hz).
  final Duration animationTick;

  /// Maximum perpendicular distance (meters) before an off-route GPS ping is
  /// treated as a severe outlier spike.
  final double maxSnapDistanceMeters;

  /// Maximum dead-reckoning distance (meters) a bus may walk past its last
  /// confirmed GPS fix without receiving a newer timestamp.
  final double maxWalkAheadMeters;

  /// Minimum movement threshold (meters) required on a tick before rebuilding
  /// [buses] and notifying listeners.
  final double minNotifyMoveMeters;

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

  /// Exposes precomputed polyline index for [routeCode] (shared with ETA calc).
  RoutePolylineIndex? polylineIndexFor(String routeCode) =>
      _indicesByCode[routeCode];

  @override
  void start() {
    if (_isRunning || _isDisposed) return;
    _isRunning = true;
    if (_hasActiveMotion) {
      _startAnimationTimer();
    }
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
    final reconcileSeconds = math.max(
      0.0,
      glideDuration.inMicroseconds / Duration.microsecondsPerSecond,
    );

    for (final vehicle in incoming) {
      final route = _routesByCode[vehicle.servico];
      if (route == null) continue;

      final busId = '${route.code}_${vehicle.idVeiculo}';
      activeIds.add(busId);

      final index = _indicesByCode[route.code];
      final isStoppedNow = vehicle.speedKmh <= _stoppedThresholdKmh;
      final walkSpeedMps = isStoppedNow
          ? 0.0
          : ((vehicle.speedKmh / 3.6) * _walkDampingFactor).clamp(2.2, 9.5);
      final direction = vehicle.sentido == 'volta' ? -1 : 1;
      final existing = _vehiclesById[busId];

      // Fallback if route has no polyline geometry.
      if (index == null || index.totalMeters <= 0) {
        _applyUnindexedVehicle(
          busId: busId,
          route: route,
          vehicle: vehicle,
          existing: existing,
          isStoppedNow: isStoppedNow,
          direction: direction,
        );
        continue;
      }

      final snap = index.snap(
        vehicle.position,
        bearingDegrees: isStoppedNow ? null : vehicle.bearingDegrees,
        sentido: vehicle.sentido,
        previousMeters: existing?.renderMeters,
        isOneWayLoop: route.isOneWayLoop,
      );

      if (existing == null) {
        final hash = _stableHash(vehicle.idVeiculo);
        final initialPassengers = 16 + (hash % 53);
        final sample = index.sampleMeters(
          snap.arcMeters,
          direction: direction,
          wrapLoop: route.isOneWayLoop,
        );

        _vehiclesById[busId] = _LiveVehicleState(
          id: busId,
          route: route,
          busName: _busModels[hash % _busModels.length],
          busNumber: vehicle.idVeiculo,
          renderMeters: snap.arcMeters,
          apiMeters: snap.arcMeters,
          totalMeters: index.totalMeters,
          currentPosition: sample.position,
          bearingDegrees: sample.bearingDegrees,
          speedKmh: vehicle.speedKmh,
          walkSpeedMps: walkSpeedMps,
          walkedAheadMeters: 0.0,
          holdMeters: 0.0,
          reconcileOffsetMeters: 0.0,
          reconcileRemainingSeconds: 0.0,
          unnotifiedMoveMeters: 0.0,
          direction: direction,
          passengers: initialPassengers,
          capacity: _defaultCapacity,
          lastGpsTimestamp: vehicle.timestamp,
          hasUserReport: false,
          wasStopped: isStoppedNow,
        );
        continue;
      }

      var nextPassengers = existing.passengers;
      if (!existing.hasUserReport && isStoppedNow && !existing.wasStopped) {
        final hash = _stableHash('${vehicle.idVeiculo}_$_pollCounter');
        final delta = (hash % 7) - 3;
        nextPassengers = (existing.passengers + delta).clamp(
          6,
          existing.capacity + 6,
        );
      }

      // Guardrail: reject extreme off-corridor GPS spikes for an established bus.
      if (snap.perpendicularDistanceMeters > maxSnapDistanceMeters) {
        existing
          ..speedKmh = vehicle.speedKmh
          ..walkSpeedMps = isStoppedNow ? 0.0 : existing.walkSpeedMps * 0.5
          ..passengers = nextPassengers
          ..wasStopped = isStoppedNow;
        continue;
      }

      final isFreshFix =
          vehicle.timestamp.isAfter(existing.lastGpsTimestamp) ||
          (snap.arcMeters - existing.apiMeters).abs() > 3.0;

      final deltaS = route.isOneWayLoop
          ? index.signedLoopDelta(existing.renderMeters, snap.arcMeters)
          : snap.arcMeters - existing.renderMeters;

      existing
        ..apiMeters = snap.arcMeters
        ..speedKmh = vehicle.speedKmh
        ..walkSpeedMps = walkSpeedMps
        ..direction = direction
        ..passengers = nextPassengers
        ..wasStopped = isStoppedNow;

      if (isFreshFix) {
        existing
          ..lastGpsTimestamp = vehicle.timestamp
          ..walkedAheadMeters = 0.0;
      }

      if (reconcileSeconds <= 0 || deltaS.abs() > _teleportThresholdMeters) {
        // Long offline jump or zero glide duration: snap directly onto target.
        final sample = index.sampleMeters(
          snap.arcMeters,
          direction: direction,
          wrapLoop: route.isOneWayLoop,
        );
        existing
          ..renderMeters = snap.arcMeters
          ..currentPosition = sample.position
          ..bearingDegrees = sample.bearingDegrees
          ..reconcileOffsetMeters = 0.0
          ..reconcileRemainingSeconds = 0.0
          ..holdMeters = 0.0
          ..unnotifiedMoveMeters = 0.0;
      } else if (deltaS >= 0.0) {
        // Real bus is ahead of smart-walk: catch up smoothly along the line.
        existing
          ..reconcileOffsetMeters = deltaS
          ..reconcileRemainingSeconds = deltaS > 0.5 ? reconcileSeconds : 0.0
          ..holdMeters = 0.0;
      } else if (deltaS >= -_maxHoldOvershootMeters) {
        // Slight dead-reckoning overshoot on one-way street: pause/hold forward
        // progress rather than sliding backwards up the avenue.
        existing
          ..reconcileOffsetMeters = 0.0
          ..reconcileRemainingSeconds = 0.0
          ..holdMeters = -deltaS;
      } else {
        // Medium-large negative discrepancy (-600m..-90m): glide smoothly along polyline.
        existing
          ..reconcileOffsetMeters = deltaS
          ..reconcileRemainingSeconds = reconcileSeconds
          ..holdMeters = 0.0;
      }
    }

    if (incoming.isNotEmpty) {
      _vehiclesById.removeWhere((id, _) => !activeIds.contains(id));
    }

    _rebuildBuses(nowUtc);
    _syncAnimationTimer();
  }

  void _applyUnindexedVehicle({
    required String busId,
    required BusRoute route,
    required RioLiveVehicle vehicle,
    required _LiveVehicleState? existing,
    required bool isStoppedNow,
    required int direction,
  }) {
    if (existing == null) {
      final hash = _stableHash(vehicle.idVeiculo);
      _vehiclesById[busId] = _LiveVehicleState(
        id: busId,
        route: route,
        busName: _busModels[hash % _busModels.length],
        busNumber: vehicle.idVeiculo,
        renderMeters: 0,
        apiMeters: 0,
        totalMeters: 0,
        currentPosition: vehicle.position,
        bearingDegrees: vehicle.bearingDegrees,
        speedKmh: vehicle.speedKmh,
        walkSpeedMps: 0,
        walkedAheadMeters: 0,
        holdMeters: 0,
        reconcileOffsetMeters: 0,
        reconcileRemainingSeconds: 0,
        unnotifiedMoveMeters: 0,
        direction: direction,
        passengers: 16 + (hash % 53),
        capacity: _defaultCapacity,
        lastGpsTimestamp: vehicle.timestamp,
        hasUserReport: false,
        wasStopped: isStoppedNow,
      );
    } else {
      existing
        ..currentPosition = vehicle.position
        ..bearingDegrees = vehicle.bearingDegrees
        ..speedKmh = vehicle.speedKmh
        ..direction = direction
        ..lastGpsTimestamp = vehicle.timestamp
        ..wasStopped = isStoppedNow;
    }
  }

  /// Advances 1D polyline smart-walk and poll reconciliation by [dt].
  /// Exposed for deterministic unit tests.
  void advanceAnimation(Duration dt) {
    final dtSeconds = dt.inMicroseconds / Duration.microsecondsPerSecond;
    if (dtSeconds <= 0 || _vehiclesById.isEmpty) return;

    var shouldNotify = false;

    for (final state in _vehiclesById.values) {
      final index = _indicesByCode[state.route.code];
      if (index == null || index.totalMeters <= 0) continue;

      var reconcileStep = 0.0;
      var finishedReconcile = false;
      if (state.reconcileRemainingSeconds > 0 &&
          state.reconcileOffsetMeters.abs() > 0.01) {
        if (dtSeconds >= state.reconcileRemainingSeconds) {
          reconcileStep = state.reconcileOffsetMeters;
          state.reconcileOffsetMeters = 0.0;
          state.reconcileRemainingSeconds = 0.0;
          finishedReconcile = true;
        } else {
          final frac = dtSeconds / state.reconcileRemainingSeconds;
          reconcileStep = state.reconcileOffsetMeters * frac;
          state.reconcileOffsetMeters -= reconcileStep;
          state.reconcileRemainingSeconds -= dtSeconds;
        }
      } else {
        state.reconcileOffsetMeters = 0.0;
        state.reconcileRemainingSeconds = 0.0;
      }

      var walkStep = 0.0;
      if (state.walkSpeedMps > 0 &&
          state.walkedAheadMeters < maxWalkAheadMeters) {
        final rawWalk = math.min(
          state.walkSpeedMps * dtSeconds,
          maxWalkAheadMeters - state.walkedAheadMeters,
        );
        if (state.holdMeters > 0) {
          final burned = math.min(state.holdMeters, rawWalk);
          state.holdMeters -= burned;
          walkStep = rawWalk - burned;
        } else {
          walkStep = rawWalk;
        }
        state.walkedAheadMeters += walkStep;
      }

      final totalStep = reconcileStep + walkStep;
      if (totalStep == 0.0 && !finishedReconcile) continue;

      if (state.route.isOneWayLoop) {
        state.renderMeters = index.wrapMeters(state.renderMeters + totalStep);
      } else {
        state.renderMeters = (state.renderMeters + totalStep * state.direction)
            .clamp(0.0, index.totalMeters);
      }

      state.unnotifiedMoveMeters += totalStep.abs();
      if (state.unnotifiedMoveMeters >= minNotifyMoveMeters ||
          finishedReconcile) {
        final sample = index.sampleMeters(
          state.renderMeters,
          direction: state.direction,
          wrapLoop: state.route.isOneWayLoop,
        );
        state
          ..currentPosition = sample.position
          ..bearingDegrees = sample.bearingDegrees
          ..unnotifiedMoveMeters = 0.0;
        shouldNotify = true;
      }
    }

    if (shouldNotify) {
      _rebuildBuses(_clock().toUtc());
      notifyListeners();
    }

    _syncAnimationTimer();
  }

  bool get _hasActiveMotion {
    for (final state in _vehiclesById.values) {
      final reconciling =
          state.reconcileRemainingSeconds > 0 &&
          state.reconcileOffsetMeters.abs() > 0.05;
      final walking =
          state.walkSpeedMps > 0 &&
          state.walkedAheadMeters < maxWalkAheadMeters;
      if (reconciling || walking) return true;
    }
    return false;
  }

  void _syncAnimationTimer() {
    if (_isRunning && _hasActiveMotion) {
      _startAnimationTimer();
    } else {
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
                progress: state.totalMeters > 0
                    ? (state.renderMeters / state.totalMeters).clamp(0.0, 1.0)
                    : 0.5,
                direction: state.direction,
                position: state.currentPosition,
                bearingDegrees: state.bearingDegrees,
                speedMetersPerSecond: state.speedKmh / 3.6,
                minutesFromNow: 3,
                updated: state.hasUserReport
                    ? 'GPS ao vivo · seu relato'
                    : _formatGpsAge(nowUtc, state.lastGpsTimestamp),
                dwellRemainingSeconds:
                    (state.speedKmh <= _stoppedThresholdKmh ||
                        (state.holdMeters > 0 &&
                            state.reconcileRemainingSeconds <= 0))
                    ? 1.0
                    : 0.0,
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
    required this.renderMeters,
    required this.apiMeters,
    required this.totalMeters,
    required this.currentPosition,
    required this.bearingDegrees,
    required this.speedKmh,
    required this.walkSpeedMps,
    required this.walkedAheadMeters,
    required this.holdMeters,
    required this.reconcileOffsetMeters,
    required this.reconcileRemainingSeconds,
    required this.unnotifiedMoveMeters,
    required this.direction,
    required this.passengers,
    required this.capacity,
    required this.lastGpsTimestamp,
    required this.hasUserReport,
    required this.wasStopped,
  });

  final String id;
  final BusRoute route;
  final String busName;
  final String busNumber;
  double renderMeters;
  double apiMeters;
  final double totalMeters;
  LatLng currentPosition;
  double bearingDegrees;
  double speedKmh;
  double walkSpeedMps;
  double walkedAheadMeters;
  double holdMeters;
  double reconcileOffsetMeters;
  double reconcileRemainingSeconds;
  double unnotifiedMoveMeters;
  int direction;
  int passengers;
  final int capacity;
  DateTime lastGpsTimestamp;
  bool hasUserReport;
  bool wasStopped;
}
