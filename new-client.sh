#!/usr/bin/env bash
# Scaffold a per-client env file with generated secrets and unique ports, then
# print the exact command to bring that client's stack up.
#
#   ./new-client.sh acme
#   ./new-client.sh acme --up        # also build + start it now
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

CLIENT="${1:-}"
if [ -z "$CLIENT" ] || [[ "$CLIENT" == -* ]]; then
  echo "usage: $0 <client-name> [--up]" >&2; exit 2
fi
if ! [[ "$CLIENT" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
  echo "client name must be lowercase letters/digits/hyphens" >&2; exit 2
fi

ENVFILE="clients/${CLIENT}.env"
if [ -e "$ENVFILE" ]; then
  echo "$ENVFILE already exists — not overwriting." >&2
else
  # Pick ports that don't clash with existing client env files.
  used_dash=$(grep -hoE '^DASH_PORT=[0-9]+' clients/*.env 2>/dev/null | cut -d= -f2 || true)
  used_mcp=$(grep -hoE '^MCP_PORT=[0-9]+'  clients/*.env 2>/dev/null | cut -d= -f2 || true)
  dash=8000; while echo "$used_dash" | grep -qx "$dash"; do dash=$((dash+1)); done
  mcp=8100;  while echo "$used_mcp"  | grep -qx "$mcp";  do mcp=$((mcp+1));  done

  secret=$(python3 -c "import secrets; print(secrets.token_urlsafe(48))")
  apikey=$(python3 -c "import secrets; print(secrets.token_urlsafe(32))")

  sed \
    -e "s|^DASH_PORT=.*|DASH_PORT=${dash}|" \
    -e "s|^MCP_PORT=.*|MCP_PORT=${mcp}|" \
    -e "s|^SESSION_SECRET=.*|SESSION_SECRET=${secret}|" \
    -e "s|^CXD_API_KEY=.*|CXD_API_KEY=${apikey}|" \
    -e "s|^CXD_BANNER=.*|CXD_BANNER=${CLIENT} — CanvasXpress Dashboards|" \
    .env.example > "$ENVFILE"
  chmod 600 "$ENVFILE"
  echo "Wrote $ENVFILE  (dashboards :$dash, mcp :$mcp, secrets generated)"
  echo "Edit it to set your LLM key, CXD_PUBLISH_BASE_URL and license, then:"
fi

echo
echo "  docker compose --env-file $ENVFILE -p cxd-${CLIENT} up -d --build"
echo

if [ "${2:-}" == "--up" ]; then
  docker compose --env-file "$ENVFILE" -p "cxd-${CLIENT}" up -d --build
fi
