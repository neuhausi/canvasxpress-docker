# CanvasXpress Dashboards — deployment image.
#
# One image bundling BOTH services a client stack needs:
#   - canvasxpress-dashboards-server  (no-code dashboards app + persistence)  :8000
#   - canvasxpress-mcp                (natural-language -> CanvasXpress configs) :8100
#
# Build context is THIS repo. The two app sources are vendored under vendor/ by
# ./bootstrap.sh (git clones, pinned by ref). Build via docker compose, or:
#
#   docker build -t cxd-deploy \
#     --build-arg MCP_EXTRA=anthropic --build-arg CXD_EXTRAS=web .
#
# ----- Route A (once both are on PyPI) --------------------------------------
# When canvasxpress-mcp and canvasxpress-dashboards-server are published, delete
# the two COPY+editable installs below and replace them with pinned installs:
#   RUN pip install --no-cache-dir \
#         "canvasxpress-dashboards-server[web]==<ver>" \
#         "canvasxpress-mcp[anthropic]==<ver>"
# Nothing else in this file changes.
# ----------------------------------------------------------------------------

FROM python:3.12-slim AS base

ARG MCP_EXTRA=anthropic          # LLM provider for the MCP server (anthropic|openai|gemini|bedrock|ollama)
ARG CXD_EXTRAS=web               # dashboards server extras (web | web,sql | web,s3 | web,connectors | web,sso)

RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential curl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# 1) MCP server — editable install (its modules resolve data/ relative to the checkout).
COPY vendor/canvasxpress-mcp/ /app/canvasxpress-mcp/
RUN pip install --no-cache-dir -e "/app/canvasxpress-mcp[${MCP_EXTRA}]"

# 2) Dashboards server — the wheel bundles the static app shell, so / is served as-is.
COPY vendor/canvasxpress-dashboards/server/ /app/dashboards-server/
RUN pip install --no-cache-dir "/app/dashboards-server[${CXD_EXTRAS}]"

# All persistent dashboards state lives under /data — mount a volume to keep it.
ENV \
    MCP_HOST=0.0.0.0 \
    MCP_PORT=8100 \
    LLM_PROVIDER=anthropic \
    APP_DB_PATH=/data/dashboards.db \
    CXD_DATASET_STORE=file:///data/cxd-datasets \
    CXD_SECRET_FILE=/data/.session_secret \
    CXD_HOST=0.0.0.0 \
    CXD_PORT=8000 \
    ALLOW_SIGNUP=0 \
    CXD_MCP_ENABLED=1 \
    CXD_MCP_URL=http://127.0.0.1:8100

RUN mkdir -p /data
VOLUME ["/data"]
EXPOSE 8000 8100

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

HEALTHCHECK --interval=30s --timeout=5s --start-period=120s --retries=5 \
  CMD curl -fsS http://127.0.0.1:8100/health && curl -fsS http://127.0.0.1:8000/readyz || exit 1

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
