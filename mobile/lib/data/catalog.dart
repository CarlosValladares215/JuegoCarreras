import 'package:flutter/material.dart';

/// Personalidad de conducción IA inspirada en patrones clásicos de persecución:
/// - `chaser`: persigue directamente tu auto para embestirte.
/// - `ambusher`: predice tu trayectoria futura y te corta el paso.
/// - `evader`: se aparta al carril contrario cuando te acercas.
/// - `random`: cambia de carril y ritmo de forma impredecible.
enum AiBehavior { chaser, ambusher, evader, random }

class DriverInfo {
  const DriverInfo({
    required this.id,
    required this.name,
    required this.team,
    required this.number,
    required this.primaryColor,
    required this.accentColor,
    required this.helmetColor,
    required this.topSpeedRating,
    required this.accelRating,
    required this.armorRating,
    required this.handlingRating,
    required this.behavior,
  });

  final String id;
  final String name;
  final String team;
  final int number;
  final Color primaryColor;
  final Color accentColor;
  final Color helmetColor;

  /// Valoraciones 1..100 para diferenciar autos veloces, ágiles o blindados.
  final int topSpeedRating;
  final int accelRating;
  final int armorRating;
  final int handlingRating;
  final AiBehavior behavior;

  String get behaviorLabel => switch (behavior) {
        AiBehavior.chaser => 'Perseguidor',
        AiBehavior.ambusher => 'Emboscador',
        AiBehavior.evader => 'Evasivo',
        AiBehavior.random => 'Errático',
      };

  /// Salud máxima derivada del blindaje del monoplaza (90..145 HP).
  int get maxHp => 85 + (armorRating * 0.6).round();
}

class TrackInfo {
  const TrackInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.badgeColor,
  });

  final String id;
  final String name;
  final String subtitle;
  final Color badgeColor;
}

/// Catálogo ficticio idéntico al sembrado en `backend/migrations/0001_create_laps.sql`,
/// con rendimiento diferenciado, blindaje/salud y personalidades IA distintas.
const catalogDrivers = <DriverInfo>[
  DriverInfo(
    id: 'drv-01',
    name: 'Mateo Herrera',
    team: 'Scuderia Rosso',
    number: 16,
    primaryColor: Color(0xFFE10600),
    accentColor: Color(0xFFFFFFFF),
    helmetColor: Color(0xFFFFD54F),
    topSpeedRating: 94,
    accelRating: 92,
    armorRating: 78,
    handlingRating: 88,
    behavior: AiBehavior.chaser,
  ),
  DriverInfo(
    id: 'drv-02',
    name: 'Valentina Cruz',
    team: 'Vortex Racing',
    number: 4,
    primaryColor: Color(0xFFFF8000),
    accentColor: Color(0xFF1A1F2B),
    helmetColor: Color(0xFF00E5FF),
    topSpeedRating: 90,
    accelRating: 94,
    armorRating: 72,
    handlingRating: 93,
    behavior: AiBehavior.ambusher,
  ),
  DriverInfo(
    id: 'drv-03',
    name: 'Lukas Brenner',
    team: 'Apex Motorsport',
    number: 1,
    primaryColor: Color(0xFF1E41FF),
    accentColor: Color(0xFFFFD600),
    helmetColor: Color(0xFFFF5252),
    topSpeedRating: 96,
    accelRating: 90,
    armorRating: 86,
    handlingRating: 86,
    behavior: AiBehavior.chaser,
  ),
  DriverInfo(
    id: 'drv-04',
    name: 'Sofía Navarro',
    team: 'Solaris GP',
    number: 55,
    primaryColor: Color(0xFF00BFA5),
    accentColor: Color(0xFFE0F7FA),
    helmetColor: Color(0xFFFFFFFF),
    topSpeedRating: 85,
    accelRating: 88,
    armorRating: 82,
    handlingRating: 94,
    behavior: AiBehavior.evader,
  ),
  DriverInfo(
    id: 'drv-05',
    name: 'Kenji Takahashi',
    team: 'Kuroda Speed',
    number: 22,
    primaryColor: Color(0xFFECEFF1),
    accentColor: Color(0xFFE53935),
    helmetColor: Color(0xFF263238),
    topSpeedRating: 88,
    accelRating: 86,
    armorRating: 92,
    handlingRating: 80,
    behavior: AiBehavior.ambusher,
  ),
  DriverInfo(
    id: 'drv-06',
    name: 'Clara Rossi',
    team: 'Veloce Corse',
    number: 14,
    primaryColor: Color(0xFF00A86B),
    accentColor: Color(0xFFCCFF90),
    helmetColor: Color(0xFFFFEA00),
    topSpeedRating: 84,
    accelRating: 87,
    armorRating: 76,
    handlingRating: 92,
    behavior: AiBehavior.evader,
  ),
  DriverInfo(
    id: 'drv-07',
    name: 'Diego Morales',
    team: 'Andes Team',
    number: 11,
    primaryColor: Color(0xFF6A1B9A),
    accentColor: Color(0xFFFF4081),
    helmetColor: Color(0xFF80D8FF),
    topSpeedRating: 82,
    accelRating: 80,
    armorRating: 96,
    handlingRating: 74,
    behavior: AiBehavior.chaser,
  ),
  DriverInfo(
    id: 'drv-08',
    name: 'Hannah Lindqvist',
    team: 'Nordic Arrow',
    number: 63,
    primaryColor: Color(0xFF29B6F6),
    accentColor: Color(0xFF0D47A1),
    helmetColor: Color(0xFFF5F5F5),
    topSpeedRating: 89,
    accelRating: 85,
    armorRating: 80,
    handlingRating: 87,
    behavior: AiBehavior.evader,
  ),
  DriverInfo(
    id: 'drv-09',
    name: 'Tiago Almeida',
    team: 'Atlântico F1',
    number: 10,
    primaryColor: Color(0xFFFDD835),
    accentColor: Color(0xFF212121),
    helmetColor: Color(0xFF00C853),
    topSpeedRating: 81,
    accelRating: 84,
    armorRating: 70,
    handlingRating: 82,
    behavior: AiBehavior.random,
  ),
  DriverInfo(
    id: 'drv-10',
    name: 'Nadia Benali',
    team: 'Mirage Racing',
    number: 31,
    primaryColor: Color(0xFFEC407A),
    accentColor: Color(0xFF2979FF),
    helmetColor: Color(0xFFFFF176),
    topSpeedRating: 79,
    accelRating: 83,
    armorRating: 68,
    handlingRating: 85,
    behavior: AiBehavior.random,
  ),
  DriverInfo(
    id: 'drv-11',
    name: 'Oliver Grant',
    team: 'Albion GP',
    number: 44,
    primaryColor: Color(0xFF455A64),
    accentColor: Color(0xFF00E5FF),
    helmetColor: Color(0xFF76FF03),
    topSpeedRating: 87,
    accelRating: 82,
    armorRating: 98,
    handlingRating: 76,
    behavior: AiBehavior.ambusher,
  ),
  DriverInfo(
    id: 'drv-12',
    name: 'Camila Duarte',
    team: 'Pampa Racing',
    number: 27,
    primaryColor: Color(0xFF8D6E63),
    accentColor: Color(0xFFFFAB40),
    helmetColor: Color(0xFFF48FB1),
    topSpeedRating: 76,
    accelRating: 78,
    armorRating: 74,
    handlingRating: 81,
    behavior: AiBehavior.random,
  ),
];

const catalogTracks = <TrackInfo>[
  TrackInfo(
    id: 'trk-costa',
    name: 'Circuito Costa Azul',
    subtitle: 'Bahía turquesa · Palmeras · Chicana rápida',
    badgeColor: Color(0xFF00ACC1),
  ),
  TrackInfo(
    id: 'trk-alpes',
    name: 'Autódromo de los Alpes',
    subtitle: 'Pinos · Lago alpino · Eses técnicas',
    badgeColor: Color(0xFF43A047),
  ),
  TrackInfo(
    id: 'trk-desierto',
    name: 'Gran Premio del Desierto',
    subtitle: 'Dunas al atardecer · Focos · Curvas veloces',
    badgeColor: Color(0xFFFF8F00),
  ),
];

DriverInfo driverById(String id) {
  for (final driver in catalogDrivers) {
    if (driver.id == id) return driver;
  }
  return catalogDrivers.first;
}

TrackInfo trackById(String id) {
  for (final track in catalogTracks) {
    if (track.id == id) return track;
  }
  return catalogTracks.first;
}

String driverLabel(String id) {
  final d = driverById(id);
  return d.id == id ? '${d.name} (${d.team})' : id;
}

String trackLabel(String id) {
  final t = trackById(id);
  return t.id == id ? t.name : id;
}
