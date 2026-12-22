import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../data/catalog.dart';
import '../data/lap_store.dart';
import '../data/models.dart';

/// URL del backend configurable con `--dart-define=API_URL=...`.
/// Por defecto apunta al host del emulador Android (`10.0.2.2:8080`).
const defaultApiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

const _maxBatchSize = 500;
const _f1Points = <int>[25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/// Capa de lógica de la app móvil: los widgets no ejecutan SQL ni HTTP directamente.
class RaceController {
  RaceController({
    required LapStore store,
    http.Client? client,
    this.apiBaseUrl = defaultApiUrl,
    Random? random,
    DateTime Function()? clock,
  })  : _store = store,
        _client = client ?? http.Client(),
        _random = random ?? Random(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final LapStore _store;
  final http.Client _client;
  final String apiBaseUrl;
  final Random _random;
  final DateTime Function() _clock;

  /// Genera un tiempo realista aleatorio entre 60 000 y 95 000 ms para la simulación.
  int generateSimulatedLapMs() => 60000 + _random.nextInt(35001);

  Future<LapRecord> saveLap({
    required String driverId,
    required String trackId,
    required int lapMs,
  }) async {
    final lap = LapRecord(
      id: const Uuid().v4(),
      driverId: driverId,
      trackId: trackId,
      lapMs: lapMs,
      recordedAt: _clock().toUtc(),
      syncStatus: 'pending',
    );
    await _store.insertLap(lap);
    return lap;
  }

  Future<int> pendingCount({String? trackId}) =>
      _store.countByStatus('pending', trackId: trackId);

  Future<int> rejectedCount({String? trackId}) =>
      _store.countByStatus('rejected', trackId: trackId);

  Future<DateTime?> lastSyncedAt(String trackId) async =>
      (await _store.getTrackSyncState(trackId))?.lastSyncedAt;

  /// Lee siempre de SQLite combinando la última clasificación descargada con
  /// las vueltas locales pendientes marcadas como provisionales.
  Future<LeaderboardSnapshot> readLeaderboard(String trackId) async {
    final cached = await _store.getCachedLeaderboard(trackId);
    final pendingLaps = await _store.getPendingLapsForTrack(trackId);
    final syncState = await _store.getTrackSyncState(trackId);
    final rejected =
        await _store.countByStatus('rejected', trackId: trackId);

    final merged = <String, _SortableBest>{};
    for (final row in cached) {
      merged[row.driverId] = _SortableBest(
        driverId: row.driverId,
        bestLapMs: row.bestLapMs,
        isProvisional: false,
      );
    }

    for (final lap in pendingLaps) {
      final current = merged[lap.driverId];
      if (current == null || lap.lapMs < current.bestLapMs) {
        merged[lap.driverId] = _SortableBest(
          driverId: lap.driverId,
          bestLapMs: lap.lapMs,
          recordedAt: lap.recordedAt,
          lapId: lap.id,
          isProvisional: true,
        );
      } else if (current.isProvisional && lap.lapMs == current.bestLapMs) {
        final olderAt = current.recordedAt == null ||
            lap.recordedAt.isBefore(current.recordedAt!);
        final sameAtLowerId = current.recordedAt != null &&
            lap.recordedAt.isAtSameMomentAs(current.recordedAt!) &&
            (current.lapId == null || lap.id.compareTo(current.lapId!) < 0);
        if (olderAt || sameAtLowerId) {
          merged[lap.driverId] = _SortableBest(
            driverId: lap.driverId,
            bestLapMs: lap.lapMs,
            recordedAt: lap.recordedAt,
            lapId: lap.id,
            isProvisional: true,
          );
        }
      }
    }

    final sorted = merged.values.toList()
      ..sort((left, right) {
        final byTime = left.bestLapMs.compareTo(right.bestLapMs);
        if (byTime != 0) return byTime;
        if (left.recordedAt != null && right.recordedAt != null) {
          final byDate = left.recordedAt!.compareTo(right.recordedAt!);
          if (byDate != 0) return byDate;
        }
        return left.driverId.compareTo(right.driverId);
      });

    final entries = [
      for (var i = 0; i < sorted.length; i++)
        LeaderboardEntry(
          position: i + 1,
          driverId: sorted[i].driverId,
          bestLapMs: sorted[i].bestLapMs,
          points: i < _f1Points.length ? _f1Points[i] : 0,
          isProvisional: sorted[i].isProvisional,
        ),
    ];

    return LeaderboardSnapshot(
      entries: entries,
      pendingCount: pendingLaps.length,
      rejectedCount: rejected,
      lastSyncedAt: syncState?.lastSyncedAt,
    );
  }

  /// Sincroniza pendientes en lotes de hasta 500 y luego refresca el leaderboard
  /// de cada circuito guardando clasificación y `server_time` en una transacción.
  Future<SyncSummary> synchronize() async {
    final pending = await _store.getPendingLaps();
    var accepted = 0;
    var duplicated = 0;
    var rejected = 0;

    for (var offset = 0; offset < pending.length; offset += _maxBatchSize) {
      final chunk = pending.sublist(
        offset,
        min(offset + _maxBatchSize, pending.length),
      );
      final http.Response response;
      try {
        response = await _client.post(
          Uri.parse('$apiBaseUrl/sync/batch'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'laps': chunk.map((lap) => lap.toApiJson()).toList(),
          }),
        );
      } catch (error) {
        throw SyncException('Sin conexión con el servidor: $error');
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SyncException(
          'No se pudo sincronizar el lote (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final results = decoded['results'] as List<dynamic>;
      for (final raw in results) {
        final item = raw as Map<String, dynamic>;
        final id = item['id']! as String;
        final status = item['status']! as String;
        switch (status) {
          case 'accepted':
            await _store.updateLapStatus(id: id, status: 'synced');
            accepted++;
            break;
          case 'duplicate':
            await _store.updateLapStatus(id: id, status: 'synced');
            duplicated++;
            break;
          case 'rejected':
            final reason = item['reason'] as String? ?? 'rejected';
            await _store.updateLapStatus(
              id: id,
              status: 'rejected',
              rejectReason: reason,
            );
            rejected++;
            break;
        }
      }
    }

    var tracksUpdated = 0;
    for (final track in catalogTracks) {
      final state = await _store.getTrackSyncState(track.id);
      final query = <String, String>{'track_id': track.id};
      if (state != null) {
        query['updated_after'] = state.serverTime.toUtc().toIso8601String();
      }
      final uri =
          Uri.parse('$apiBaseUrl/leaderboard').replace(queryParameters: query);

      final http.Response response;
      try {
        response = await _client.get(uri);
      } catch (error) {
        throw SyncException(
          'Error al descargar clasificación de ${track.name}: $error',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SyncException(
          'Error al descargar ${track.name} (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final changed = decoded['changed']! as bool;
      final serverTime = DateTime.parse(decoded['server_time']! as String).toUtc();

      List<CachedLeaderboardEntry>? entries;
      if (changed) {
        final rawEntries = decoded['entries'] as List<dynamic>;
        entries = rawEntries
            .map((raw) {
              final entry = raw as Map<String, dynamic>;
              return CachedLeaderboardEntry(
                trackId: track.id,
                driverId: entry['driver_id']! as String,
                bestLapMs: entry['best_lap_ms']! as int,
                position: entry['position']! as int,
                points: entry['points']! as int,
              );
            })
            .toList();
        tracksUpdated++;
      }

      await _store.replaceLeaderboardAndSyncState(
        trackId: track.id,
        serverTime: serverTime,
        lastSyncedAt: _clock().toUtc(),
        entries: entries,
      );
    }

    return SyncSummary(
      accepted: accepted,
      duplicated: duplicated,
      rejected: rejected,
      tracksUpdated: tracksUpdated,
    );
  }
}

class _SortableBest {
  const _SortableBest({
    required this.driverId,
    required this.bestLapMs,
    required this.isProvisional,
    this.recordedAt,
    this.lapId,
  });

  final String driverId;
  final int bestLapMs;
  final bool isProvisional;
  final DateTime? recordedAt;
  final String? lapId;
}
