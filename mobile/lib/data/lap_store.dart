import 'package:path/path.dart' as paths;
import 'package:sqflite/sqflite.dart';

import 'catalog.dart';
import 'models.dart';

/// Contrato de persistencia local para desacoplar la lógica de sincronización de SQLite
/// y permitir pruebas unitarias rápidas en memoria.
abstract class LapStore {
  Future<void> insertLap(LapRecord lap);

  Future<List<LapRecord>> getPendingLaps();

  Future<int> countByStatus(String status, {String? trackId});

  Future<void> updateLapStatus({
    required String id,
    required String status,
    String? rejectReason,
  });

  Future<List<LapRecord>> getPendingLapsForTrack(String trackId);

  Future<List<CachedLeaderboardEntry>> getCachedLeaderboard(String trackId);

  Future<TrackSyncState?> getTrackSyncState(String trackId);

  /// Guarda la clasificación descargada y el nuevo `server_time` en una sola transacción
  /// para evitar estados intermedios si la app se cierra a mitad de la actualización.
  Future<void> replaceLeaderboardAndSyncState({
    required String trackId,
    required DateTime serverTime,
    required DateTime lastSyncedAt,
    required List<CachedLeaderboardEntry>? entries,
  });
}

class SqliteLapStore implements LapStore {
  Database? _database;

  Future<Database> get _db async {
    if (_database != null) return _database!;
    final databasePath = paths.join(await getDatabasesPath(), 'formula_uno.db');
    _database = await openDatabase(
      databasePath,
      version: 2,
      onCreate: (db, version) async => _createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        // Migración simple didáctica al nuevo catálogo con IDs de texto y estado `rejected`.
        await db.execute('DROP TABLE IF EXISTS laps');
        await db.execute('DROP TABLE IF EXISTS leaderboard_cache');
        await db.execute('DROP TABLE IF EXISTS sync_metadata');
        await db.execute('DROP TABLE IF EXISTS track_sync_state');
        await db.execute('DROP TABLE IF EXISTS drivers');
        await db.execute('DROP TABLE IF EXISTS tracks');
        await _createSchema(db);
      },
    );
    return _database!;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE drivers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        team TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE tracks (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE laps (
        id TEXT PRIMARY KEY,
        driver_id TEXT NOT NULL REFERENCES drivers (id),
        track_id TEXT NOT NULL REFERENCES tracks (id),
        lap_ms INTEGER NOT NULL,
        recorded_at TEXT NOT NULL,
        sync_status TEXT NOT NULL CHECK (sync_status IN ('pending', 'synced', 'rejected')),
        reject_reason TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE leaderboard_cache (
        track_id TEXT NOT NULL,
        driver_id TEXT NOT NULL,
        best_lap_ms INTEGER NOT NULL,
        position INTEGER NOT NULL,
        points INTEGER NOT NULL,
        PRIMARY KEY (track_id, driver_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE track_sync_state (
        track_id TEXT PRIMARY KEY,
        server_time TEXT NOT NULL,
        last_synced_at TEXT NOT NULL
      )
    ''');

    final seed = db.batch();
    for (final driver in catalogDrivers) {
      seed.insert('drivers', {
        'id': driver.id,
        'name': driver.name,
        'team': driver.team,
      });
    }
    for (final track in catalogTracks) {
      seed.insert('tracks', {
        'id': track.id,
        'name': track.name,
      });
    }
    await seed.commit(noResult: true);
  }

  @override
  Future<void> insertLap(LapRecord lap) async {
    final db = await _db;
    await db.insert('laps', {
      'id': lap.id,
      'driver_id': lap.driverId,
      'track_id': lap.trackId,
      'lap_ms': lap.lapMs,
      'recorded_at': lap.recordedAt.toUtc().toIso8601String(),
      'sync_status': lap.syncStatus,
      'reject_reason': lap.rejectReason,
    });
  }

  @override
  Future<List<LapRecord>> getPendingLaps() async {
    final db = await _db;
    final rows = await db.query(
      'laps',
      where: "sync_status = 'pending'",
      orderBy: 'recorded_at ASC, id ASC',
    );
    return rows.map(_rowToLap).toList();
  }

  @override
  Future<List<LapRecord>> getPendingLapsForTrack(String trackId) async {
    final db = await _db;
    final rows = await db.query(
      'laps',
      where: "sync_status = 'pending' AND track_id = ?",
      whereArgs: [trackId],
      orderBy: 'recorded_at ASC, id ASC',
    );
    return rows.map(_rowToLap).toList();
  }

  @override
  Future<int> countByStatus(String status, {String? trackId}) async {
    final db = await _db;
    final result = trackId == null
        ? await db.rawQuery(
            'SELECT COUNT(*) AS total FROM laps WHERE sync_status = ?',
            [status],
          )
        : await db.rawQuery(
            'SELECT COUNT(*) AS total FROM laps WHERE sync_status = ? AND track_id = ?',
            [status, trackId],
          );
    return (result.single['total'] as int?) ?? 0;
  }

  @override
  Future<void> updateLapStatus({
    required String id,
    required String status,
    String? rejectReason,
  }) async {
    final db = await _db;
    await db.update(
      'laps',
      {
        'sync_status': status,
        'reject_reason': rejectReason,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<List<CachedLeaderboardEntry>> getCachedLeaderboard(
      String trackId) async {
    final db = await _db;
    final rows = await db.query(
      'leaderboard_cache',
      where: 'track_id = ?',
      whereArgs: [trackId],
      orderBy: 'position ASC',
    );
    return rows
        .map(
          (row) => CachedLeaderboardEntry(
            trackId: row['track_id']! as String,
            driverId: row['driver_id']! as String,
            bestLapMs: row['best_lap_ms']! as int,
            position: row['position']! as int,
            points: row['points']! as int,
          ),
        )
        .toList();
  }

  @override
  Future<TrackSyncState?> getTrackSyncState(String trackId) async {
    final db = await _db;
    final rows = await db.query(
      'track_sync_state',
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return TrackSyncState(
      trackId: row['track_id']! as String,
      serverTime: DateTime.parse(row['server_time']! as String).toUtc(),
      lastSyncedAt: DateTime.parse(row['last_synced_at']! as String).toUtc(),
    );
  }

  @override
  Future<void> replaceLeaderboardAndSyncState({
    required String trackId,
    required DateTime serverTime,
    required DateTime lastSyncedAt,
    required List<CachedLeaderboardEntry>? entries,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      if (entries != null) {
        await txn.delete(
          'leaderboard_cache',
          where: 'track_id = ?',
          whereArgs: [trackId],
        );
        for (final entry in entries) {
          await txn.insert(
            'leaderboard_cache',
            {
              'track_id': trackId,
              'driver_id': entry.driverId,
              'best_lap_ms': entry.bestLapMs,
              'position': entry.position,
              'points': entry.points,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await txn.insert(
        'track_sync_state',
        {
          'track_id': trackId,
          'server_time': serverTime.toUtc().toIso8601String(),
          'last_synced_at': lastSyncedAt.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  LapRecord _rowToLap(Map<String, Object?> row) => LapRecord(
        id: row['id']! as String,
        driverId: row['driver_id']! as String,
        trackId: row['track_id']! as String,
        lapMs: row['lap_ms']! as int,
        recordedAt: DateTime.parse(row['recorded_at']! as String).toUtc(),
        syncStatus: row['sync_status']! as String,
        rejectReason: row['reject_reason'] as String?,
      );
}
