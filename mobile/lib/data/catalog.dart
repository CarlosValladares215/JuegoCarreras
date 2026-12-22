import 'package:flutter/material.dart';

class DriverInfo {
  const DriverInfo({
    required this.id,
    required this.name,
    required this.team,
    required this.number,
    required this.primaryColor,
    required this.accentColor,
    required this.helmetColor,
  });

  final String id;
  final String name;
  final String team;
  final int number;
  final Color primaryColor;
  final Color accentColor;
  final Color helmetColor;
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
/// enriquecido con libreas de equipo distintas para la carrera con bots.
const catalogDrivers = <DriverInfo>[
  DriverInfo(
    id: 'drv-01',
    name: 'Mateo Herrera',
    team: 'Scuderia Rosso',
    number: 16,
    primaryColor: Color(0xFFE10600),
    accentColor: Color(0xFFFFFFFF),
    helmetColor: Color(0xFFFFD54F),
  ),
  DriverInfo(
    id: 'drv-02',
    name: 'Valentina Cruz',
    team: 'Vortex Racing',
    number: 4,
    primaryColor: Color(0xFFFF8000),
    accentColor: Color(0xFF1A1F2B),
    helmetColor: Color(0xFF00E5FF),
  ),
  DriverInfo(
    id: 'drv-03',
    name: 'Lukas Brenner',
    team: 'Apex Motorsport',
    number: 1,
    primaryColor: Color(0xFF1E41FF),
    accentColor: Color(0xFFFFD600),
    helmetColor: Color(0xFFFF5252),
  ),
  DriverInfo(
    id: 'drv-04',
    name: 'Sofía Navarro',
    team: 'Solaris GP',
    number: 55,
    primaryColor: Color(0xFF00BFA5),
    accentColor: Color(0xFFE0F7FA),
    helmetColor: Color(0xFFFFFFFF),
  ),
  DriverInfo(
    id: 'drv-05',
    name: 'Kenji Takahashi',
    team: 'Kuroda Speed',
    number: 22,
    primaryColor: Color(0xFFECEFF1),
    accentColor: Color(0xFFE53935),
    helmetColor: Color(0xFF263238),
  ),
  DriverInfo(
    id: 'drv-06',
    name: 'Clara Rossi',
    team: 'Veloce Corse',
    number: 14,
    primaryColor: Color(0xFF00A86B),
    accentColor: Color(0xFFCCFF90),
    helmetColor: Color(0xFFFFEA00),
  ),
  DriverInfo(
    id: 'drv-07',
    name: 'Diego Morales',
    team: 'Andes Team',
    number: 11,
    primaryColor: Color(0xFF6A1B9A),
    accentColor: Color(0xFFFF4081),
    helmetColor: Color(0xFF80D8FF),
  ),
  DriverInfo(
    id: 'drv-08',
    name: 'Hannah Lindqvist',
    team: 'Nordic Arrow',
    number: 63,
    primaryColor: Color(0xFF29B6F6),
    accentColor: Color(0xFF0D47A1),
    helmetColor: Color(0xFFF5F5F5),
  ),
  DriverInfo(
    id: 'drv-09',
    name: 'Tiago Almeida',
    team: 'Atlântico F1',
    number: 10,
    primaryColor: Color(0xFFFDD835),
    accentColor: Color(0xFF212121),
    helmetColor: Color(0xFF00C853),
  ),
  DriverInfo(
    id: 'drv-10',
    name: 'Nadia Benali',
    team: 'Mirage Racing',
    number: 31,
    primaryColor: Color(0xFFEC407A),
    accentColor: Color(0xFF2979FF),
    helmetColor: Color(0xFFFFF176),
  ),
  DriverInfo(
    id: 'drv-11',
    name: 'Oliver Grant',
    team: 'Albion GP',
    number: 44,
    primaryColor: Color(0xFF455A64),
    accentColor: Color(0xFF00E5FF),
    helmetColor: Color(0xFF76FF03),
  ),
  DriverInfo(
    id: 'drv-12',
    name: 'Camila Duarte',
    team: 'Pampa Racing',
    number: 27,
    primaryColor: Color(0xFF8D6E63),
    accentColor: Color(0xFFFFAB40),
    helmetColor: Color(0xFFF48FB1),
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
