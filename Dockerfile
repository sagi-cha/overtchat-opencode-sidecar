# OvertChat Host Connector + OpenCode v2 sidecar.
#
# Bump CONNECTOR_VERSION / OPENCODE_VERSION (and the *_SHA256 values) to update.
# Build args:
#   CONNECTOR_VERSION=0.25.0  OPENCODE_VERSION=2.5.1
FROM node:22-bookworm-slim

ARG TARGETARCH
ARG CONNECTOR_VERSION=0.25.0
ARG OPENCODE_VERSION=2.5.1
ARG CONNECTOR_SHA256_AMD64=ce5a6f8e33c44f8e593a2f7f0881bdeabf8b19f154b7c96af8d596cf68651fa6
ARG CONNECTOR_SHA256_ARM64=b289a9cff827eaf7e22c8f34afbd563eafd2822cc8b6c905a1ab99e3480f5175
ARG OPENCODE_SHA256_AMD64=44fb9fb3de611c98ea42a1f5b5fc016952044f69afafd392b86f867b64291def
ARG OPENCODE_SHA256_ARM64=6afc1b953127381518082622e338aec53d4f11f4840d99c3123e3b8845f23372

ENV DEBIAN_FRONTEND=noninteractive \
    HOME=/home/dev \
    XDG_CONFIG_HOME=/home/dev/.config \
    XDG_DATA_HOME=/home/dev/.config/opencode/data \
    XDG_STATE_HOME=/home/dev/.config/opencode/state \
    XDG_CACHE_HOME=/workspace/.persist/cache/xdg \
    OVERTCHAT_CONNECTOR_CONFIG=/home/dev/.config/opencode/overtchat/connector.json \
    npm_config_prefix=/workspace/.persist/npm-global \
    NPM_CONFIG_CACHE=/workspace/.persist/cache/npm \
    PIP_CACHE_DIR=/workspace/.persist/cache/pip \
    PYTHONDONTWRITEBYTECODE=1 \
    PATH=/workspace/.persist/venv/bin:/workspace/.persist/npm-global/bin:/opt/overtchat-connector:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Build tools are included on purpose: native npm/pip packages that need
# compiling then work without a second image. Drop them to slim down.
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git jq ripgrep procps \
      python3 python3-venv python3-pip \
      build-essential \
      libffi-dev libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# The node base image already reserves gid 1000 (the "node" user), so reuse
# it for the group instead of creating a conflicting one.
RUN groupadd -g 1000 dev 2>/dev/null || true \
    && useradd -m -u 1000 -g 1000 -s /bin/bash dev \
    && mkdir -p /home/dev/.config/opencode /workspace/.persist \
    && chown -R dev:dev /home/dev /workspace

USER root
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) connector_arch=amd64; connector_sha=$CONNECTOR_SHA256_AMD64; opencode_arch=x64; opencode_sha=$OPENCODE_SHA256_AMD64 ;; \
      arm64) connector_arch=arm64; connector_sha=$CONNECTOR_SHA256_ARM64; opencode_arch=arm64; opencode_sha=$OPENCODE_SHA256_ARM64 ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    tmp=$(mktemp -d); \
    curl -fsSL "https://github.com/yoloyash/overtchat/releases/download/connector-v${CONNECTOR_VERSION}/overtchat-connector-linux-${connector_arch}.tar.gz" -o "$tmp/connector.tar.gz"; \
    echo "$connector_sha  $tmp/connector.tar.gz" | sha256sum -c -; \
    mkdir -p /opt/overtchat-connector; \
    tar -xzf "$tmp/connector.tar.gz" -C /opt/overtchat-connector --strip-components=1; \
    curl -fsSL "https://github.com/anomalyco/opencode/releases/download/v${OPENCODE_VERSION}/opencode-linux-${opencode_arch}.tar.gz" -o "$tmp/opencode.tar.gz"; \
    echo "$opencode_sha  $tmp/opencode.tar.gz" | sha256sum -c -; \
    tar -xzf "$tmp/opencode.tar.gz" -C "$tmp"; \
    install -m 0755 "$tmp/opencode" /usr/local/bin/opencode; \
    ln -sf /opt/overtchat-connector/overtchat-connector /usr/local/bin/overtchat-connector; \
    rm -rf "$tmp"; \
    chown -R root:root /opt/overtchat-connector; \
    chmod 0755 /opt/overtchat-connector/overtchat-connector /opt/overtchat-connector/bin/node; \
    /usr/local/bin/opencode --version; \
    /opt/overtchat-connector/overtchat-connector version; \
    python3 --version; node --version

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh

USER dev
WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["overtchat-connector", "run"]
