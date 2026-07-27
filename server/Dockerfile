# pixel-game-server
FROM rust:1-bookworm AS builder
WORKDIR /app

COPY Cargo.toml Cargo.lock ./
COPY src ./src
RUN cargo build --release

FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /app/target/release/pixel-game-server /usr/local/bin/pixel-game-server

ENV PORT=8080 \
    ASSETS_ROOT=/app/assets \
    RUST_LOG=info

EXPOSE 8080
CMD ["pixel-game-server"]