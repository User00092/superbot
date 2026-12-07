
# Stage 1: Build SuperBot
FROM rust:bookworm AS builder

WORKDIR /build

RUN apt-get update && apt-get install -y \
    build-essential \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

COPY . .

RUN cargo build --release --locked

# Stage 2: Runtime
FROM node:24-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    ca-certificates \
    curl \
    git \
    bash \
    python3 \
    python3-pip \
    build-essential \
    ripgrep \
    jq \
    unzip \
    openssh-client \
    tzdata \
    tini \
    && rm -rf /var/lib/apt/lists/*

# Install supported AI agent CLIs
RUN npm install -g \
    @anthropic-ai/claude-code \
    @openai/codex \
    @mariozechner/pi-coding-agent \
    && npm cache clean --force

# Copy SuperBot binaries
COPY --from=builder /build/target/release/botd /usr/local/bin/botd
COPY --from=builder /build/target/release/botctl /usr/local/bin/botctl

# Run as non-root user
RUN mkdir -p /app/data /app/workspace \
    && chown -R node:node /app

ENV HOME=/home/node \
    HOST=0.0.0.0 \
    PORT=3000 \
    DATA_DIR=/app/data \
    WORKSPACE_DIR=/app/workspace \
    DEFAULT_HARNESS=claude \
    SCREENS=off \
    TZ=America/New_York

WORKDIR /app

USER node

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD curl -fsS http://127.0.0.1:3000/healthz || exit 1

ENTRYPOINT ["/usr/bin/tini", "--"]

CMD ["/usr/local/bin/botd"]
