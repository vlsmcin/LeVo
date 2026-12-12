import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'city_mode.dart';

enum RoadAlertType {
  trafficJam,
  accident,
  roadwork,
  hazard,
  brokenBusOnRoad,
  unsafeArea,
}

extension RoadAlertTypeDetails on RoadAlertType {
  String get label => switch (this) {
    RoadAlertType.trafficJam => 'Trânsito intenso',
    RoadAlertType.accident => 'Acidente na via',
    RoadAlertType.roadwork => 'Obra / Interdição',
    RoadAlertType.hazard => 'Buraco / Alagamento',
    RoadAlertType.brokenBusOnRoad => 'Ônibus parado na via',
    RoadAlertType.unsafeArea => 'Ponto sem luz / Risco',
  };

  String get shortLabel => switch (this) {
    RoadAlertType.trafficJam => 'Trânsito',
    RoadAlertType.accident => 'Acidente',
    RoadAlertType.roadwork => 'Obra',
    RoadAlertType.hazard => 'Perigo na via',
    RoadAlertType.brokenBusOnRoad => 'Ônibus na via',
    RoadAlertType.unsafeArea => 'Atenção',
  };

  String get description => switch (this) {
    RoadAlertType.trafficJam => 'Engarrafamento ou fluxo muito lento',
    RoadAlertType.accident => 'Colisão ou bloqueio parcial da pista',
    RoadAlertType.roadwork => 'Desvio, manutenção ou faixa interditada',
    RoadAlertType.hazard => 'Alagamento, buraco ou obstáculo na pista',
    RoadAlertType.brokenBusOnRoad => 'Coletivo enguiçado bloqueando a faixa',
    RoadAlertType.unsafeArea => 'Iluminação precária ou risco na parada',
  };

  IconData get icon => switch (this) {
    RoadAlertType.trafficJam => Icons.traffic_rounded,
    RoadAlertType.accident => Icons.car_crash_rounded,
    RoadAlertType.roadwork => Icons.construction_rounded,
    RoadAlertType.hazard => Icons.warning_amber_rounded,
    RoadAlertType.brokenBusOnRoad => Icons.bus_alert_rounded,
    RoadAlertType.unsafeArea => Icons.shield_outlined,
  };

  Color get color => switch (this) {
    RoadAlertType.trafficJam => const Color(0xffdc2626),
    RoadAlertType.accident => const Color(0xffb91c1c),
    RoadAlertType.roadwork => const Color(0xffea580c),
    RoadAlertType.hazard => const Color(0xffd97706),
    RoadAlertType.brokenBusOnRoad => const Color(0xff7c3aed),
    RoadAlertType.unsafeArea => const Color(0xff1d4ed8),
  };
}

enum BusAlertType {
  broken,
  dirty,
  noAc,
  crowded,
  delayed,
  other,
}

extension BusAlertTypeDetails on BusAlertType {
  String get label => switch (this) {
    BusAlertType.broken => 'Ônibus quebrado',
    BusAlertType.dirty => 'Ônibus sujo',
    BusAlertType.noAc => 'Sem ar-condicionado',
    BusAlertType.crowded => 'Superlotado',
    BusAlertType.delayed => 'Muito lento / Atrasado',
    BusAlertType.other => 'Outro aviso',
  };

  String get shortLabel => switch (this) {
    BusAlertType.broken => 'Quebrado',
    BusAlertType.dirty => 'Sujo',
    BusAlertType.noAc => 'Sem ar',
    BusAlertType.crowded => 'Superlotado',
    BusAlertType.delayed => 'Atrasado',
    BusAlertType.other => 'Aviso',
  };

  String get description => switch (this) {
    BusAlertType.broken => 'Pane mecânica, pneu furado ou veículo parado',
    BusAlertType.dirty => 'Lixo, bancos sujos, piso molhado ou mau cheiro',
    BusAlertType.noAc => 'Ar quebrado, desligado ou muito quente',
    BusAlertType.crowded => 'Portas cheias e difícil embarcar',
    BusAlertType.delayed => 'Veículo retido ou demorando muito',
    BusAlertType.other => 'Informação útil para os próximos passageiros',
  };

  IconData get icon => switch (this) {
    BusAlertType.broken => Icons.handyman_rounded,
    BusAlertType.dirty => Icons.cleaning_services_rounded,
    BusAlertType.noAc => Icons.thermostat_rounded,
    BusAlertType.crowded => Icons.groups_rounded,
    BusAlertType.delayed => Icons.schedule_rounded,
    BusAlertType.other => Icons.campaign_rounded,
  };

  Color get color => switch (this) {
    BusAlertType.broken => const Color(0xffdc2626),
    BusAlertType.dirty => const Color(0xffb45309),
    BusAlertType.noAc => const Color(0xffea580c),
    BusAlertType.crowded => const Color(0xffbe123c),
    BusAlertType.delayed => const Color(0xff7c3aed),
    BusAlertType.other => const Color(0xff0284c7),
  };

  int get severity => switch (this) {
    BusAlertType.broken => 4,
    BusAlertType.crowded => 3,
    BusAlertType.noAc => 2,
    BusAlertType.dirty => 2,
    BusAlertType.delayed => 1,
    BusAlertType.other => 1,
  };
}

String formatAlertAge(DateTime now, DateTime createdAt) {
  final diffSeconds = now.difference(createdAt).inSeconds;
  if (diffSeconds < 60) return 'agora';
  final minutes = diffSeconds ~/ 60;
  if (minutes < 60) return 'há $minutes min';
  final hours = minutes ~/ 60;
  return 'há ${hours}h';
}

class RoadAlert {
  const RoadAlert({
    required this.id,
    required this.city,
    required this.type,
    required this.location,
    required this.streetLabel,
    required this.reporterName,
    required this.createdAt,
    this.note,
    this.confirmations = 1,
    this.confirmedByMe = false,
    this.isMine = false,
  });

  final String id;
  final TransitCity city;
  final RoadAlertType type;
  final LatLng location;
  final String streetLabel;
  final String? note;
  final String reporterName;
  final DateTime createdAt;
  final int confirmations;
  final bool confirmedByMe;
  final bool isMine;

  String timeAgoLabel(DateTime now) => formatAlertAge(now, createdAt);

  RoadAlert copyWith({
    int? confirmations,
    bool? confirmedByMe,
    String? note,
  }) => RoadAlert(
    id: id,
    city: city,
    type: type,
    location: location,
    streetLabel: streetLabel,
    reporterName: reporterName,
    createdAt: createdAt,
    note: note ?? this.note,
    confirmations: confirmations ?? this.confirmations,
    confirmedByMe: confirmedByMe ?? this.confirmedByMe,
    isMine: isMine,
  );
}

class BusAlert {
  const BusAlert({
    required this.id,
    required this.city,
    required this.busNumber,
    required this.routeCode,
    required this.type,
    required this.reporterName,
    required this.createdAt,
    this.note,
    this.confirmations = 1,
    this.confirmedByMe = false,
    this.isMine = false,
  });

  final String id;
  final TransitCity city;
  final String busNumber;
  final String routeCode;
  final BusAlertType type;
  final String? note;
  final String reporterName;
  final DateTime createdAt;
  final int confirmations;
  final bool confirmedByMe;
  final bool isMine;

  String timeAgoLabel(DateTime now) => formatAlertAge(now, createdAt);

  BusAlert copyWith({
    int? confirmations,
    bool? confirmedByMe,
    String? note,
  }) => BusAlert(
    id: id,
    city: city,
    busNumber: busNumber,
    routeCode: routeCode,
    type: type,
    reporterName: reporterName,
    createdAt: createdAt,
    note: note ?? this.note,
    confirmations: confirmations ?? this.confirmations,
    confirmedByMe: confirmedByMe ?? this.confirmedByMe,
    isMine: isMine,
  );
}
