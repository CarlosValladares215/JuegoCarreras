import 'dart:math';
import 'dart:ui';

import '../data/catalog.dart';
import 'track_data.dart';

enum RacePhase { countdown, racing, finished }

class RacerState {
  RacerState({
    required this.driver,
    required this.isPlayer,
    required this.position,
    required this.angle,
    required this.trackIndex,
    required this.laneOffset,
    required this.aiBaseSpeed,
    required this.aiSkill,
  });

  final DriverInfo driver;
  final bool isPlayer;
  Offset position;
  double angle;
  double speed = 0;
  int trackIndex;
  int maxIndexReached = 0;
  double progress = 0;
  bool offTrack = false;
  bool onCurb = false;
  bool boosting = false;
  double laneOffset;
  final double aiBaseSpeed;
  final double aiSkill;
  int lastSectorPassed = 0;
  bool finished = false;
  int? finishLapMs;
}

class DustParticle {
  DustParticle({
    required this.position,
    required this.velocity,
    required this.color,
    required this.life,
    required this.radius,
  });

  Offset position;
  Offset velocity;
  final Color color;
  double life;
  final double maxLife = 0.55;
  final double radius;
}

/// Motor arcade de carrera en Dart puro: 1 jugador + 11 bots con libreas distintas.
class RaceEngine {
  RaceEngine({
    required this.track,
    required String playerDriverId,
    this.onCountdownStep,
    this.onGo,
    this.onBoostStart,
    this.onCurbRumble,
    this.onPlayerFinish,
  }) : _rng = Random(playerDriverId.hashCode ^ track.id.hashCode) {
    _initGrid(playerDriverId);
  }

  final CircuitTrack track;
  final Random _rng;
  final void Function(int step)? onCountdownStep; // 3, 2, 1
  final void Function()? onGo;
  final void Function()? onBoostStart;
  final void Function()? onCurbRumble;
  final void Function(int lapMs, int position, int points)? onPlayerFinish;

  final List<RacerState> racers = [];
  final List<DustParticle> particles = [];

  RacePhase phase = RacePhase.countdown;
  double _countdownTimer = 0;
  int _lastLightStep = 0;
  double raceElapsedSec = 0;

  // Controles del jugador.
  bool steerLeft = false;
  bool steerRight = false;
  bool throttle = true; // Acelerador automático opcional para facilidad en móvil.
  bool brake = false;
  bool boostPressed = false;
  bool autoThrottle = true;

  double boostCharge = 1.0; // 0..1
  double _rumbleCooldown = 0;
  bool _wasBoosting = false;

  RacerState get player => racers.firstWhere((r) => r.isPlayer);

  int get lightsLit => _lastLightStep.clamp(0, 5);

  String get countdownLabel {
    if (phase == RacePhase.racing && raceElapsedSec < 0.9) return '¡YA!';
    if (phase != RacePhase.countdown) return '';
    if (_countdownTimer < 1.0) return '3';
    if (_countdownTimer < 2.0) return '2';
    if (_countdownTimer < 3.0) return '1';
    return '¡YA!';
  }

  /// Tiempo F1 realista derivado del tiempo real de la vuelta (> 40 000 ms).
  int get liveDisplayLapMs =>
      raceElapsedSec == 0 ? 0 : (raceElapsedSec * 2650).round();

  int get playerPosition {
    final ordered = sortedRacers();
    return ordered.indexWhere((r) => r.isPlayer) + 1;
  }

  int pointsForPosition(int position) {
    const table = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
    final idx = position - 1;
    return idx >= 0 && idx < table.length ? table[idx] : 0;
  }

  List<RacerState> sortedRacers() {
    final copy = List<RacerState>.from(racers);
    copy.sort((a, b) {
      if (a.finished && b.finished) {
        return (a.finishLapMs ?? 999999).compareTo(b.finishLapMs ?? 999999);
      }
      if (a.finished != b.finished) return a.finished ? -1 : 1;
      return b.progress.compareTo(a.progress);
    });
    return copy;
  }

  void _initGrid(String playerDriverId) {
    final n = track.points.length;
    final others = catalogDrivers.where((d) => d.id != playerDriverId).toList();
    final playerDriver = driverById(playerDriverId);

    // El jugador arranca en P6 (mitad de parrilla) para adelantar bots desde el inicio.
    final gridDrivers = <DriverInfo>[
      ...others.take(5),
      playerDriver,
      ...others.skip(5),
    ];

    for (var i = 0; i < gridDrivers.length; i++) {
      final driver = gridDrivers[i];
      final row = i ~/ 2;
      final col = i.isEven ? -1.0 : 1.0;
      final startIdx = (n - 4 - row * 2 + n) % n;
      final tan = track.tangentAt(startIdx);
      final norm = track.normalAt(startIdx);
      final lane = col * 32.0;
      final pos = track.pointAt(startIdx) + norm * lane;
      final isPlayer = driver.id == playerDriverId;

      final skill = 0.88 + (gridDrivers.length - 1 - i) * 0.015;
      racers.add(
        RacerState(
          driver: driver,
          isPlayer: isPlayer,
          position: pos,
          angle: atan2(tan.dy, tan.dx),
          trackIndex: startIdx,
          laneOffset: lane,
          aiBaseSpeed: 315 + (gridDrivers.length - 1 - i) * 7.5,
          aiSkill: skill,
        ),
      );
    }
  }

  void update(double dt) {
    final clampedDt = dt.clamp(0.0, 0.05);
    _updateParticles(clampedDt);

    if (phase == RacePhase.countdown) {
      _countdownTimer += clampedDt;
      final step = (_countdownTimer / 0.6).floor().clamp(0, 5);
      if (step > _lastLightStep && step <= 5) {
        _lastLightStep = step;
        if (step == 1 || step == 3 || step == 5) {
          onCountdownStep?.call(step == 1 ? 3 : (step == 3 ? 2 : 1));
        }
      }
      if (_countdownTimer >= 3.25) {
        phase = RacePhase.racing;
        _lastLightStep = 0;
        onGo?.call();
      }
      return;
    }

    if (phase == RacePhase.racing) {
      raceElapsedSec += clampedDt;
    }

    _rumbleCooldown = max(0, _rumbleCooldown - clampedDt);

    for (final racer in racers) {
      if (racer.isPlayer) {
        _updatePlayer(racer, clampedDt);
      } else {
        _updateBot(racer, clampedDt);
      }
      _updateProgress(racer);
    }
  }

  void _updatePlayer(RacerState car, double dt) {
    if (phase == RacePhase.finished) {
      car.speed = max(0, car.speed - 240 * dt);
      car.position += Offset(cos(car.angle), sin(car.angle)) * car.speed * dt;
      return;
    }

    final surface = track.sampleClosest(car.position);
    car.trackIndex = surface.closestIndex;
    car.offTrack = surface.distance > track.curbOuter;
    car.onCurb = !car.offTrack && surface.distance > track.halfWidth - 4;

    if (car.onCurb && car.speed > 160 && _rumbleCooldown <= 0) {
      _rumbleCooldown = 0.16;
      onCurbRumble?.call();
    }

    // Gestión de DRS / Nitro.
    final wantsBoost = boostPressed && boostCharge > 0.08 && !brake;
    car.boosting = wantsBoost;
    if (wantsBoost) {
      if (!_wasBoosting) onBoostStart?.call();
      boostCharge = max(0, boostCharge - dt * 0.42);
    } else {
      boostCharge = min(1.0, boostCharge + dt * 0.14);
    }
    _wasBoosting = wantsBoost;

    final maxSpeed = car.offTrack
        ? 235.0
        : (car.boosting ? 465.0 : (car.onCurb ? 380.0 : 395.0));
    final accel = car.boosting ? 390.0 : 250.0;

    final accelerating = (autoThrottle || throttle) && !brake;
    if (accelerating) {
      car.speed += accel * dt;
    } else if (brake) {
      car.speed -= 420 * dt;
    } else {
      car.speed -= 120 * dt;
    }

    if (car.speed > maxSpeed) {
      car.speed -= (car.offTrack ? 420 : 260) * dt;
    }
    car.speed = car.speed.clamp(0.0, 480.0);

    // Dirección ágil tipo arcade que responde genial con pulgares en móvil.
    final steerInput = (steerRight ? 1.0 : 0.0) - (steerLeft ? 1.0 : 0.0);
    final speedFactor = (car.speed / 150.0).clamp(0.35, 1.0);
    final turnRate = car.offTrack ? 2.15 : 2.75;
    car.angle += steerInput * turnRate * speedFactor * dt;

    final forward = Offset(cos(car.angle), sin(car.angle));
    car.position += forward * car.speed * dt;

    // Barrera suave exterior para que nadie salga del mundo.
    if (surface.distance > track.barrierOuter) {
      final toCenter = surface.point - car.position;
      final d = toCenter.distance == 0 ? 1.0 : toCenter.distance;
      car.position =
          surface.point - Offset(toCenter.dx / d, toCenter.dy / d) * track.barrierOuter;
      car.speed *= 0.82;
    }

    // Partículas de polvo / fuego de DRS.
    if (car.offTrack && car.speed > 80 && _rng.nextDouble() < 0.7) {
      _spawnParticle(
        car.position - forward * 20,
        track.theme.runoffColor.withValues(alpha: 0.75),
        radius: 5 + _rng.nextDouble() * 5,
      );
    } else if (car.boosting && _rng.nextDouble() < 0.85) {
      _spawnParticle(
        car.position - forward * 24,
        const Color(0xFFFF9100),
        radius: 4 + _rng.nextDouble() * 4,
      );
    }
  }

  void _updateBot(RacerState bot, double dt) {
    final n = track.points.length;
    final lookAheadIdx = (bot.trackIndex + 7) % n;
    final farIdx = (bot.trackIndex + 16) % n;

    final targetPoint =
        track.pointAt(lookAheadIdx) + track.normalAt(lookAheadIdx) * bot.laneOffset;
    final desired = targetPoint - bot.position;
    final targetAngle = atan2(desired.dy, desired.dx);
    final deltaAngle = _wrapAngle(targetAngle - bot.angle);
    bot.angle += deltaAngle.clamp(-3.1 * dt, 3.1 * dt);

    // Frenan ligeramente en curvas cerradas.
    final curTan = track.tangentAt(lookAheadIdx);
    final farTan = track.tangentAt(farIdx);
    final cornerSharpness = (1.0 - (curTan.dx * farTan.dx + curTan.dy * farTan.dy))
        .clamp(0.0, 1.0);
    final targetSpeed =
        (bot.aiBaseSpeed * (1.0 - cornerSharpness * 0.42)).clamp(210.0, 405.0);

    if (bot.speed < targetSpeed) {
      bot.speed += 220 * dt;
    } else {
      bot.speed -= 260 * dt;
    }

    bot.position += Offset(cos(bot.angle), sin(bot.angle)) * bot.speed * dt;
    final sample = track.sampleClosest(bot.position);
    bot.trackIndex = sample.closestIndex;
    bot.offTrack = sample.distance > track.curbOuter;
  }

  void _updateProgress(RacerState car) {
    final n = track.points.length;
    final idx = car.trackIndex;
    // Sectores 1, 2 y 3 para impedir atajos hacia la meta.
    final sector = (idx * 4) ~/ n;
    if (sector == car.lastSectorPassed + 1) {
      car.lastSectorPassed = sector;
    }

    if (car.lastSectorPassed >= 3 && idx <= 6 && !car.finished) {
      car.finished = true;
      final scaledMs = max(40001, (raceElapsedSec * 2650).round());
      car.finishLapMs = scaledMs;
      if (car.isPlayer && phase == RacePhase.racing) {
        phase = RacePhase.finished;
        final pos = playerPosition;
        final pts = pointsForPosition(pos);
        onPlayerFinish?.call(scaledMs, pos, pts);
      }
      return;
    }

    // Progreso continuo para ordenar posiciones en vivo.
    if (car.lastSectorPassed == 0 && idx > n * 0.7) {
      // Aún antes de cruzar la salida desde la parrilla.
      car.progress = (idx - n) / n;
    } else {
      car.progress = idx / n;
      if (idx > car.maxIndexReached) car.maxIndexReached = idx;
    }
  }

  void _spawnParticle(Offset pos, Color color, {required double radius}) {
    particles.add(
      DustParticle(
        position: pos,
        velocity: Offset(
          (_rng.nextDouble() - 0.5) * 65,
          (_rng.nextDouble() - 0.5) * 65,
        ),
        color: color,
        life: 0.55,
        radius: radius,
      ),
    );
  }

  void _updateParticles(double dt) {
    for (var i = particles.length - 1; i >= 0; i--) {
      final p = particles[i];
      p.life -= dt;
      if (p.life <= 0) {
        particles.removeAt(i);
      } else {
        p.position += p.velocity * dt;
      }
    }
  }

  double _wrapAngle(double angle) {
    var a = angle;
    while (a > pi) {
      a -= 2 * pi;
    }
    while (a < -pi) {
      a += 2 * pi;
    }
    return a;
  }
}
