#!/usr/bin/env bash
# Fetch (or update) the two app sources into vendor/, pinned to a ref. Run once
# before the first build, and again to move to a newer engine/app version.
#
#   ./bootstrap.sh                       # clone/update both at the default refs
#   MCP_REF=v0.2.0 CXD_REF=v0.15.0 ./bootstrap.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# Override these to point at your own forks / private mirrors if needed.
MCP_URL="${MCP_URL:-https://github.com/neuhausi/canvasxpress-mcp.git}"
CXD_URL="${CXD_URL:-https://github.com/neuhausi/canvasxpress-dashboards.git}"
MCP_REF="${MCP_REF:-main}"
CXD_REF="${CXD_REF:-main}"

fetch() {
  local url="$1" ref="$2" dir="vendor/$3"
  if [ -d "$dir/.git" ]; then
    echo ">> updating $dir -> $ref"
    git -C "$dir" fetch --tags origin
    git -C "$dir" checkout -q "$ref"
    git -C "$dir" pull -q --ff-only origin "$ref" 2>/dev/null || true
  else
    echo ">> cloning $url -> $dir ($ref)"
    git clone --depth 1 --branch "$ref" "$url" "$dir" 2>/dev/null \
      || { git clone "$url" "$dir"; git -C "$dir" checkout -q "$ref"; }
  fi
  echo "   $3 @ $(git -C "$dir" rev-parse --short HEAD)"
}

fetch "$MCP_URL" "$MCP_REF" canvasxpress-mcp
fetch "$CXD_URL" "$CXD_REF" canvasxpress-dashboards
echo ">> vendor/ ready. Next: ./new-client.sh <client>"
