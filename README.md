# finoloai-infra

Deployment and CI/CD for **Finolo AI**: Docker Compose stacks, a Caddy reverse proxy with automatic HTTPS,
deploy and backup scripts, and GitHub Actions that ship the images built by the other repos.

## Architecture

```
                 ┌───────────── server (Docker) ───────────────────────────────┐
 browser ─HTTPS─▶│ caddy :443 ─▶ web :3000 (Next.js) ──/api/*──▶ api :8000     │
                 │                                       (FastAPI)  │          │
                 │                    worker (lab runs, ────────────┤          │
                 │                    daily screener refresh)       ▼          │
                 │                                           db (Postgres 17)  │
                 └─────────────────────────────────────────────────────────────┘
                     api/worker ──▶ Groww Trade API (holdings, read-only)
                                ──▶ Yahoo Finance (prices)
```

| Repo | Produces |
|---|---|
| [finoloai-ml](https://github.com/FinoloAI/finoloai-ml) | `finolo-engine` Python package (tagged releases) |
| [finoloai-app](https://github.com/FinoloAI/finoloai-app) | `ghcr.io/finoloai/finoloai-app` (API + worker) |
| [finoloai-dashboard](https://github.com/FinoloAI/finoloai-dashboard) | `ghcr.io/finoloai/finoloai-dashboard` (web) |
| **finoloai-infra** | This stack + deploy pipeline |

## CI/CD flow

1. **PR** in any repo → that repo's CI runs tests, lint and build (and a Docker build for app/dashboard).
2. **Merge to `main`** in app/dashboard → the image is pushed to GHCR as `latest` and `sha-<commit>`.
   A `v1.2.3` tag also publishes `1.2.3`.
3. **Deploy** → *Actions → Deploy → Run workflow* here (choose tags, default `latest`). The workflow
   syncs this repo to the server over SSH, runs `scripts/deploy.sh` (backup → pull → up → wait for health),
   then smoke-tests `https://$DEPLOY_DOMAIN/api/health`.
4. **Rollback** → run Deploy again with the previous `sha-…` tags.

Optional auto-deploy: add a step at the end of the app/dashboard `image` jobs that sends a
`repository_dispatch` (`event_type: deploy`, `client_payload: {app_tag, web_tag}`) to this repo using a
fine-grained token with *Contents: read & write* on finoloai-infra.

## First-time server setup

Any Linux VM with 2 vCPU / 4 GB RAM is enough. Use 8 GB if `ENABLE_LSTM=true`, since the lab trains LSTMs.

```bash
# on the server
curl -fsSL https://get.docker.com | sh
sudo useradd -m -s /bin/bash -G docker deploy
sudo mkdir -p /opt/finolo && sudo chown deploy /opt/finolo
# add the deploy public key to /home/deploy/.ssh/authorized_keys

# as deploy, in /opt/finolo (or let the Deploy workflow sync the files first)
cp .env.example .env
./scripts/gen-secrets.sh >> .env      # then edit DOMAIN, ACME_EMAIL; delete the empty secret lines above
./scripts/deploy.sh
```

Point the DNS `A`/`AAAA` records for `DOMAIN` (and `www.DOMAIN`) at the server **before** the first start,
so Caddy can get certificates. Open ports 80 and 443.

### GitHub configuration (this repo → Settings)

| Kind | Name | Value |
|---|---|---|
| Environment | `production` | add required reviewers to gate deploys |
| Secret | `DEPLOY_HOST` | server hostname or IP |
| Secret | `DEPLOY_USER` | `deploy` (default) |
| Secret | `DEPLOY_PATH` | `/opt/finolo` (default) |
| Secret | `DEPLOY_SSH_KEY` | private key for the deploy user |
| Secret | `DEPLOY_KNOWN_HOSTS` | output of `ssh-keyscan <host>` (pins the server's host key) |
| Secret | `GHCR_PULL_USER` / `GHCR_PULL_TOKEN` | only if the GHCR packages are private: a user plus a token with `read:packages` |
| Variable | `DEPLOY_DOMAIN` | e.g. `finolo.example.com` |

**Never commit `.env`.** `ENCRYPTION_KEY` protects users' Groww credentials. Store a copy in a password
manager: if it is lost, every user must reconnect Groww.

## Local full stack

With `finoloai-app` and `finoloai-dashboard` checked out next to this repo:

```bash
docker compose -f docker-compose.dev.yml up --build        # http://localhost:3000, demo portfolio enabled
INSTALL_ML=true docker compose -f docker-compose.dev.yml up --build   # + TensorFlow (LSTM models)
```

## Operations

```bash
./scripts/backup-db.sh                       # gzip'd pg_dump in ./backups (keeps 14)
docker compose logs -f api worker            # logs
docker compose exec api alembic current      # migration state
APP_TAG=sha-abc1234 ./scripts/deploy.sh      # pin a specific image
```

Schedule backups with cron, e.g. `0 2 * * * cd /opt/finolo && ./scripts/backup-db.sh`, and copy
`./backups` off the server.

## Compliance settings

`PUBLIC_DATA_LAG_DAYS` (default 90) delays the market-wide data shown in the screener and Strategy Lab,
following SEBI's rules for unregistered educational content. Confirm the current figure (a 2026 circular
reportedly moves to 30 days from 1 July 2026) before changing it. Keep `DEMO_MODE=false` in production.
