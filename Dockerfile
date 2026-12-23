FROM node:22-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
ENV PATH="/root/.local/bin:$PATH"

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    curl \
    git \
    ca-certificates \
    python3 \
    python3-pip \
    python3-venv \
    build-essential \
    xz-utils \
    unzip \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Install GitHub CLI
RUN apt-get update && apt-get install -y --no-install-recommends gh \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Install opencode
RUN npm install -g opencode-ai

# Install Claude Code
RUN curl -fsSL https://claude.ai/install.sh | bash

# Install Hermes Agent (headless, skip browser automation)
RUN curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash -s -- --skip-browser

# Install multica CLI
RUN curl -fsSL https://raw.githubusercontent.com/multica-ai/multica/main/scripts/install.sh | bash

# Install Kiro CLI (pinned; override with --build-arg KIRO_CLI_VERSION=x.y.z).
# The official installer verifies the package SHA-256 and picks the glibc or
# musl build for the target architecture. Authenticate at runtime with the
# KIRO_API_KEY environment variable; never bake credentials into the image.
ARG KIRO_CLI_VERSION=3.13.0
RUN curl -fsSL https://cli.kiro.dev/install \
      | bash -s -- --version "${KIRO_CLI_VERSION}" --force --no-modify-path \
    && kiro-cli --version

WORKDIR /workspace

CMD export MULTICA_DAEMON_DEVICE_NAME="${HOSTNAME}" && \
    multica daemon start --foreground
