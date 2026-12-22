use chrono::{DateTime, Utc};
use sqlx::{PgPool, Row};
use uuid::Uuid;

use crate::business::{Lap, RaceRepository, RepositoryError, SaveLapOutcome};

pub struct PgRaceRepository {
    pool: PgPool,
}

impl PgRaceRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait::async_trait]
impl RaceRepository for PgRaceRepository {
    async fn driver_exists(&self, driver_id: &str) -> Result<bool, RepositoryError> {
        let row = sqlx::query("SELECT EXISTS (SELECT 1 FROM drivers WHERE id = $1) AS ok")
            .bind(driver_id)
            .fetch_one(&self.pool)
            .await
            .map_err(storage_error)?;
        row.try_get("ok").map_err(storage_error)
    }

    async fn track_exists(&self, track_id: &str) -> Result<bool, RepositoryError> {
        let row = sqlx::query("SELECT EXISTS (SELECT 1 FROM tracks WHERE id = $1) AS ok")
            .bind(track_id)
            .fetch_one(&self.pool)
            .await
            .map_err(storage_error)?;
        row.try_get("ok").map_err(storage_error)
    }

    async fn save_lap(&self, lap: &Lap) -> Result<SaveLapOutcome, RepositoryError> {
        // `ON CONFLICT (id) DO NOTHING` garantiza atomicidad ante envíos concurrentes.
        let inserted = sqlx::query(
            "INSERT INTO laps (id, driver_id, track_id, lap_ms, recorded_at) \
             VALUES ($1, $2, $3, $4, $5) \
             ON CONFLICT (id) DO NOTHING",
        )
        .bind(lap.id)
        .bind(&lap.driver_id)
        .bind(&lap.track_id)
        .bind(lap.lap_ms)
        .bind(lap.recorded_at)
        .execute(&self.pool)
        .await
        .map_err(storage_error)?;

        if inserted.rows_affected() == 1 {
            return Ok(SaveLapOutcome::Inserted);
        }

        let existing = sqlx::query(
            "SELECT driver_id, track_id, lap_ms, recorded_at FROM laps WHERE id = $1",
        )
        .bind(lap.id)
        .fetch_one(&self.pool)
        .await
        .map_err(storage_error)?;

        let existing_driver: String = existing.try_get("driver_id").map_err(storage_error)?;
        let existing_track: String = existing.try_get("track_id").map_err(storage_error)?;
        let existing_ms: i64 = existing.try_get("lap_ms").map_err(storage_error)?;
        let existing_at: DateTime<Utc> = existing.try_get("recorded_at").map_err(storage_error)?;

        if existing_driver == lap.driver_id
            && existing_track == lap.track_id
            && existing_ms == lap.lap_ms
            && existing_at == lap.recorded_at
        {
            Ok(SaveLapOutcome::Duplicate)
        } else {
            Ok(SaveLapOutcome::Conflict)
        }
    }

    async fn has_changes_since(
        &self,
        track_id: &str,
        updated_after: DateTime<Utc>,
    ) -> Result<bool, RepositoryError> {
        let row = sqlx::query(
            "SELECT EXISTS (\
                SELECT 1 FROM laps WHERE track_id = $1 AND received_at > $2\
             ) AS changed",
        )
        .bind(track_id)
        .bind(updated_after)
        .fetch_one(&self.pool)
        .await
        .map_err(storage_error)?;
        row.try_get("changed").map_err(storage_error)
    }

    async fn best_laps(
        &self,
        track_id: &str,
    ) -> Result<Vec<(String, i64, DateTime<Utc>, Uuid)>, RepositoryError> {
        let rows = sqlx::query(
            "SELECT DISTINCT ON (driver_id) driver_id, lap_ms, recorded_at, id \
             FROM laps \
             WHERE track_id = $1 \
             ORDER BY driver_id, lap_ms ASC, recorded_at ASC, id ASC",
        )
        .bind(track_id)
        .fetch_all(&self.pool)
        .await
        .map_err(storage_error)?;

        rows.into_iter()
            .map(|row| {
                Ok((
                    row.try_get("driver_id").map_err(storage_error)?,
                    row.try_get("lap_ms").map_err(storage_error)?,
                    row.try_get("recorded_at").map_err(storage_error)?,
                    row.try_get("id").map_err(storage_error)?,
                ))
            })
            .collect()
    }
}

fn storage_error(error: sqlx::Error) -> RepositoryError {
    RepositoryError::Storage(error.to_string())
}
