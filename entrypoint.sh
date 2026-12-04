#!/usr/bin/env bash
# Run both services in one container; if either exits, stop the other so the
# restart policy recovers the pair.
set -euo pipefail

echo "[cxd-deploy] canvasxpress-mcp  -> :${MCP_PORT:-8100} (provider=${LLM_PROVIDER:-anthropic})"
python /app/canvasxpress-mcp/src/server.py &
MCP_PID=$!

echo "[cxd-deploy] dashboards-server -> :${CXD_PORT:-8000}"
python -m cxd_server &
CXD_PID=$!

term() {
  echo "[cxd-deploy] shutting down..."
  kill -TERM "$MCP_PID" "$CXD_PID" 2>/dev/null || true
  wait "$MCP_PID" "$CXD_PID" 2>/dev/null || true
  exit 0
}
trap term TERM INT

wait -n "$MCP_PID" "$CXD_PID"
STATUS=$?
echo "[cxd-deploy] a service exited (status $STATUS); stopping the other"
kill -TERM "$MCP_PID" "$CXD_PID" 2>/dev/null || true
wait 2>/dev/null || true
exit "$STATUS"
