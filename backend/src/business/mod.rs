use std::sync::Arc;

use chrono::{DateTime, Duration, Utc};
use uuid::Uuid;

/// Tiempo mínimo válido de una vuelta (en milisegundos).
/// Vive en `business` porque es una regla de dominio independiente de HTTP o SQL.
pub const MIN_LAP_MS: i64 = 40_000;

/// Máximo de vueltas permitidas por lote en sincronización.
pub const MAX_BATCH_SIZE: usize = 500;

/// Puntuación estilo Fórmula 1 para las 10 primeras posiciones; del 11.º en adelante es 0.
const F1_POINTS: [u8; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/// Margen de seguridad (en segundos) que se resta al `server_time` antes de consultar
/// para evitar perder vueltas confirmadas concurrentemente durante el corte de sincronización.
pub const LEADERBOARD_CLOCK_MARGIN_SECS: i64 = 5;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Lap {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
}

/// Resultado atómico de persistir una vuelta considerando la clave de idempotencia `id`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SaveLapOutcome {
    Inserted,
    Duplicate,
    Conflict,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum LapRecordStatus {
    Accepted,
    Duplicate,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum BatchItemStatus {
    Accepted,
    Duplicate,
    Rejected { reason: &'static str },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BatchItemResult {
    pub id: Uuid,
    pub status: BatchItemStatus,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LeaderboardEntry {
    pub position: usize,
    pub driver_id: String,
    pub best_lap_ms: i64,
    pub points: u8,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LeaderboardResult {
    pub track_id: String,
    pub changed: bool,
    pub server_time: DateTime<Utc>,
    pub entries: Vec<LeaderboardEntry>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RepositoryError {
    Storage(String),
}

/// Contrato de persistencia definido en `business` para que las dependencias apunten hacia adentro
/// (`presentation -> business <- persistence`).
#[async_trait::async_trait]
pub trait RaceRepository: Send + Sync {
    async fn driver_exists(&self, driver_id: &str) -> Result<bool, RepositoryError>;

    async fn track_exists(&self, track_id: &str) -> Result<bool, RepositoryError>;

    async fn save_lap(&self, lap: &Lap) -> Result<SaveLapOutcome, RepositoryError>;

    async fn has_changes_since(
        &self,
        track_id: &str,
        updated_after: DateTime<Utc>,
    ) -> Result<bool, RepositoryError>;

    /// Devuelve la mejor vuelta de cada piloto en el circuito junto con `recorded_at` e `id`
    /// para que el desempate viva exclusivamente en la capa de negocio.
    async fn best_laps(
        &self,
        track_id: &str,
    ) -> Result<Vec<(String, i64, DateTime<Utc>, Uuid)>, RepositoryError>;
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RaceError {
    InvalidLapTime,
    UnknownDriver,
    UnknownTrack,
    InvalidBatchSize,
    IdConflict,
    Repository(String),
}

impl RaceError {
    pub fn reason_code(&self) -> &'static str {
        match self {
            Self::InvalidLapTime => "lap_too_fast",
            Self::UnknownDriver => "unknown_driver",
            Self::UnknownTrack => "unknown_track",
            Self::InvalidBatchSize => "invalid_batch_size",
            Self::IdConflict => "id_conflict",
            Self::Repository(_) => "internal_error",
        }
    }
}

pub struct RaceService {
    repository: Arc<dyn RaceRepository>,
}

impl RaceService {
    pub fn new(repository: Arc<dyn RaceRepository>) -> Self {
        Self { repository }
    }

    pub async fn record_lap(&self, lap: Lap) -> Result<LapRecordStatus, RaceError> {
        if lap.lap_ms <= MIN_LAP_MS {
            return Err(RaceError::InvalidLapTime);
        }
        if !self
            .repository
            .driver_exists(&lap.driver_id)
            .await
            .map_err(map_repository_error)?
        {
            return Err(RaceError::UnknownDriver);
        }
        if !self
            .repository
            .track_exists(&lap.track_id)
            .await
            .map_err(map_repository_error)?
        {
            return Err(RaceError::UnknownTrack);
        }

        match self
            .repository
            .save_lap(&lap)
            .await
            .map_err(map_repository_error)?
        {
            SaveLapOutcome::Inserted => Ok(LapRecordStatus::Accepted),
            SaveLapOutcome::Duplicate => Ok(LapRecordStatus::Duplicate),
            SaveLapOutcome::Conflict => Err(RaceError::IdConflict),
        }
    }

    /// Procesa un lote sin que una vuelta inválida o en conflicto cancele el resto.
    pub async fn record_batch(&self, laps: Vec<Lap>) -> Result<Vec<BatchItemResult>, RaceError> {
        if laps.is_empty() || laps.len() > MAX_BATCH_SIZE {
            return Err(RaceError::InvalidBatchSize);
        }

        let mut results = Vec::with_capacity(laps.len());
        for lap in laps {
            let id = lap.id;
            let status = match self.record_lap(lap).await {
                Ok(LapRecordStatus::Accepted) => BatchItemStatus::Accepted,
                Ok(LapRecordStatus::Duplicate) => BatchItemStatus::Duplicate,
                Err(err @ RaceError::Repository(_)) => return Err(err),
                Err(err) => BatchItemStatus::Rejected {
                    reason: err.reason_code(),
                },
            };
            results.push(BatchItemResult { id, status });
        }
        Ok(results)
    }

    /// Calcula el ranking completo del circuito usando un `server_time` tomado antes de leer
    /// (menos un margen de 5 s) para que el móvil no dependa de su propio reloj.
    pub async fn leaderboard(
        &self,
        track_id: &str,
        updated_after: Option<DateTime<Utc>>,
    ) -> Result<LeaderboardResult, RaceError> {
        if !self
            .repository
            .track_exists(track_id)
            .await
            .map_err(map_repository_error)?
        {
            return Err(RaceError::UnknownTrack);
        }

        let server_time = Utc::now() - Duration::seconds(LEADERBOARD_CLOCK_MARGIN_SECS);

        if let Some(cursor) = updated_after {
            let changed = self
                .repository
                .has_changes_since(track_id, cursor)
                .await
                .map_err(map_repository_error)?;
            if !changed {
                return Ok(LeaderboardResult {
                    track_id: track_id.to_owned(),
                    changed: false,
                    server_time,
                    entries: Vec::new(),
                });
            }
        }

        let mut best_laps = self
            .repository
            .best_laps(track_id)
            .await
            .map_err(map_repository_error)?;

        // Orden: mejor tiempo ascendente, desempate por `recorded_at` más antiguo y luego `id`.
        best_laps.sort_by(|left, right| {
            left.1
                .cmp(&right.1)
                .then_with(|| left.2.cmp(&right.2))
                .then_with(|| left.3.as_bytes().cmp(right.3.as_bytes()))
        });

        let entries = best_laps
            .into_iter()
            .enumerate()
            .map(|(index, (driver_id, best_lap_ms, _, _))| LeaderboardEntry {
                position: index + 1,
                driver_id,
                best_lap_ms,
                points: F1_POINTS.get(index).copied().unwrap_or(0),
            })
            .collect();

        Ok(LeaderboardResult {
            track_id: track_id.to_owned(),
            changed: true,
            server_time,
            entries,
        })
    }
}

fn map_repository_error(error: RepositoryError) -> RaceError {
    match error {
        RepositoryError::Storage(message) => RaceError::Repository(message),
    }
}

#[cfg(test)]
mod tests {
    use std::{
        collections::{HashMap, HashSet},
        sync::Mutex,
    };

    use chrono::TimeZone;

    use super::*;

    struct StoredLap {
        lap: Lap,
        received_at: DateTime<Utc>,
    }

    struct InMemoryRaceRepository {
        drivers: HashSet<String>,
        tracks: HashSet<String>,
        laps: Mutex<HashMap<Uuid, StoredLap>>,
        clock: Mutex<DateTime<Utc>>,
    }

    impl InMemoryRaceRepository {
        fn seeded() -> Self {
            let drivers = (1..=12).map(|n| format!("drv-{n:02}")).collect();
            let tracks = ["trk-costa", "trk-alpes", "trk-desierto"]
                .into_iter()
                .map(str::to_owned)
                .collect();
            let start = Utc.with_ymd_and_hms(2026, 1, 1, 12, 0, 0).unwrap();
            Self {
                drivers,
                tracks,
                laps: Mutex::new(HashMap::new()),
                clock: Mutex::new(start),
            }
        }
    }

    #[async_trait::async_trait]
    impl RaceRepository for InMemoryRaceRepository {
        async fn driver_exists(&self, driver_id: &str) -> Result<bool, RepositoryError> {
            Ok(self.drivers.contains(driver_id))
        }

        async fn track_exists(&self, track_id: &str) -> Result<bool, RepositoryError> {
            Ok(self.tracks.contains(track_id))
        }

        async fn save_lap(&self, lap: &Lap) -> Result<SaveLapOutcome, RepositoryError> {
            let mut laps = self.laps.lock().unwrap();
            if let Some(existing) = laps.get(&lap.id) {
                return if existing.lap == *lap {
                    Ok(SaveLapOutcome::Duplicate)
                } else {
                    Ok(SaveLapOutcome::Conflict)
                };
            }
            let mut clock = self.clock.lock().unwrap();
            *clock += Duration::seconds(1);
            laps.insert(
                lap.id,
                StoredLap {
                    lap: lap.clone(),
                    received_at: *clock,
                },
            );
            Ok(SaveLapOutcome::Inserted)
        }

        async fn has_changes_since(
            &self,
            track_id: &str,
            updated_after: DateTime<Utc>,
        ) -> Result<bool, RepositoryError> {
            let laps = self.laps.lock().unwrap();
            Ok(laps
                .values()
                .any(|item| item.lap.track_id == track_id && item.received_at > updated_after))
        }

        async fn best_laps(
            &self,
            track_id: &str,
        ) -> Result<Vec<(String, i64, DateTime<Utc>, Uuid)>, RepositoryError> {
            let laps = self.laps.lock().unwrap();
            let mut best: HashMap<String, (i64, DateTime<Utc>, Uuid)> = HashMap::new();
            for item in laps.values().filter(|item| item.lap.track_id == track_id) {
                let lap = &item.lap;
                let candidate = (lap.lap_ms, lap.recorded_at, lap.id);
                best.entry(lap.driver_id.clone())
                    .and_modify(|current| {
                        let ord = candidate
                            .0
                            .cmp(&current.0)
                            .then_with(|| candidate.1.cmp(&current.1))
                            .then_with(|| candidate.2.as_bytes().cmp(current.2.as_bytes()));
                        if ord.is_lt() {
                            *current = candidate;
                        }
                    })
                    .or_insert(candidate);
            }
            Ok(best
                .into_iter()
                .map(|(driver_id, (lap_ms, recorded_at, id))| (driver_id, lap_ms, recorded_at, id))
                .collect())
        }
    }

    fn setup() -> (RaceService, DateTime<Utc>) {
        let repo = Arc::new(InMemoryRaceRepository::seeded());
        let start = Utc.with_ymd_and_hms(2026, 1, 1, 12, 0, 0).unwrap();
        (RaceService::new(repo), start)
    }

    fn lap(id: Uuid, driver_id: &str, track_id: &str, lap_ms: i64, at: DateTime<Utc>) -> Lap {
        Lap {
            id,
            driver_id: driver_id.to_owned(),
            track_id: track_id.to_owned(),
            lap_ms,
            recorded_at: at,
        }
    }

    #[tokio::test]
    async fn lap_time_boundary_rejects_40000_and_accepts_40001() {
        let (service, now) = setup();
        assert_eq!(
            service
                .record_lap(lap(Uuid::new_v4(), "drv-01", "trk-costa", 40_000, now))
                .await,
            Err(RaceError::InvalidLapTime)
        );
        assert_eq!(
            service
                .record_lap(lap(Uuid::new_v4(), "drv-01", "trk-costa", 40_001, now))
                .await,
            Ok(LapRecordStatus::Accepted)
        );
    }

    #[tokio::test]
    async fn rejects_unknown_driver_and_track() {
        let (service, now) = setup();
        assert_eq!(
            service
                .record_lap(lap(Uuid::new_v4(), "drv-99", "trk-costa", 70_000, now))
                .await,
            Err(RaceError::UnknownDriver)
        );
        assert_eq!(
            service
                .record_lap(lap(Uuid::new_v4(), "drv-01", "trk-marte", 70_000, now))
                .await,
            Err(RaceError::UnknownTrack)
        );
    }

    #[tokio::test]
    async fn idempotent_resend_and_conflict_detection() {
        let (service, now) = setup();
        let id = Uuid::new_v4();
        let original = lap(id, "drv-01", "trk-costa", 72_500, now);

        assert_eq!(
            service.record_lap(original.clone()).await,
            Ok(LapRecordStatus::Accepted)
        );
        assert_eq!(
            service.record_lap(original).await,
            Ok(LapRecordStatus::Duplicate)
        );

        let altered = lap(id, "drv-01", "trk-costa", 72_501, now);
        assert_eq!(service.record_lap(altered).await, Err(RaceError::IdConflict));
    }

    #[tokio::test]
    async fn batch_handles_valid_duplicate_and_invalid_without_aborting() {
        let (service, now) = setup();
        let existing_id = Uuid::new_v4();
        service
            .record_lap(lap(existing_id, "drv-01", "trk-costa", 70_000, now))
            .await
            .unwrap();

        let valid_id = Uuid::new_v4();
        let fast_id = Uuid::new_v4();
        let conflict_id = existing_id;
        let unknown_driver_id = Uuid::new_v4();

        let results = service
            .record_batch(vec![
                lap(valid_id, "drv-02", "trk-costa", 71_000, now),
                lap(existing_id, "drv-01", "trk-costa", 70_000, now),
                lap(fast_id, "drv-03", "trk-costa", 40_000, now),
                lap(conflict_id, "drv-01", "trk-costa", 88_000, now),
                lap(unknown_driver_id, "drv-99", "trk-costa", 72_000, now),
            ])
            .await
            .unwrap();

        assert_eq!(
            results,
            vec![
                BatchItemResult {
                    id: valid_id,
                    status: BatchItemStatus::Accepted,
                },
                BatchItemResult {
                    id: existing_id,
                    status: BatchItemStatus::Duplicate,
                },
                BatchItemResult {
                    id: fast_id,
                    status: BatchItemStatus::Rejected {
                        reason: "lap_too_fast",
                    },
                },
                BatchItemResult {
                    id: conflict_id,
                    status: BatchItemStatus::Rejected {
                        reason: "id_conflict",
                    },
                },
                BatchItemResult {
                    id: unknown_driver_id,
                    status: BatchItemStatus::Rejected {
                        reason: "unknown_driver",
                    },
                },
            ]
        );
    }

    #[tokio::test]
    async fn leaderboard_ranks_best_lap_breaks_ties_and_scores_through_eleventh() {
        let (service, now) = setup();

        // Piloto 1 registra dos vueltas; solo cuenta la mejor (70_000).
        service
            .record_lap(lap(Uuid::new_v4(), "drv-01", "trk-costa", 75_000, now))
            .await
            .unwrap();
        service
            .record_lap(lap(
                Uuid::new_v4(),
                "drv-01",
                "trk-costa",
                70_000,
                now + Duration::seconds(5),
            ))
            .await
            .unwrap();

        // Empate exacto entre drv-02 y drv-03 en 70_000: gana drv-02 por `recorded_at` más antiguo.
        service
            .record_lap(lap(
                Uuid::new_v4(),
                "drv-03",
                "trk-costa",
                70_000,
                now + Duration::seconds(4),
            ))
            .await
            .unwrap();
        service
            .record_lap(lap(
                Uuid::new_v4(),
                "drv-02",
                "trk-costa",
                70_000,
                now + Duration::seconds(2),
            ))
            .await
            .unwrap();

        // Pilotos 4 al 12 con tiempos ascendentes para comprobar puntos (10.º = 1, 11.º = 0, 12.º = 0).
        for idx in 4..=12 {
            let driver = format!("drv-{idx:02}");
            service
                .record_lap(lap(
                    Uuid::new_v4(),
                    &driver,
                    "trk-costa",
                    70_000 + i64::from(idx) * 100,
                    now + Duration::seconds(i64::from(idx)),
                ))
                .await
                .unwrap();
        }

        // Empate exacto en tiempo y fecha entre dos pilotos adicionales se resolvería por id;
        // aquí verificamos el orden completo del leaderboard.
        let board = service.leaderboard("trk-costa", None).await.unwrap();
        assert!(board.changed);
        assert_eq!(board.entries.len(), 12);
        assert_eq!(board.entries[0].driver_id, "drv-02");
        assert_eq!(board.entries[0].position, 1);
        assert_eq!(board.entries[0].points, 25);

        assert_eq!(board.entries[1].driver_id, "drv-03");
        assert_eq!(board.entries[1].position, 2);
        assert_eq!(board.entries[1].points, 18);

        assert_eq!(board.entries[2].driver_id, "drv-01");
        assert_eq!(board.entries[2].position, 3);
        assert_eq!(board.entries[2].points, 15);

        assert_eq!(board.entries[9].position, 10);
        assert_eq!(board.entries[9].points, 1);

        assert_eq!(board.entries[10].position, 11);
        assert_eq!(board.entries[10].points, 0);

        assert_eq!(board.entries[11].position, 12);
        assert_eq!(board.entries[11].points, 0);

        // Sin cambios posteriores devuelve `changed = false` y lista vacía.
        let unchanged = service
            .leaderboard("trk-costa", Some(now + Duration::minutes(10)))
            .await
            .unwrap();
        assert!(!unchanged.changed);
        assert!(unchanged.entries.is_empty());
    }
}
