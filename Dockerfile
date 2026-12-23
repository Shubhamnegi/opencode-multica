# Public, credential-free worker image for Multica agent runtimes.
# Everything installed here is public and version-pinned. Private tools,
# configuration and credentials are supplied at deploy time (Kubernetes
# Secrets/ConfigMaps and an init container), never baked into this image.
ARG UV_VERSION=0.14.0
FROM ghcr.io/astral-sh/uv:${UV_VERSION} AS uv

FROM node:22-bookworm-slim

ARG TARGETARCH
ARG OPENCODE_VERSION=1.19.6
ARG CLAUDE_CODE_VERSION=2.1.357
ARG HERMES_COMMIT=a6a705983d77be85fa50121eb5f7768f4f6c321d
ARG MULTICA_VERSION=0.17.1
ARG KIRO_CLI_VERSION=3.13.0
ARG UV_VERSION=0.14.0
ARG GITHUB_MCP_SERVER_VERSION=2.3.0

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
    jq \
    ripgrep \
    procps \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Install GitHub CLI
RUN apt-get update && apt-get install -y --no-install-recommends gh \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# uv / uvx (pinned). Lets MCP servers run with `uvx <package>==<version>`.
COPY --from=uv /uv /uvx /usr/local/bin/

# GitHub MCP server (pinned, SHA-256 verified). Not on PyPI or npm.
RUN set -eux; \
    case "${TARGETARCH}" in amd64) ga=x86_64 ;; arm64) ga=arm64 ;; *) echo "unsupported arch: ${TARGETARCH}" >&2; exit 1 ;; esac; \
    base="https://github.com/github/github-mcp-server/releases/download/v${GITHUB_MCP_SERVER_VERSION}"; \
    f="github-mcp-server_Linux_${ga}.tar.gz"; \
    cd /tmp; \
    curl -fsSL -o "$f" "${base}/${f}"; \
    curl -fsSL -o sums.txt "${base}/github-mcp-server_${GITHUB_MCP_SERVER_VERSION}_checksums.txt"; \
    grep " ${f}\$" sums.txt | sha256sum -c -; \
    tar -xzf "$f" -C /usr/local/bin github-mcp-server; \
    rm -f "$f" sums.txt

# Multica CLI / daemon (pinned, SHA-256 verified).
RUN set -eux; \
    base="https://github.com/multica-ai/multica/releases/download/v${MULTICA_VERSION}"; \
    f="multica-cli-${MULTICA_VERSION}-linux-${TARGETARCH}.tar.gz"; \
    cd /tmp; \
    curl -fsSL -o "$f" "${base}/${f}"; \
    curl -fsSL -o checksums.txt "${base}/checksums.txt"; \
    grep " ${f}\$" checksums.txt | sha256sum -c -; \
    tar -xzf "$f" -C /usr/local/bin multica; \
    rm -f "$f" checksums.txt

# Install opencode
RUN npm install -g "opencode-ai@${OPENCODE_VERSION}"

# Install Claude Code
RUN curl -fsSL https://claude.ai/install.sh | bash -s -- "${CLAUDE_CODE_VERSION}"

# Install Hermes Agent (headless, skip browser automation), pinned to a commit
RUN curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash -s -- --skip-browser --commit "${HERMES_COMMIT}"

# Install Kiro CLI (pinned). The installer verifies the package SHA-256 and
# picks the glibc or musl build for the target architecture. Authenticate at
# runtime with the KIRO_API_KEY environment variable.
RUN curl -fsSL https://cli.kiro.dev/install \
      | bash -s -- --version "${KIRO_CLI_VERSION}" --force --no-modify-path \
    && kiro-cli --version

# Record the pinned versions so CI and operators can check what this image holds.
RUN printf '%s\n' \
      "OPENCODE_VERSION=${OPENCODE_VERSION}" \
      "CLAUDE_CODE_VERSION=${CLAUDE_CODE_VERSION}" \
      "HERMES_COMMIT=${HERMES_COMMIT}" \
      "MULTICA_VERSION=${MULTICA_VERSION}" \
      "KIRO_CLI_VERSION=${KIRO_CLI_VERSION}" \
      "UV_VERSION=${UV_VERSION}" \
      "GITHUB_MCP_SERVER_VERSION=${GITHUB_MCP_SERVER_VERSION}" \
      > /etc/worker-tool-versions

# uv must use the image's Python, never download another one at runtime.
ENV UV_PYTHON_DOWNLOADS=never

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

WORKDIR /workspace

# With no arguments the container runs the Multica daemon (as PID 1, so it
# receives SIGTERM). Any arguments run as a command, e.g. `multica login`.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
