import 'package:flutter/material.dart';

class RaceLevel {
  const RaceLevel({
    required this.level,
    required this.title,
    required this.trackId,
    required this.laps,
    required this.botSpeedScale,
    required this.damageScale,
    required this.obstacleDensity,
    required this.difficultyLabel,
    required this.accentColor,
  });

  final int level;
  final String title;
  final String trackId;
  final int laps;
  final double botSpeedScale;
  final double damageScale;
  final int obstacleDensity; // 1..5
  final String difficultyLabel;
  final Color accentColor;
}

/// Progresión de 5 niveles con aumento gradual de vueltas, ritmo de bots y obstáculos.
const raceLevels = <RaceLevel>[
  RaceLevel(
    level: 1,
    title: 'Debut',
    trackId: 'trk-costa',
    laps: 2,
    botSpeedScale: 0.88,
    damageScale: 0.75,
    obstacleDensity: 1,
    difficultyLabel: 'Fácil',
    accentColor: Color(0xFF00C853),
  ),
  RaceLevel(
    level: 2,
    title: 'Clásico',
    trackId: 'trk-costa',
    laps: 3,
    botSpeedScale: 0.96,
    damageScale: 0.95,
    obstacleDensity: 2,
    difficultyLabel: 'Media',
    accentColor: Color(0xFF26C6DA),
  ),
  RaceLevel(
    level: 3,
    title: 'Montaña',
    trackId: 'trk-alpes',
    laps: 3,
    botSpeedScale: 1.03,
    damageScale: 1.20,
    obstacleDensity: 3,
    difficultyLabel: 'Difícil',
    accentColor: Color(0xFF42A5F5),
  ),
  RaceLevel(
    level: 4,
    title: 'Nocturno',
    trackId: 'trk-desierto',
    laps: 4,
    botSpeedScale: 1.10,
    damageScale: 1.45,
    obstacleDensity: 4,
    difficultyLabel: 'Pro',
    accentColor: Color(0xFFFFA726),
  ),
  RaceLevel(
    level: 5,
    title: 'Gran Premio',
    trackId: 'trk-desierto',
    laps: 5,
    botSpeedScale: 1.17,
    damageScale: 1.80,
    obstacleDensity: 5,
    difficultyLabel: 'Élite',
    accentColor: Color(0xFFE10600),
  ),
];

RaceLevel levelByNumber(int level) {
  for (final item in raceLevels) {
    if (item.level == level) return item;
  }
  return raceLevels.first;
}
