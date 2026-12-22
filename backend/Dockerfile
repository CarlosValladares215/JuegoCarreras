FROM rust:1-bookworm AS builder
WORKDIR /app
COPY Cargo.toml Cargo.lock* ./
COPY src ./src
COPY migrations ./migrations
RUN cargo build --release

FROM debian:bookworm-slim
COPY --from=builder /app/target/release/formula-uno-backend /usr/local/bin/formula-uno-backend
WORKDIR /app
COPY migrations ./migrations
EXPOSE 8080
CMD ["formula-uno-backend"]
