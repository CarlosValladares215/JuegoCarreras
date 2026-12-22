use std::sync::Arc;

use axum::{
    extract::{
        rejection::{JsonRejection, QueryRejection},
        Query, State,
    },
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::business::{BatchItemStatus, Lap, LapRecordStatus, RaceError, RaceService};

pub fn router(service: Arc<RaceService>) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/laps", post(create_lap))
        .route("/sync/batch", post(sync_batch))
        .route("/leaderboard", get(leaderboard))
        .with_state(service)
}

async fn health() -> impl IntoResponse {
    (StatusCode::OK, Json(serde_json::json!({ "status": "ok" })))
}

#[derive(Deserialize)]
struct LapRequest {
    id: Uuid,
    driver_id: String,
    track_id: String,
    lap_ms: i64,
    recorded_at: DateTime<Utc>,
}

impl From<LapRequest> for Lap {
    fn from(request: LapRequest) -> Self {
        Self {
            id: request.id,
            driver_id: request.driver_id,
            track_id: request.track_id,
            lap_ms: request.lap_ms,
            recorded_at: request.recorded_at,
        }
    }
}

#[derive(Serialize)]
struct LapResponse {
    id: Uuid,
    status: &'static str,
}

async fn create_lap(
    State(service): State<Arc<RaceService>>,
    payload: Result<Json<LapRequest>, JsonRejection>,
) -> Result<(StatusCode, Json<LapResponse>), ApiError> {
    let Json(request) = payload.map_err(|err| {
        ApiError::custom(
            StatusCode::UNPROCESSABLE_ENTITY,
            "invalid_payload",
            err.body_text(),
        )
    })?;
    let id = request.id;
    let outcome = service.record_lap(request.into()).await.map_err(ApiError::from)?;
    let (status, label) = match outcome {
        LapRecordStatus::Accepted => (StatusCode::CREATED, "accepted"),
        LapRecordStatus::Duplicate => (StatusCode::OK, "duplicate"),
    };
    Ok((status, Json(LapResponse { id, status: label })))
}

#[derive(Deserialize)]
struct BatchRequest {
    laps: Vec<LapRequest>,
}

#[derive(Serialize)]
struct BatchItemResponse {
    id: Uuid,
    status: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    reason: Option<&'static str>,
}

#[derive(Serialize)]
struct BatchResponse {
    results: Vec<BatchItemResponse>,
}

async fn sync_batch(
    State(service): State<Arc<RaceService>>,
    payload: Result<Json<BatchRequest>, JsonRejection>,
) -> Result<(StatusCode, Json<BatchResponse>), ApiError> {
    let Json(request) = payload.map_err(|err| {
        ApiError::custom(
            StatusCode::UNPROCESSABLE_ENTITY,
            "invalid_payload",
            err.body_text(),
        )
    })?;

    let results = service
        .record_batch(request.laps.into_iter().map(Into::into).collect())
        .await
        .map_err(ApiError::from)?
        .into_iter()
        .map(|item| match item.status {
            BatchItemStatus::Accepted => BatchItemResponse {
                id: item.id,
                status: "accepted",
                reason: None,
            },
            BatchItemStatus::Duplicate => BatchItemResponse {
                id: item.id,
                status: "duplicate",
                reason: None,
            },
            BatchItemStatus::Rejected { reason } => BatchItemResponse {
                id: item.id,
                status: "rejected",
                reason: Some(reason),
            },
        })
        .collect();

    Ok((StatusCode::OK, Json(BatchResponse { results })))
}

#[derive(Deserialize)]
struct LeaderboardQuery {
    track_id: String,
    updated_after: Option<String>,
}

#[derive(Serialize)]
struct LeaderboardEntryResponse {
    position: usize,
    driver_id: String,
    best_lap_ms: i64,
    points: u8,
}

#[derive(Serialize)]
struct LeaderboardResponse {
    track_id: String,
    changed: bool,
    server_time: String,
    entries: Vec<LeaderboardEntryResponse>,
}

async fn leaderboard(
    State(service): State<Arc<RaceService>>,
    query: Result<Query<LeaderboardQuery>, QueryRejection>,
) -> Result<Json<LeaderboardResponse>, ApiError> {
    let Query(query) = query.map_err(|err| {
        ApiError::custom(
            StatusCode::UNPROCESSABLE_ENTITY,
            "invalid_query",
            err.body_text(),
        )
    })?;

    if query.track_id.trim().is_empty() {
        return Err(ApiError::custom(
            StatusCode::UNPROCESSABLE_ENTITY,
            "missing_track_id",
            "query parameter track_id is required",
        ));
    }

    let updated_after = match query.updated_after {
        Some(raw) if !raw.trim().is_empty() => Some(
            DateTime::parse_from_rfc3339(&raw)
                .map(|dt| dt.with_timezone(&Utc))
                .map_err(|_| {
                    ApiError::custom(
                        StatusCode::UNPROCESSABLE_ENTITY,
                        "invalid_updated_after",
                        "updated_after must be a valid RFC 3339 UTC timestamp",
                    )
                })?,
        ),
        _ => None,
    };

    let result = service
        .leaderboard(&query.track_id, updated_after)
        .await
        .map_err(ApiError::from)?;

    Ok(Json(LeaderboardResponse {
        track_id: result.track_id,
        changed: result.changed,
        server_time: result.server_time.to_rfc3339_opts(chrono::SecondsFormat::Secs, true),
        entries: result
            .entries
            .into_iter()
            .map(|entry| LeaderboardEntryResponse {
                position: entry.position,
                driver_id: entry.driver_id,
                best_lap_ms: entry.best_lap_ms,
                points: entry.points,
            })
            .collect(),
    }))
}

struct ApiError {
    status: StatusCode,
    code: &'static str,
    message: String,
}

impl ApiError {
    fn custom(status: StatusCode, code: &'static str, message: impl Into<String>) -> Self {
        Self {
            status,
            code,
            message: message.into(),
        }
    }
}

impl From<RaceError> for ApiError {
    fn from(error: RaceError) -> Self {
        match error {
            RaceError::InvalidLapTime => Self::custom(
                StatusCode::UNPROCESSABLE_ENTITY,
                error.reason_code(),
                "lap_ms must be greater than 40000",
            ),
            RaceError::UnknownDriver => Self::custom(
                StatusCode::UNPROCESSABLE_ENTITY,
                error.reason_code(),
                "driver_id does not exist in catalog",
            ),
            RaceError::UnknownTrack => Self::custom(
                StatusCode::UNPROCESSABLE_ENTITY,
                error.reason_code(),
                "track_id does not exist in catalog",
            ),
            RaceError::InvalidBatchSize => Self::custom(
                StatusCode::UNPROCESSABLE_ENTITY,
                error.reason_code(),
                "batch must contain between 1 and 500 laps",
            ),
            RaceError::IdConflict => Self::custom(
                StatusCode::CONFLICT,
                error.reason_code(),
                "lap id already exists with different data",
            ),
            RaceError::Repository(ref message) => {
                eprintln!("race repository failure: {message}");
                Self::custom(
                    StatusCode::INTERNAL_SERVER_ERROR,
                    error.reason_code(),
                    "internal server error",
                )
            }
        }
    }
}

#[derive(Serialize)]
struct ErrorBody {
    error: ErrorDetail,
}

#[derive(Serialize)]
struct ErrorDetail {
    code: &'static str,
    message: String,
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (
            self.status,
            Json(ErrorBody {
                error: ErrorDetail {
                    code: self.code,
                    message: self.message,
                },
            }),
        )
            .into_response()
    }
}
