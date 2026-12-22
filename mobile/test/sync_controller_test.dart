import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno_mobile/data/lap_store.dart';
import 'package:formula_uno_mobile/data/models.dart';
import 'package:formula_uno_mobile/logic/race_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class InMemoryLapStore implements LapStore {
  final List<LapRecord> laps = [];
  final Map<String, List<CachedLeaderboardEntry>> cache = {};
  final Map<String, TrackSyncState> syncStates = {};

  @override
  Future<void> insertLap(LapRecord lap) async {
    laps.add(lap);
  }

  @override
  Future<List<LapRecord>> getPendingLaps() async =>
      laps.where((l) => l.syncStatus == 'pending').toList();

  @override
  Future<List<LapRecord>> getPendingLapsForTrack(String trackId) async => laps
      .where((l) => l.syncStatus == 'pending' && l.trackId == trackId)
      .toList();

  @override
  Future<int> countByStatus(String status, {String? trackId}) async => laps
      .where((l) =>
          l.syncStatus == status && (trackId == null || l.trackId == trackId))
      .length;

  @override
  Future<void> updateLapStatus({
    required String id,
    required String status,
    String? rejectReason,
  }) async {
    final index = laps.indexWhere((l) => l.id == id);
    if (index == -1) return;
    final old = laps[index];
    laps[index] = LapRecord(
      id: old.id,
      driverId: old.driverId,
      trackId: old.trackId,
      lapMs: old.lapMs,
      recordedAt: old.recordedAt,
      syncStatus: status,
      rejectReason: rejectReason,
    );
  }

  @override
  Future<List<CachedLeaderboardEntry>> getCachedLeaderboard(
          String trackId) async =>
      cache[trackId] ?? const [];

  @override
  Future<TrackSyncState?> getTrackSyncState(String trackId) async =>
      syncStates[trackId];

  @override
  Future<void> replaceLeaderboardAndSyncState({
    required String trackId,
    required DateTime serverTime,
    required DateTime lastSyncedAt,
    required List<CachedLeaderboardEntry>? entries,
  }) async {
    if (entries != null) {
      cache[trackId] = List.of(entries);
    }
    syncStates[trackId] = TrackSyncState(
      trackId: trackId,
      serverTime: serverTime,
      lastSyncedAt: lastSyncedAt,
    );
  }
}

void main() {
  test('synchronize success marks accepted and duplicate as synced and saves server_time',
      () async {
    final store = InMemoryLapStore();
    final lap1 = LapRecord(
      id: 'id-1',
      driverId: 'drv-01',
      trackId: 'trk-costa',
      lapMs: 70001,
      recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 0),
      syncStatus: 'pending',
    );
    final lap2 = LapRecord(
      id: 'id-2',
      driverId: 'drv-02',
      trackId: 'trk-costa',
      lapMs: 71000,
      recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 5),
      syncStatus: 'pending',
    );
    await store.insertLap(lap1);
    await store.insertLap(lap2);

    final client = MockClient((request) async {
      if (request.url.path == '/sync/batch') {
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 'id-1', 'status': 'accepted'},
              {'id': 'id-2', 'status': 'duplicate'},
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/leaderboard') {
        final trackId = request.url.queryParameters['track_id']!;
        return http.Response(
          jsonEncode({
            'track_id': trackId,
            'changed': trackId == 'trk-costa',
            'server_time': '2026-01-01T12:05:00Z',
            'entries': trackId == 'trk-costa'
                ? [
                    {
                      'position': 1,
                      'driver_id': 'drv-01',
                      'best_lap_ms': 70001,
                      'points': 25,
                    },
                  ]
                : [],
          }),
          200,
        );
      }
      return http.Response('not found', 404);
    });

    final controller = RaceController(
      store: store,
      client: client,
      apiBaseUrl: 'http://test.local:8080',
      clock: () => DateTime.utc(2026, 1, 1, 12, 5, 5),
    );

    final summary = await controller.synchronize();
    expect(summary.accepted, 1);
    expect(summary.duplicated, 1);
    expect(summary.rejected, 0);
    expect(summary.tracksUpdated, 1);
    expect(await controller.pendingCount(), 0);
    expect(store.laps.every((l) => l.syncStatus == 'synced'), isTrue);

    final board = await controller.readLeaderboard('trk-costa');
    expect(board.entries.single.driverId, 'drv-01');
    expect(board.entries.single.isProvisional, isFalse);
    expect(
      (await store.getTrackSyncState('trk-costa'))?.serverTime,
      DateTime.utc(2026, 1, 1, 12, 5, 0),
    );
  });

  test('synchronize handles partial rejection without cancelling valid laps',
      () async {
    final store = InMemoryLapStore();
    await store.insertLap(
      LapRecord(
        id: 'ok-1',
        driverId: 'drv-01',
        trackId: 'trk-costa',
        lapMs: 72000,
        recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 0),
        syncStatus: 'pending',
      ),
    );
    await store.insertLap(
      LapRecord(
        id: 'bad-1',
        driverId: 'drv-02',
        trackId: 'trk-costa',
        lapMs: 39000,
        recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 1),
        syncStatus: 'pending',
      ),
    );

    final client = MockClient((request) async {
      if (request.url.path == '/sync/batch') {
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 'ok-1', 'status': 'accepted'},
              {
                'id': 'bad-1',
                'status': 'rejected',
                'reason': 'lap_too_fast',
              },
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'track_id': request.url.queryParameters['track_id'],
          'changed': false,
          'server_time': '2026-01-01T12:10:00Z',
          'entries': [],
        }),
        200,
      );
    });

    final controller = RaceController(
      store: store,
      client: client,
      apiBaseUrl: 'http://test.local:8080',
    );
    final summary = await controller.synchronize();

    expect(summary.accepted, 1);
    expect(summary.rejected, 1);
    expect(await controller.pendingCount(), 0);
    expect(await controller.rejectedCount(), 1);
    expect(
      store.laps.firstWhere((l) => l.id == 'bad-1').rejectReason,
      'lap_too_fast',
    );
  });

  test('synchronize keeps laps pending on network failure', () async {
    final store = InMemoryLapStore();
    await store.insertLap(
      LapRecord(
        id: 'net-1',
        driverId: 'drv-01',
        trackId: 'trk-costa',
        lapMs: 75000,
        recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 0),
        syncStatus: 'pending',
      ),
    );

    final client = MockClient((_) async {
      throw Exception('Connection refused');
    });

    final controller = RaceController(
      store: store,
      client: client,
      apiBaseUrl: 'http://test.local:8080',
    );

    await expectLater(controller.synchronize(), throwsA(isA<SyncException>()));
    expect(await controller.pendingCount(), 1);
    expect(store.laps.single.syncStatus, 'pending');
  });

  test('offline leaderboard merges pending laps as provisional and scores 11th as 0',
      () async {
    final store = InMemoryLapStore();
    for (var i = 1; i <= 10; i++) {
      store.cache['trk-costa'] = [
        ...?store.cache['trk-costa'],
        CachedLeaderboardEntry(
          trackId: 'trk-costa',
          driverId: 'drv-${i.toString().padLeft(2, '0')}',
          bestLapMs: 65000 + i * 1000,
          position: i,
          points: 25,
        ),
      ];
    }

    await store.insertLap(
      LapRecord(
        id: 'p-11',
        driverId: 'drv-11',
        trackId: 'trk-costa',
        lapMs: 90000,
        recordedAt: DateTime.utc(2026, 1, 1, 12, 0, 0),
        syncStatus: 'pending',
      ),
    );

    final controller = RaceController(
      store: store,
      random: Random(0),
    );
    final board = await controller.readLeaderboard('trk-costa');
    expect(board.pendingCount, 1);
    expect(board.entries.length, 11);
    expect(board.entries[10].driverId, 'drv-11');
    expect(board.entries[10].points, 0);
    expect(board.entries[10].isProvisional, isTrue);
  });

  test('generateSimulatedLapMs stays between 60000 and 95000 ms', () {
    final controller = RaceController(
      store: InMemoryLapStore(),
      random: Random(42),
    );
    for (var i = 0; i < 200; i++) {
      final ms = controller.generateSimulatedLapMs();
      expect(ms, inInclusiveRange(60000, 95000));
    }
  });
}
