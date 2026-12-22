mod business;
mod persistence;
mod presentation;

use std::{env, sync::Arc};

use business::RaceService;
use persistence::PgRaceRepository;
use sqlx::postgres::PgPoolOptions;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let database_url = env::var("DATABASE_URL")?;
    let bind_address = env::var("BIND_ADDRESS").unwrap_or_else(|_| "0.0.0.0:8080".to_owned());
    let pool = PgPoolOptions::new()
        .max_connections(10)
        .connect(&database_url)
        .await?;

    sqlx::migrate!("./migrations").run(&pool).await?;

    let repository = Arc::new(PgRaceRepository::new(pool));
    let service = Arc::new(RaceService::new(repository));
    let listener = tokio::net::TcpListener::bind(&bind_address).await?;
    println!("Formula Uno API listening on {bind_address}");
    axum::serve(listener, presentation::router(service)).await?;
    Ok(())
}
