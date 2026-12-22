import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno_mobile/data/catalog.dart';
import 'package:formula_uno_mobile/data/lap_store.dart';
import 'package:formula_uno_mobile/data/levels.dart';
import 'package:formula_uno_mobile/data/models.dart';
import 'package:formula_uno_mobile/game/race_engine.dart';
import 'package:formula_uno_mobile/game/track_data.dart';
import 'package:formula_uno_mobile/logic/race_controller.dart';
import 'package:formula_uno_mobile/main.dart';
import 'package:formula_uno_mobile/widgets/f1_car_viewer.dart';

class _NoopLapStore implements LapStore {
  @override
  Future<int> countByStatus(String status, {String? trackId}) async => 0;

  @override
  Future<List<CachedLeaderboardEntry>> getCachedLeaderboard(
          String trackId) async =>
      const [];

  @override
  Future<List<LapRecord>> getPendingLaps() async => const [];

  @override
  Future<List<LapRecord>> getPendingLapsForTrack(String trackId) async =>
      const [];

  @override
  Future<TrackSyncState?> getTrackSyncState(String trackId) async => null;

  @override
  Future<void> insertLap(LapRecord lap) async {}

  @override
  Future<void> replaceLeaderboardAndSyncState({
    required String trackId,
    required DateTime serverTime,
    required DateTime lastSyncedAt,
    required List<CachedLeaderboardEntry>? entries,
  }) async {}

  @override
  Future<void> updateLapStatus({
    required String id,
    required String status,
    String? rejectReason,
  }) async {}
}

void main() {
  testWidgets('shows selectors, 3D slot, simulated lap button, and sync',
      (tester) async {
    await tester.pumpWidget(
      FormulaUnoApp(
        controller: RaceController(store: _NoopLapStore()),
        carViewer: const SizedBox(
          key: Key('car-viewer-slot'),
          height: 220,
        ),
      ),
    );

    expect(find.text('Piloto'), findsOneWidget);
    expect(find.text('Circuito'), findsOneWidget);
    expect(find.byKey(const Key('car-viewer-slot')), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -520));
    await tester.pump();
    expect(find.text('INICIAR CARRERA 3D (2 VUELTAS)'), findsOneWidget);
    expect(find.text('Iniciar / Registrar vuelta'), findsOneWidget);
    expect(find.text('Sincronizar'), findsOneWidget);
    expect(find.text('Pendientes: 0'), findsOneWidget);
  });

  test('raceLevels defines 5 progressive multi-lap levels', () {
    expect(raceLevels.length, 5);
    expect(raceLevels.first.laps, 2);
    expect(raceLevels.last.laps, 5);
    expect(
      raceLevels.last.botSpeedScale,
      greaterThan(raceLevels.first.botSpeedScale),
    );
    expect(
      raceLevels.last.damageScale,
      greaterThan(raceLevels.first.damageScale),
    );
  });

  test('drivers have varied stats and all 4 AI behaviors exist', () {
    expect(
      catalogDrivers.map((d) => d.behavior).toSet(),
      equals({
        AiBehavior.chaser,
        AiBehavior.ambusher,
        AiBehavior.evader,
        AiBehavior.random,
      }),
    );
    expect(
      catalogDrivers.map((d) => d.topSpeedRating).toSet().length,
      greaterThan(5),
    );
    expect(
      catalogDrivers.map((d) => d.maxHp).toSet().length,
      greaterThan(5),
    );
  });

  test('RaceEngine spawns 12 distinct cars and runs 3-2-1-GO countdown', () {
    final steps = <int>[];
    var went = false;
    final engine = RaceEngine(
      track: buildCircuit('trk-desierto'),
      playerDriverId: 'drv-03',
      onCountdownStep: steps.add,
      onGo: () => went = true,
    );

    expect(engine.racers.length, 12);
    expect(
      engine.racers.map((r) => r.driver.primaryColor.toARGB32()).toSet().length,
      12,
    );
    expect(engine.phase, RacePhase.countdown);

    for (var i = 0; i < 80; i++) {
      engine.update(0.05);
    }

    expect(steps, [3, 2, 1]);
    expect(went, isTrue);
    expect(engine.phase, RacePhase.racing);

    final startPos = engine.player.position;
    engine.steerRight = true;
    for (var i = 0; i < 30; i++) {
      engine.update(0.05);
    }
    expect((engine.player.position - startPos).distance, greaterThan(40));
    expect(catalogDrivers.length, 12);
  });

  test('all 3 circuits generate valid closed splines with scenery', () {
    for (final track in catalogTracks) {
      final circuit = buildCircuit(track.id);
      expect(circuit.points.length, greaterThan(150));
      expect(circuit.props.length, greaterThan(10));
    }
  });

  test('F1CarViewer defaults to bundled offline car.glb asset', () {
    const viewer = F1CarViewer();
    expect(viewer.assetPath, 'assets/models/car.glb');
    expect(viewer.assetPath.startsWith('http'), isFalse);
  });
}
