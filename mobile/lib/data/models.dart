class LapRecord {
  const LapRecord({
    required this.id,
    required this.driverId,
    required this.trackId,
    required this.lapMs,
    required this.recordedAt,
    required this.syncStatus,
    this.rejectReason,
  });

  final String id;
  final String driverId;
  final String trackId;
  final int lapMs;
  final DateTime recordedAt;
  final String syncStatus; // 'pending' | 'synced' | 'rejected'
  final String? rejectReason;

  Map<String, Object?> toApiJson() => {
        'id': id,
        'driver_id': driverId,
        'track_id': trackId,
        'lap_ms': lapMs,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.position,
    required this.driverId,
    required this.bestLapMs,
    required this.points,
    this.isProvisional = false,
  });

  final int position;
  final String driverId;
  final int bestLapMs;
  final int points;
  final bool isProvisional;
}

class CachedLeaderboardEntry {
  const CachedLeaderboardEntry({
    required this.trackId,
    required this.driverId,
    required this.bestLapMs,
    required this.position,
    required this.points,
  });

  final String trackId;
  final String driverId;
  final int bestLapMs;
  final int position;
  final int points;
}

class TrackSyncState {
  const TrackSyncState({
    required this.trackId,
    required this.serverTime,
    required this.lastSyncedAt,
  });

  final String trackId;
  final DateTime serverTime;
  final DateTime lastSyncedAt;
}

class LeaderboardSnapshot {
  const LeaderboardSnapshot({
    required this.entries,
    required this.pendingCount,
    required this.rejectedCount,
    this.lastSyncedAt,
  });

  final List<LeaderboardEntry> entries;
  final int pendingCount;
  final int rejectedCount;
  final DateTime? lastSyncedAt;
}

class SyncSummary {
  const SyncSummary({
    required this.accepted,
    required this.duplicated,
    required this.rejected,
    required this.tracksUpdated,
  });

  final int accepted;
  final int duplicated;
  final int rejected;
  final int tracksUpdated;
}

class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}
