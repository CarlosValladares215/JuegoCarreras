import 'dart:math';
import 'dart:ui';

enum SceneryKind { palm, pine, rock, snowRock, grandstand, yacht, floodlight }

class SceneryProp {
  const SceneryProp({
    required this.position,
    required this.kind,
    required this.scale,
    required this.angle,
  });

  final Offset position;
  final SceneryKind kind;
  final double scale;
  final double angle;
}

class TrackVisualTheme {
  const TrackVisualTheme({
    required this.groundColor,
    required this.groundPatternColor,
    required this.runoffColor,
    required this.asphaltColor,
    required this.curbA,
    required this.curbB,
    required this.waterColor,
    required this.accentGlow,
    required this.isNightGlow,
  });

  final Color groundColor;
  final Color groundPatternColor;
  final Color runoffColor;
  final Color asphaltColor;
  final Color curbA;
  final Color curbB;
  final Color? waterColor;
  final Color accentGlow;
  final bool isNightGlow;
}

class TrackSurfaceSample {
  const TrackSurfaceSample({
    required this.closestIndex,
    required this.distance,
    required this.tangent,
    required this.point,
  });

  final int closestIndex;
  final double distance;
  final Offset tangent;
  final Offset point;
}

class CircuitTrack {
  CircuitTrack({
    required this.id,
    required this.name,
    required this.halfWidth,
    required this.points,
    required this.tangents,
    required this.normals,
    required this.props,
    required this.theme,
  });

  final String id;
  final String name;
  final double halfWidth;
  final List<Offset> points;
  final List<Offset> tangents;
  final List<Offset> normals;
  final List<SceneryProp> props;
  final TrackVisualTheme theme;

  double get curbOuter => halfWidth + 14;
  double get runoffOuter => halfWidth + 56;
  double get barrierOuter => halfWidth + 108;

  Offset pointAt(int index) => points[index % points.length];

  Offset tangentAt(int index) => tangents[index % tangents.length];

  Offset normalAt(int index) => normals[index % normals.length];

  TrackSurfaceSample sampleClosest(Offset pos) {
    var bestIdx = 0;
    var bestDistSq = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final dx = pos.dx - points[i].dx;
      final dy = pos.dy - points[i].dy;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestIdx = i;
      }
    }
    return TrackSurfaceSample(
      closestIndex: bestIdx,
      distance: sqrt(bestDistSq),
      tangent: tangents[bestIdx],
      point: points[bestIdx],
    );
  }
}

CircuitTrack buildCircuit(String trackId) {
  switch (trackId) {
    case 'trk-alpes':
      return _createTrack(
        id: 'trk-alpes',
        name: 'Autódromo de los Alpes',
        halfWidth: 84,
        seed: 202,
        theme: const TrackVisualTheme(
          groundColor: Color(0xFF1F4E2E),
          groundPatternColor: Color(0xFF28603B),
          runoffColor: Color(0xFF6B7268),
          asphaltColor: Color(0xFF2A2E35),
          curbA: Color(0xFF1976D2),
          curbB: Color(0xFFF5F7FA),
          waterColor: Color(0xFF1B6CA8),
          accentGlow: Color(0xFF64B5F6),
          isNightGlow: false,
        ),
        controlPoints: const [
          Offset(0, 620),
          Offset(620, 620),
          Offset(1020, 420),
          Offset(1080, 0),
          Offset(760, -240),
          Offset(920, -640),
          Offset(420, -780),
          Offset(-160, -560),
          Offset(-560, -720),
          Offset(-1040, -400),
          Offset(-880, 120),
          Offset(-1020, 460),
          Offset(-620, 620),
        ],
        primaryTree: SceneryKind.pine,
        rockKind: SceneryKind.snowRock,
        hasYachts: false,
        hasFloodlights: false,
      );
    case 'trk-desierto':
      return _createTrack(
        id: 'trk-desierto',
        name: 'Gran Premio del Desierto',
        halfWidth: 86,
        seed: 303,
        theme: const TrackVisualTheme(
          groundColor: Color(0xFF8E5B32),
          groundPatternColor: Color(0xFFA66D3D),
          runoffColor: Color(0xFF5A3E2A),
          asphaltColor: Color(0xFF242429),
          curbA: Color(0xFFD32F2F),
          curbB: Color(0xFFFFCA28),
          waterColor: null,
          accentGlow: Color(0xFFFFB74D),
          isNightGlow: true,
        ),
        controlPoints: const [
          Offset(-80, 640),
          Offset(640, 640),
          Offset(1120, 420),
          Offset(980, -40),
          Offset(560, -60),
          Offset(340, -340),
          Offset(720, -680),
          Offset(120, -820),
          Offset(-420, -640),
          Offset(-960, -520),
          Offset(-1060, -40),
          Offset(-680, 220),
          Offset(-820, 560),
        ],
        primaryTree: SceneryKind.palm,
        rockKind: SceneryKind.rock,
        hasYachts: false,
        hasFloodlights: true,
      );
    case 'trk-costa':
    default:
      return _createTrack(
        id: 'trk-costa',
        name: 'Circuito Costa Azul',
        halfWidth: 84,
        seed: 101,
        theme: const TrackVisualTheme(
          groundColor: Color(0xFFCBB17D),
          groundPatternColor: Color(0xFFD9C293),
          runoffColor: Color(0xFF5B6670),
          asphaltColor: Color(0xFF282C34),
          curbA: Color(0xFFE10600),
          curbB: Color(0xFFFFFFFF),
          waterColor: Color(0xFF0A6E8C),
          accentGlow: Color(0xFF26C6DA),
          isNightGlow: false,
        ),
        controlPoints: const [
          Offset(-120, 600),
          Offset(560, 600),
          Offset(1020, 460),
          Offset(1060, 20),
          Offset(700, -140),
          Offset(940, -560),
          Offset(480, -720),
          Offset(-40, -620),
          Offset(-480, -700),
          Offset(-960, -420),
          Offset(-920, 120),
          Offset(-1000, 480),
          Offset(-660, 600),
        ],
        primaryTree: SceneryKind.palm,
        rockKind: SceneryKind.rock,
        hasYachts: true,
        hasFloodlights: false,
      );
  }
}

CircuitTrack _createTrack({
  required String id,
  required String name,
  required double halfWidth,
  required int seed,
  required TrackVisualTheme theme,
  required List<Offset> controlPoints,
  required SceneryKind primaryTree,
  required SceneryKind rockKind,
  required bool hasYachts,
  required bool hasFloodlights,
}) {
  const samplesPerSegment = 18;
  final raw = <Offset>[];
  final n = controlPoints.length;
  for (var i = 0; i < n; i++) {
    final p0 = controlPoints[(i - 1 + n) % n];
    final p1 = controlPoints[i];
    final p2 = controlPoints[(i + 1) % n];
    final p3 = controlPoints[(i + 2) % n];
    for (var step = 0; step < samplesPerSegment; step++) {
      final t = step / samplesPerSegment;
      raw.add(_catmullRom(p0, p1, p2, p3, t));
    }
  }

  final tangents = <Offset>[];
  final normals = <Offset>[];
  for (var i = 0; i < raw.length; i++) {
    final prev = raw[(i - 1 + raw.length) % raw.length];
    final next = raw[(i + 1) % raw.length];
    final d = next - prev;
    final len = d.distance == 0 ? 1.0 : d.distance;
    final tan = Offset(d.dx / len, d.dy / len);
    tangents.add(tan);
    normals.add(Offset(-tan.dy, tan.dx));
  }

  final rng = Random(seed);
  final props = <SceneryProp>[];

  // Tribuna principal junto a la recta de salida/meta.
  final startN = normals[0];
  final startT = tangents[0];
  final startAngle = atan2(startT.dy, startT.dx);
  props.add(
    SceneryProp(
      position: raw[0] + startN * (halfWidth + 135),
      kind: SceneryKind.grandstand,
      scale: 1.0,
      angle: startAngle,
    ),
  );
  props.add(
    SceneryProp(
      position: raw[10] + normals[10] * (halfWidth + 135),
      kind: SceneryKind.grandstand,
      scale: 0.9,
      angle: atan2(tangents[10].dy, tangents[10].dx),
    ),
  );

  bool farEnoughFromTrack(Offset p, double minDist) {
    for (var j = 0; j < raw.length; j += 3) {
      if ((p - raw[j]).distance < minDist) return false;
    }
    return true;
  }

  // Focos de pista nocturna (desierto).
  if (hasFloodlights) {
    for (var i = 0; i < raw.length; i += 24) {
      final side = (i ~/ 24).isEven ? 1.0 : -1.0;
      final candidate = raw[i] + normals[i] * (halfWidth + 96) * side;
      if (farEnoughFromTrack(candidate, halfWidth + 78)) {
        props.add(
          SceneryProp(
            position: candidate,
            kind: SceneryKind.floodlight,
            scale: 1.0,
            angle: atan2(tangents[i].dy, tangents[i].dx),
          ),
        );
      }
    }
  }

  // Vegetación y rocas fuera de la pista.
  for (var i = 0; i < 95; i++) {
    final p = Offset(
      -1320 + rng.nextDouble() * 2640,
      -1040 + rng.nextDouble() * 2040,
    );
    if (!farEnoughFromTrack(p, halfWidth + 110)) continue;
    final kind = rng.nextDouble() < 0.72 ? primaryTree : rockKind;
    props.add(
      SceneryProp(
        position: p,
        kind: kind,
        scale: 0.8 + rng.nextDouble() * 0.75,
        angle: rng.nextDouble() * pi * 2,
      ),
    );
  }

  // Yates decorativos en la bahía turquesa (Costa Azul).
  if (hasYachts) {
    for (final yachtPos in const [
      Offset(-420, -1080),
      Offset(120, -1120),
      Offset(680, -1040),
      Offset(1420, -180),
    ]) {
      props.add(
        SceneryProp(
          position: yachtPos,
          kind: SceneryKind.yacht,
          scale: 0.9 + rng.nextDouble() * 0.3,
          angle: -0.25 + rng.nextDouble() * 0.5,
        ),
      );
    }
  }

  return CircuitTrack(
    id: id,
    name: name,
    halfWidth: halfWidth,
    points: raw,
    tangents: tangents,
    normals: normals,
    props: props,
    theme: theme,
  );
}

Offset _catmullRom(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
  final t2 = t * t;
  final t3 = t2 * t;
  final x = 0.5 *
      ((2 * p1.dx) +
          (-p0.dx + p2.dx) * t +
          (2 * p0.dx - 5 * p1.dx + 4 * p2.dx - p3.dx) * t2 +
          (-p0.dx + 3 * p1.dx - 3 * p2.dx + p3.dx) * t3);
  final y = 0.5 *
      ((2 * p1.dy) +
          (-p0.dy + p2.dy) * t +
          (2 * p0.dy - 5 * p1.dy + 4 * p2.dy - p3.dy) * t2 +
          (-p0.dy + 3 * p1.dy - 3 * p2.dy + p3.dy) * t3);
  return Offset(x, y);
}
