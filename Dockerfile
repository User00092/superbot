
FROM rust:bookworm AS builder

WORKDIR /build

RUN apt-get update && apt-get install -y \
    build-essential pkg-config clang \
    libx264-dev libyuv-dev libopus-dev \
    esbuild \
    && rm -rf /var/lib/apt/lists/*

COPY . .

RUN cargo build --release --locked

RUN cargo install --locked \
    --version 0.3.5 \
    voxl-server \
    --no-default-features \
    --root /opt/voxl

# Runtime
FROM node:24-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

ARG AB_VERSION=v0.43.0
ARG AD_VERSION=v1.3.1

# Desktop, browser and development dependencies
RUN apt-get update && apt-get install -y \
    ca-certificates curl wget git bash \
    python3 python3-pip build-essential \
    ripgrep jq unzip openssh-client tzdata \
    tini caddy \
    xvfb openbox x11-utils \
    dbus-x11 at-spi2-core \
    fonts-noto-core fonts-noto-color-emoji \
    libx264-dev libyuv-dev libopus-dev \
    && rm -rf /var/lib/apt/lists/*

# Coding agents
RUN npm install -g \
    @anthropic-ai/claude-code \
    @openai/codex \
    @mariozechner/pi-coding-agent \
    && npm cache clean --force

# SuperBot
COPY --from=builder /build/target/release/botd /usr/local/bin/botd
COPY --from=builder /build/target/release/botctl /usr/local/bin/botctl

# Voxl live desktop streaming
COPY --from=builder /opt/voxl/bin/ /usr/local/bin/

# Agent Browser
RUN curl -fsSL \
    "https://github.com/vercel-labs/agent-browser/releases/download/${AB_VERSION}/agent-browser-linux-x64" \
    -o /usr/local/bin/agent-browser \
    && chmod +x /usr/local/bin/agent-browser \
    && agent-browser install --with-deps

# Agent Browser skills
RUN mkdir -p /opt/computer/share \
    && git clone --depth 1 \
        --branch "${AB_VERSION}" \
        --filter=blob:none \
        --sparse \
        https://github.com/vercel-labs/agent-browser.git \
        /tmp/agent-browser \
    && git -C /tmp/agent-browser sparse-checkout set skill-data \
    && cp -r /tmp/agent-browser/skill-data \
        /opt/computer/share/agent-browser-skills \
    && rm -rf /tmp/agent-browser

# Agent Desktop
RUN mkdir -p /tmp/agent-desktop \
    && curl -fsSL \
        "https://github.com/vercel-labs/agent-desktop/releases/download/${AD_VERSION}/agent-desktop-${AD_VERSION}-x86_64-unknown-linux-gnu.tar.gz" \
        | tar -xz -C /tmp/agent-desktop \
    && mv /tmp/agent-desktop/agent-desktop* /usr/local/bin/ \
    && rm -rf /tmp/agent-desktop

# Persistent directories
RUN mkdir -p \
    /app/data \
    /app/workspace \
    /tmp/.X11-unix \
    && chmod 1777 /tmp/.X11-unix \
    && chown -R node:node /app

COPY Caddyfile /etc/caddy/Caddyfile
COPY start.sh /usr/local/bin/start-superbot

RUN chmod +x /usr/local/bin/start-superbot

ENV HOME=/home/node \
    HOST=127.0.0.1 \
    PORT=3000 \
    DATA_DIR=/app/data \
    WORKSPACE_DIR=/app/workspace \
    DEFAULT_HARNESS=claude \
    SCREENS=on \
    MAX_SCREENS=3 \
    SCREEN_BASE=100 \
    SCREEN_SIZE=1280x800 \
    SCREEN_IDLE_MINUTES=10 \
    AGENT_BROWSER_SKILLS_DIR=/opt/computer/share/agent-browser-skills \
    TZ=America/New_York

USER node

# Install Chrome for the actual bot user
RUN agent-browser install

WORKDIR /app

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s \
    CMD curl -fsS http://127.0.0.1:8080/healthz || exit 1

ENTRYPOINT ["/usr/bin/tini", "--"]

CMD ["/usr/local/bin/start-superbot"]
