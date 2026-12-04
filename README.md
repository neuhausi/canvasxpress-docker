# canvasxpress-docker — client dashboards deployment

Stand up an isolated **dashboards stack per client**, each one bundling two services:

| Service | What it does | Port (in container) |
|---|---|---|
| **canvasxpress-dashboards-server** | The no-code dashboards app: sign-in, dataset uploads, the drag-to-build Builder, saved/shared dashboards, versioning, admin. | `8000` |
| **canvasxpress-mcp** | Turns plain-English requests into validated CanvasXpress chart configs. Powers the Builder's **natural-language** chart/dashboard authoring. | `8100` |

One container runs both; the dashboards app is pre-wired to the in-container MCP
(`CXD_MCP_URL=http://127.0.0.1:8100`). You run **one stack per client**, each with its
own volume, database, admin account, ports and (behind your proxy) its own domain.

```
                 client "acme"                         client "globex"
        ┌───────────────────────────┐        ┌───────────────────────────┐
        │  cxd-acme  (compose proj)  │        │ cxd-globex (compose proj)  │
        │  :8000 app  ─ :8100 mcp    │        │  :8001 app ─ :8101 mcp     │
        │  volume cxd-acme_cxd-data  │        │ volume cxd-globex_cxd-data │
        └───────────────────────────┘        └───────────────────────────┘
```

---

## Quickstart

Spin up your first client stack in four commands (Docker + git required; see
[Prerequisites](#1-prerequisites) for the full list):

```bash
git clone https://github.com/neuhausi/canvasxpress-docker.git
cd canvasxpress-docker
./bootstrap.sh                 # fetch the two app sources into vendor/
./new-client.sh acme --up      # scaffold clients/acme.env (secrets + ports) and build+start
```

Then open the app, create the first account (it becomes admin), and start building:

```bash
# Ports are printed by new-client.sh; the first client defaults to 8000/8100.
open http://localhost:8000/          # macOS (use your browser otherwise)
curl -fsS http://localhost:8100/health   # MCP server ready
```

To enable the **natural-language Builder**, edit `clients/acme.env`, set
`ANTHROPIC_API_KEY=...`, and re-run the compose line printed by `new-client.sh`. Add the
next client with `./new-client.sh globex --up` (ports auto-increment). Full details below.

---

## Contents

1. [Prerequisites](#1-prerequisites)
2. [Install](#2-install)
3. [Create a client stack](#3-create-a-client-stack)
4. [First sign-in & admin setup](#4-first-sign-in--admin-setup)
5. [Populating dashboards](#5-populating-dashboards) ← the main workflow
6. [Put it behind a domain (TLS)](#6-put-it-behind-a-domain-tls)
7. [Environment reference](#7-environment-reference)
8. [Upgrades](#8-upgrades)
9. [Backup & restore](#9-backup--restore)
10. [Troubleshooting](#10-troubleshooting)
11. [Switching to PyPI installs (Route A)](#11-switching-to-pypi-installs-route-a)
12. [License](#12-license)

---

## 1. Prerequisites

- **Docker** 24+ and the **Docker Compose** plugin (`docker compose version`).
- **git** (to fetch the two app sources).
- An **LLM API key** *only if* you want the natural-language Builder. By default the
  provider is Anthropic (`ANTHROPIC_API_KEY`). The app works fully for building
  dashboards **by hand** without any key.
- A reverse proxy (Caddy/Traefik/nginx) if you will serve clients over HTTPS on real
  domains — recommended for anything beyond localhost.

---

## 2. Install

```bash
git clone https://github.com/neuhausi/canvasxpress-docker.git
cd canvasxpress-docker

# Fetch the two app sources into vendor/ (pinned to a ref you choose).
./bootstrap.sh
#   or pin exact versions:
#   MCP_REF=main CXD_REF=v0.15.8 ./bootstrap.sh
```

`bootstrap.sh` clones `canvasxpress-mcp` and `canvasxpress-dashboards` into `vendor/`.
Re-run it any time to move to a newer version (see [Upgrades](#8-upgrades)). The
`vendor/` directory and all `clients/*.env` files are gitignored.

> **Note on sources.** The dashboards **server** and the **MCP** are installed from the
> git repos (they are not on PyPI yet — only the `canvasxpress-dashboards` *charting
> wrapper* is). When the two server packages are published, switch to pinned
> `pip install` lines — see [§11](#11-switching-to-pypi-installs-route-a).

---

## 3. Create a client stack

One command scaffolds a client's config with generated secrets and non-colliding ports:

```bash
./new-client.sh acme
```

This writes `clients/acme.env` (mode 600) with a fresh `SESSION_SECRET`, a service
`CXD_API_KEY`, and the next free `DASH_PORT`/`MCP_PORT`. **Open it and set:**

- `ANTHROPIC_API_KEY` (and/or `CXD_LLM_API_KEY`) — only if you want the NL Builder.
- `CXD_PUBLISH_BASE_URL` — the client's public URL, e.g. `https://acme.example.com`
  (used in share links).
- `CXD_ADMINS` — the admin username(s).
- `CXD_CANVASXPRESS_LICENSE` — your CanvasXpress license (drops the watermark), if you
  have one.

Bring the stack up:

```bash
docker compose --env-file clients/acme.env -p cxd-acme up -d --build
# or let new-client.sh do both:  ./new-client.sh acme --up
```

The `-p cxd-acme` project name namespaces the container and the `cxd-data` volume
(`cxd-acme_cxd-data`), so each client is fully isolated. Repeat `new-client.sh` for the
next client — ports auto-increment (`:8001`/`:8101`, …).

Check health:

```bash
docker compose -p cxd-acme ps
curl -fsS http://localhost:8000/readyz      # dashboards app ready
curl -fsS http://localhost:8100/health      # mcp server ready
```

> **Security:** the MCP port (`8100`) is for the dashboards app only — it does **not**
> need to be reachable from the internet. In production, either drop its `ports:` line
> from `docker-compose.yml` (the app reaches it inside the container) or bind it to
> localhost: `"127.0.0.1:${MCP_PORT}:8100"`.

---

## 4. First sign-in & admin setup

1. Open the app (`http://localhost:8000/`, or the client's domain behind your proxy).
2. **The first account created becomes an admin automatically** — even if
   `ALLOW_SIGNUP=0`, the first signup is permitted so the deployment always has an admin.
   Create your admin account here.
3. With `ALLOW_SIGNUP=0` (the default in this repo), no further public signups are
   allowed. Add the client's users from **Admin → Users** (create accounts, reset
   passwords), or turn on `ALLOW_SIGNUP=1` for self-service.
4. **Admin → Roles & Groups** sets who can do what. Built-in roles: `viewer` (opens only
   what's shared with them) and `editor` (all permissions). Create groups per client team
   and assign roles — e.g. give the client's analysts `editor`, their stakeholders
   `viewer`.

---

## 5. Populating dashboards

You can fill a client's instance **four ways**. Most deployments use 1–3 interactively and
4 to seed a baseline set of dashboards for every new client.

### 5.1 Upload a dataset

In the app: **Data → + Data → Upload** a CSV/TSV/JSON file (or paste). Datasets are
per-owner and can be shared. Supported shapes include plain tabular files and
CanvasXpress JSON. Large/remote data can instead be **connected** rather than uploaded —
see 5.4.

### 5.2 Build a dashboard by hand (no LLM needed)

**New dashboard → add panels.** Each panel is a CanvasXpress chart bound to a dataset.
Panels on the same dataset are **linked**: a selection/filter in one panel filters the
others (cross-filter). Add a **Filters** panel for faceting. Save — every save is an
immutable **version** (you can restore or, for regulated use, e-sign versions). Share a
dashboard with specific users/groups or mint a **share link** for view-only access.

### 5.3 Build from plain English (the NL Builder)

Requires an LLM key (`ANTHROPIC_API_KEY` / `CXD_LLM_API_KEY`). Open the **Chat / Builder**
view and describe what you want:

- *"Clustered heatmap of the expression dataset, RdBu, dendrograms both axes."*
- *"A dashboard: KM survival by treatment arm, a boxplot of the first measure by arm, and
  a scatter of that measure vs survival time."*

Single-chart requests are delegated to the **canvasxpress-mcp** server (validated configs,
hallucinated params stripped); multi-panel requests are planned by the dashboards-side LLM.
If MCP is unreachable the chat falls back to the LLM alone — set `CXD_MCP_REQUIRED=on` in
the client env to make an unreachable MCP a hard error instead.

**Dashboard-from-data:** drop in one recognised dataset (e.g. a survival table, or a
sequencing-QC table) and the wizard offers a whole linked dashboard in one click.

### 5.4 Connect live data (optional extras)

Instead of uploading, authors can connect sources under **Data → + Database**:
PostgreSQL/MySQL/Snowflake/BigQuery (connection URL), Databricks, Salesforce, Posit pins,
and Parquet (local/`s3://`/`https://`, via DuckDB). These need the matching build extra and
server settings:

- Build with the extra: set `CXD_EXTRAS=web,connectors` (and `web,sql` for SQL DBs) in the
  client env, then rebuild.
- Set `CXD_CONNECTORS=on` and an `ENCRYPTION_KEY` (a Fernet key you keep) so stored
  credentials are encrypted.
- See `vendor/canvasxpress-dashboards/docs/connecting-your-data.md` and the per-source
  guides for the exact one-time registration commands.

### 5.5 Seed dashboards programmatically (service token)

To give **every new client** the same starter dashboards, import specs over the HTTP API
using the service token (`CXD_API_KEY` acting as `CXD_API_USER`) — no browser login
needed. Validate specs first with the bundled CLI:

```bash
# Validate / format a spec in git (optional but recommended)
node vendor/canvasxpress-dashboards/bin/cxd-spec.mjs validate my-dashboard.spec.json
```

```bash
BASE=http://localhost:8000
KEY=$(grep '^CXD_API_KEY=' clients/acme.env | cut -d= -f2-)

# 1) Create a dataset
curl -fsS -X POST "$BASE/api/datasets" \
  -H "X-Cxd-Api-Key: $KEY" -H 'Content-Type: application/json' \
  --data @starter-dataset.json

# 2) Create a dashboard from a spec
curl -fsS -X POST "$BASE/api/dashboards" \
  -H "X-Cxd-Api-Key: $KEY" -H 'Content-Type: application/json' \
  --data @starter-dashboard.spec.json
```

The service token acts as `CXD_API_USER`; point that at an admin if the seeded dashboards
should be publishable / publicly shareable. A convenient pattern is to keep your starter
specs in a `seed/` folder and loop over them in a small script run right after
`new-client.sh`.

> The **MCP publish tool** uses this same mechanism from the other side: point the MCP at a
> dashboards install with `CXD_DASHBOARDS_URL` + `CXD_DASHBOARDS_API_KEY` (= this server's
> `CXD_API_KEY`) and it can publish a composed dashboard directly. See the MCP server's
> `.env.example`.

### 5.6 Reference-data dashboards (optional, large)

The science dashboards (GTEx, GENCODE, WikiPathways) read large read-only SQLite files
installed separately and off by default. If a client needs them, mount the files and set
`CXD_SQLITE_DIR` + `CXD_REFERENCE_SOURCES=on` (and `CXD_CONNECTORS=on` for GTEx). See
`vendor/canvasxpress-dashboards/docs/reference-data.md`.

---

## 6. Put it behind a domain (TLS)

Run your reverse proxy in front and route each client's domain to its `DASH_PORT`:

```
acme.example.com    -> 127.0.0.1:8000
globex.example.com  -> 127.0.0.1:8001
```

Set in each client env: `CXD_HTTPS_ONLY=1` and `CXD_PUBLISH_BASE_URL=https://<domain>`.
Do **not** expose the MCP port publicly (see the note in §3). Example Caddyfile:

```
acme.example.com   { reverse_proxy 127.0.0.1:8000 }
globex.example.com { reverse_proxy 127.0.0.1:8001 }
```

For multi-replica/HA, use Postgres and a shared `SESSION_SECRET`, and probe `/readyz`
(see `vendor/canvasxpress-dashboards/docs/deployment.md`).

---

## 7. Environment reference

Set per client in `clients/<client>.env`.

| Variable | Default | Purpose |
|---|---|---|
| `MCP_EXTRA` | `anthropic` | LLM provider installed for the MCP server (`anthropic`/`openai`/`gemini`/`bedrock`/`ollama`). |
| `CXD_EXTRAS` | `web` | Dashboards server extras (`web`,`web,sql`,`web,s3`,`web,connectors`,`web,sso`). |
| `DASH_PORT` / `MCP_PORT` | `8000` / `8100` | Host ports for this client (auto-assigned by `new-client.sh`). |
| `SESSION_SECRET` | *(generated)* | Cookie-signing key. **Must be stable** so logins survive restarts. |
| `ALLOW_SIGNUP` | `0` | `1` = open self-service signup; `0` = admin-created accounts only (first signup still allowed). |
| `CXD_ADMINS` | `admin` | Usernames granted the Admin screen. |
| `CXD_HTTPS_ONLY` | `1` | Restrict the session cookie to HTTPS (behind TLS/proxy). |
| `CXD_PUBLISH_BASE_URL` | — | Public base URL used in share links. |
| `CXD_BANNER` | *(client name)* | Header banner text. |
| `CXD_CANVASXPRESS_URL` | — | Self-host the engine (optional). |
| `CXD_CANVASXPRESS_LICENSE` | — | License key (drops the watermark). |
| `CXD_LLM_API_KEY` | — | Dashboards-side planner key (Chat view). |
| `CXD_LLM_MODEL` | `claude-opus-*` | Planner model id (optional). |
| `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` / `GEMINI_API_KEY` | — | MCP-side provider key (match `MCP_EXTRA`). |
| `CXD_API_KEY` | *(generated)* | Service token for headless seeding / MCP publish (`X-Cxd-Api-Key`). |
| `CXD_API_USER` | `admin` | Account the service token acts as. |

More server settings (OIDC/SSO, SMTP/email, scheduling, audit retention, Postgres, S3,
connectors) live in `vendor/canvasxpress-dashboards/server/.env.example` and the `docs/`
folder — add them to the client env file and rebuild.

---

## 8. Upgrades

```bash
# Move the sources to a newer version, then rebuild each client in place.
MCP_REF=main CXD_REF=v0.15.9 ./bootstrap.sh
for f in clients/*.env; do
  c=$(basename "$f" .env)
  docker compose --env-file "$f" -p "cxd-$c" up -d --build
done
```

The `/data` volume (DB, datasets, secret) is preserved across rebuilds, so dashboards and
accounts survive the upgrade. Pin exact `*_REF` tags in your own ops notes so every client
runs a known version.

---

## 9. Backup & restore

All persistent state for a client is in its `cxd-<client>_cxd-data` volume (SQLite DB,
uploaded datasets, session secret).

```bash
# Back up
docker run --rm -v cxd-acme_cxd-data:/data -v "$PWD":/backup alpine \
  tar czf /backup/acme-data-$(date +%F).tgz -C /data .

# Restore (into a fresh volume)
docker run --rm -v cxd-acme_cxd-data:/data -v "$PWD":/backup alpine \
  sh -c 'cd /data && tar xzf /backup/acme-data-YYYY-MM-DD.tgz'
```

For Postgres-backed deployments, back up the database with your usual `pg_dump` instead.

---

## 10. Troubleshooting

| Symptom | Check |
|---|---|
| App won't start, "set SESSION_SECRET" | The client env file has an empty `SESSION_SECRET`. Re-run `new-client.sh` or set one. |
| NL Builder returns errors / falls back | LLM key missing or wrong provider. Confirm `ANTHROPIC_API_KEY`/`CXD_LLM_API_KEY` and that `MCP_EXTRA` matches the key. `curl http://localhost:<MCP_PORT>/health`. |
| Charts show a watermark | Set `CXD_CANVASXPRESS_LICENSE`. |
| Port already in use | Two clients share a port — `new-client.sh` auto-increments; check the env files. |
| Logs | `docker compose -p cxd-<client> logs -f` (lines are prefixed `[cxd-deploy]`). |
| Readiness | `/readyz` (app) and `/health` (MCP). |

### Tip: diagnosing the NL Builder

When the natural-language Builder misbehaves, work from the app toward the MCP:

1. **Is the LLM configured?** `GET /api/llm/status` reports whether a provider key is set.
   No key → the Chat view is disabled or errors; set `CXD_LLM_API_KEY` (planner) and the
   MCP-side provider key (`ANTHROPIC_API_KEY`/`OPENAI_API_KEY`/`GEMINI_API_KEY`, matching
   `MCP_EXTRA`), then restart the stack.
2. **Is the MCP reachable from the app?** Inside the container the app calls
   `CXD_MCP_URL=http://127.0.0.1:8100`. Confirm the MCP is healthy:
   `docker compose -p cxd-<client> exec dashboards curl -fsS http://127.0.0.1:8100/health`.
3. **Silent fallback hiding the real error?** By default an unreachable/rejecting MCP makes
   the chat quietly fall back to the planner LLM writing configs itself. To surface the
   failure instead, set `CXD_MCP_REQUIRED=on` in the client env (chat returns `502` and
   `/readyz` fails when MCP is down).
4. **Inspect what the MCP actually returned.** The bridge logs every request/response;
   read the tail with `GET /api/llm/mcp-log?n=50` (requires `CXD_MCP_LOG` to be set and the
   caller to be signed in). This shows whether configs were generated, validated, or had
   parameters stripped.
5. **Provider/key mismatch is the usual culprit** — e.g. `MCP_EXTRA=openai` but only
   `ANTHROPIC_API_KEY` is set. The provider installed at build time (`MCP_EXTRA`) must match
   the key you supply.

---

## 11. Switching to PyPI installs (Route A)

Today the two server packages are installed from source (`vendor/`). Once
`canvasxpress-dashboards-server` and `canvasxpress-mcp` are published to PyPI, you no
longer need `bootstrap.sh` or `vendor/`: edit the `Dockerfile`, remove the two
`COPY … + pip install -e` blocks, and replace them with pinned installs:

```dockerfile
RUN pip install --no-cache-dir \
      "canvasxpress-dashboards-server[web]==<ver>" \
      "canvasxpress-mcp[anthropic]==<ver>"
```

Everything else — compose, per-client env, `new-client.sh`, the populate workflow — stays
the same.

---

## 12. License

This repository (the deployment scaffold — Dockerfile, compose, scripts, docs) is released
under the **MIT License** — see [LICENSE](LICENSE). © 2026 Isaac Neuhaus.

It bundles two separately-licensed projects, each fetched into `vendor/` at build time and
distributed under its own terms:

| Bundled project | License |
|---|---|
| [canvasxpress-dashboards](https://github.com/neuhausi/canvasxpress-dashboards) | MIT |
| [canvasxpress-mcp](https://github.com/neuhausi/canvasxpress-mcp) | MIT |

The CanvasXpress visualization engine itself is distributed under its own license; a
`CXD_CANVASXPRESS_LICENSE` key removes the watermark. Review every bundled project's license
before redistributing an image you build from this repo.

---

### Repo layout

```
canvasxpress-docker/
├── README.md              ← this file
├── LICENSE                ← MIT
├── Dockerfile             ← bundles both services into one image
├── entrypoint.sh          ← starts mcp + dashboards, ties their lifecycles
├── docker-compose.yml     ← one stack per client (project name + volume)
├── .env.example           ← per-client config template
├── bootstrap.sh           ← fetch/pin the two app sources into vendor/
├── new-client.sh          ← scaffold a client's env + ports, bring it up
├── clients/               ← per-client *.env (gitignored secrets)
└── vendor/                ← fetched app sources (gitignored)
```
