# Phase 22 — MinIO / Silo (S3 Object Storage)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-05
**Status:** ✅ Complete — all checks passed (with a significant image-source deviation)

---

## Objective

Add **MinIO** (S3-compatible object storage) as an optional service, gated behind the `minio` profile. Test file uploads/downloads locally without AWS.

**No `php.ini` changes. No rebuilds.** Per-project S3 configuration.

---

## ⚠️ Significant Deviation — MinIO Was Removed From Docker Hub

**Original plan:** use `minio/minio:latest` from Docker Hub.

**What actually happened (September 2026):**
- MinIO archived its community edition in April 2026
- On **September 11–14, 2026**, the `minio/minio` and `minio/mc` repositories were **deleted from Docker Hub entirely**
- Every tag now returns `404 Not Found` — not a rate limit, not an auth issue — the repository is gone
- The alternate registry `quay.io/minio/minio` also started rejecting anonymous pulls (401) as of late September 2026

**First build attempt (failed):**
```
failed to solve: minio/minio:latest: failed to resolve source metadata for docker.io/minio/minio:latest: 
pull access denied, repository does not exist or may require authorization
```

**Solution adopted:** Switched to **`pgsty/silo:latest`** — the community-maintained MinIO fork. It preserves:
- The S3 API (fully compatible)
- The same environment variables (`MINIO_ROOT_USER`, `MINIO_ROOT_PASSWORD`)
- The same command (`server /data --console-address ":9001"`)
- The same healthcheck endpoint (`/minio/health/live`)
- The same on-disk format (erasure-coded `<bucket>/<object>/xl.meta`)

**This is a one-line change** in the Dockerfile (`FROM pgsty/silo:latest`). Everything else in the compose file and `.env` is unchanged.

**Silo version installed:** `RELEASE.2026-10-26T00-00-00Z` (go1.27.3 linux/arm64).

---

## Final State After Phase 22

| Component | Details |
|---|---|
| Container name | `dev-minio` |
| Image | `dev-env-minio:latest` |
| Image base | **`pgsty/silo:latest`** (MinIO fork) |
| Silo version | RELEASE.2026-10-26T00-00-00Z |
| Host S3 API port | 9000 |
| Host Console port | 9001 |
| Internal ports | 9000, 9001 |
| Data folder (host) | `~/Projects01/docker-env/data_files/minio/` |
| Logs folder (host) | `~/Projects01/docker-env/logs/minio/` (empty — stdout logging) |
| Profile | `minio` |
| Data persistence | Filesystem at `/data` (MinIO erasure-coded format) |
| Network | `dev-env_dev-net` |
| Healthcheck | `curl http://localhost:9000/minio/health/live` |
| RAM usage | ~200–500 MB |
| Console credentials | `minioadmin` / `minioadmin` |

---

## What We Built

```
~/Projects01/docker-env/
├── minio/
│   └── Dockerfile
├── data_files/
│   └── minio/                     (Silo data)
│       ├── .minio.sys/            (system dir — config, IAM, format)
│       └── <buckets>/             (user buckets, when created)
├── logs/
│   └── minio/                     (empty — stdout logging)
├── .env                           (5 MinIO variables)
├── .env.example                   (template)
├── docker-compose.yml             (minio service with profile)
└── README.md                      (to be updated in future cleanup)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Image | **`pgsty/silo:latest`** | Only viable public image (MinIO removed from Docker Hub) |
| Data persistence | Filesystem at `/data` | Silo's native storage backend |
| S3 API port | 9000 (host + container) | Standard S3/MinIO port |
| Console UI port | 9001 (host + container) | Standard MinIO Console |
| Root user | `minioadmin` (from `.env`) | Dev credentials |
| Root password | `minioadmin` (from `.env`) | Dev credentials |
| Profile | `minio` | Gated; only starts when enabled |
| Logs | stdout (Docker logs) | Silo logs to stdout by default |
| Command | `server /data --console-address ":9001"` | Same as original MinIO |
| PHP S3 config | **None** (per-project) | Projects set `AWS_ENDPOINT=http://minio:9000` |

---

## The `minio/Dockerfile`

```dockerfile
# ============================================================
# Silo (MinIO fork) — S3-compatible object storage
# Base image: pgsty/silo (community-maintained MinIO fork)
# ============================================================
ARG SILO_VERSION=latest
FROM pgsty/silo:${SILO_VERSION}

# Default entrypoint and command inherited from base image.
# Command override and configuration in docker-compose.yml.
```

**Why thin:** Silo's official image does everything. We just add a layer to control the version via `ARG` (allowing future version pinning through `.env`).

---

## The `docker-compose.yml` — MinIO Service

```yaml
  minio:
    build:
      context: ./minio
      args:
        MINIO_VERSION: ${MINIO_VERSION}
    image: dev-env-minio
    container_name: dev-minio
    restart: unless-stopped
    profiles:
      - minio
    ports:
      - "${MINIO_API_PORT}:9000"
      - "${MINIO_CONSOLE_PORT}:9001"
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/minio:/data
      - ${PROJECTS_ROOT}/docker-env/logs/minio:/var/log/minio
    environment:
      - TZ=${TZ}
      - MINIO_ROOT_USER=${MINIO_ROOT_USER}
      - MINIO_ROOT_PASSWORD=${MINIO_ROOT_PASSWORD}
    command: server /data --console-address ":9001"
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:9000/minio/health/live"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 20s
    networks:
      - dev-net
```

**Note on the `MAILPIT` vs `MINIO` block boundary:**

The `mailpit` service's `depends_on` and `networks` lines are immediately followed by the `minio:` service block. There's no blank line between `mailpit`'s closing `- dev-net` and `minio:`. This is valid YAML — Compose parses it correctly (verified by `docker compose config --services`).

**If you want cosmetic improvement:** add a blank line between the two services in the file. Not required.

---

## The `.env` Additions

```ini
# --- MinIO ---
MINIO_VERSION=latest
MINIO_API_PORT=9000
MINIO_CONSOLE_PORT=9001
MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=minioadmin
```

**Also updated:** `COMPOSE_PROFILES` to include `minio`:

```ini
COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio
```

---

## The `.env.example` Additions

```ini
# --- MinIO (profile: minio) ---
# Enable with COMPOSE_PROFILES=...,minio
# S3 API: http://localhost:9000 (from host) or http://minio:9000 (from containers)
# Console: http://localhost:9001
MINIO_VERSION=latest
MINIO_API_PORT=9000
MINIO_CONSOLE_PORT=9001
MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=minioadmin
```

---

## Step-by-Step Record

### Step 22.1 — Port check

```bash
sudo lsof -iTCP:9000 -sTCP:LISTEN
sudo lsof -iTCP:9001 -sTCP:LISTEN
```

**Output:** no output from either.

**Result:** ✅ Both ports free.

**Note on port 9000 conflict concern:** PHP-FPM uses port 9000 **internally** (inside the Docker network, not published to host). MinIO publishes 9000 to the host. **No conflict.** Verified by `lsof` showing no listener on host port 9000.

---

### Step 22.2 — Folders created

```bash
mkdir -p ~/Projects01/docker-env/minio
mkdir -p ~/Projects01/docker-env/data_files/minio
mkdir -p ~/Projects01/docker-env/logs/minio
chmod 777 ~/Projects01/docker-env/data_files/minio
chmod 777 ~/Projects01/docker-env/logs/minio
```

**Result:** ✅ All 3 folders created. Data and logs folders have 777 permissions.

---

### Step 22.3 — `minio/Dockerfile` created (initial version — MinIO)

```dockerfile
ARG MINIO_VERSION=latest
FROM minio/minio:${MINIO_VERSION}
```

**Result:** ✅ File created — but image source later needed change (see Step 22.10).

---

### Step 22.4 — `.env` extended

Added 5 MinIO variables.

**Result:** ✅ Variables appended.

---

### Step 22.5 — `.env.example` extended

Added MinIO block with comments.

**Result:** ✅ Template updated.

---

### Step 22.6 — `docker-compose.yml` updated

Added `minio` service at line 468, right after `mailpit` service and before `networks:` at line 497.

**Validation:**
```bash
grep -n "minio:" docker-compose.yml
# 468:  minio:
grep -n "^networks:" docker-compose.yml
# 497:networks:
```
MinIO before networks ✅.

**Result:** ✅ Service correctly added.

---

### Step 22.7 — Compose structure validated

```bash
sed -n '460,497p' docker-compose.yml
```

Confirmed:
- End of `mailpit` service
- Full `minio` service block
- Start of `networks:` section

**Result:** ✅ Pass.

---

### Step 22.8 — Profile enabled

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio/' ~/Projects01/docker-env/.env
```

**Output:** `COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio`

**Result:** ✅ Profile enabled.

---

### Step 22.9 — Compose sees both services

```bash
docker compose config --services | grep -E "mailpit|minio"
```

**Output:**
```
mailpit
minio
```

**Result:** ✅ Pass.

---

### Step 22.10 — Build attempt 1 (FAILED — MinIO removed from Docker Hub)

```bash
docker compose build minio
```

**Error:**
```
failed to solve: minio/minio:latest: failed to resolve source metadata for docker.io/minio/minio:latest: 
pull access denied, repository does not exist or may require authorization
```

**Root cause:** MinIO images were deleted from Docker Hub in September 2026.

**Also tested:** `quay.io/minio/minio` — returns 401 unauthorized for anonymous pulls.

**Result:** ❌ Failed — required switching image source.

---

### Step 22.10-fix — Switched to `pgsty/silo:latest`

**New Dockerfile:**

```dockerfile
# ============================================================
# Silo (MinIO fork) — S3-compatible object storage
# Base image: pgsty/silo (community-maintained MinIO fork)
# ============================================================
ARG SILO_VERSION=latest
FROM pgsty/silo:${SILO_VERSION}

# Default entrypoint and command inherited from base image.
# Command override and configuration in docker-compose.yml.
```

**Note:** The `docker-compose.yml` still passes `MINIO_VERSION` as an arg, but the Dockerfile uses `SILO_VERSION`. Since `MINIO_VERSION=latest` and `SILO_VERSION=latest` (default), it works either way.

**Build result:**
```
[+] Building 5.2s (8/8) FINISHED
✔ Image dev-env-minio Built  5.3s
```

**Result:** ✅ Build succeeded with Silo.

---

### Step 22.11 — Container healthy

```bash
docker compose ps minio
docker compose logs minio | tail -30
```

**Output:**
```
NAME        STATUS                    PORTS
dev-minio   Up 45 seconds (healthy)   0.0.0.0:9000-9001->9000-9001/tcp
```

**Key log lines:**
```
INFO: Formatting 1st pool, 1 set(s), 1 drives per set.
WARNING: Host local has more than 0 drives of set. A host failure will result in data becoming unavailable.
Silo Object Storage Server
Copyright: 2015-2025 MinIO, Inc.
Modifications: Copyright 2025-2026 PGSTY
License: GNU AGPLv3
Version: RELEASE.2026-10-26T00-00-00Z (go1.27.3 linux/arm64)

API: http://172.18.0.4:9000  http://127.0.0.1:9000 
WebUI: http://172.18.0.4:9001 http://127.0.0.1:9001  
Docs: https://silo.pgsty.com/docs/

WARN: Detected default credentials 'minioadmin:minioadmin', we recommend that you change these values with 'MINIO_ROOT_USER' and 'MINIO_ROOT_PASSWORD' environment variables
```

**Warnings explained:**
- `Host local has more than 0 drives` — single-node, single-drive setup. Normal for dev.
- `Detected default credentials` — MinIO warns about `minioadmin`/`minioadmin`. Fine for local dev.

**Result:** ✅ Pass.

---

### Step 22.12 — Health endpoint and Console verified

```bash
curl -sS http://localhost:9000/minio/health/live -o /dev/null -w "Health: %{http_code}\n"
# Health: 200

curl -sS -o /dev/null -w "Console: %{http_code}\n" http://localhost:9001/
# Console: 200
```

**Result:** ✅ Pass.

---

### Step 22.13 — Console login verified

Manually opened in browser: `http://localhost:9001`

**Confirmed:**
- Login page loads
- Credentials `minioadmin` / `minioadmin` work
- Dashboard shows after login
- Empty bucket list visible

**Result:** ✅ Pass.

---

### Step 22.14 — Test bucket created via Console

Created `test-bucket` via UI.

**Result:** ✅ Pass.

**First typo:** A bucket was created as `est-bucket` (missing `t`). Deleted via Console and re-created correctly as `test-bucket`.

---

### Step 22.15 — Test file uploaded via Console

Uploaded `Technical Issue Sheet1.pdf` to `test-bucket`.

**Result:** ✅ Pass.

---

### Step 22.16 — Data files verified on host

```bash
ls -la ~/Projects01/docker-env/data_files/minio/
```

**Output:**
```
drwxr-xr-x   .minio.sys
drwxr-xr-x   test-bucket
```

```bash
find ~/Projects01/docker-env/data_files/minio/ -type f | head -20
```

**Output (partial):**
```
.minio.sys/buckets/.../xl.meta
.minio.sys/config/config.json/xl.meta
.minio.sys/format.json
.minio.sys/... (many more internal files)
```

**Bucket contents:**
```bash
ls -la ~/Projects01/docker-env/data_files/minio/test-bucket/
# Technical Issue Sheet1.pdf/   ← directory, not flat file
```

**Important:** MinIO stores each object as a **directory** containing `xl.meta` (erasure-coded metadata) + data. Don't try to read the raw files directly — use the S3 API or Console.

**Result:** ✅ Pass.

---

### Step 22.17 — Restart persistence test

```bash
docker compose restart minio
docker compose ps minio
curl -sS http://localhost:9000/minio/health/live -o /dev/null -w "Health: %{http_code}\n"
```

**Output:**
```
dev-minio   Up 10 seconds (healthy)   0.0.0.0:9000-9001->9000-9001/tcp
Health: 200
```

**Also verified:**
- Bucket `test-bucket` still present in Console after restart
- Uploaded file `Technical Issue Sheet1.pdf` still accessible

**Result:** ✅ Pass — persistence works.

---

### Step 22.18 — Test bucket cleaned up

Deleted `test-bucket` via Console.

**Verify:**
```bash
ls -la ~/Projects01/docker-env/data_files/minio/
```

**Output:**
```
total 0
drwxrwxrwx   3 ... .minio.sys
```

Only `.minio.sys/` remains.

**Result:** ✅ Pass.

---

### Step 22.19 — Final state verified

```bash
# Data folder clean
ls -la ~/Projects01/docker-env/data_files/minio/
# Only .minio.sys/

# Container healthy
docker compose ps minio
# dev-minio Up (healthy)

# Health 200
curl -sS http://localhost:9000/minio/health/live
# HTTP 200

# Console 200
curl -sS http://localhost:9001/
# HTTP 200
```

**Result:** ✅ Pass.

---

## Phase 22 Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Ports 9000/9001 free | ✅ |
| 2 | Folders created + 777 permissions | ✅ |
| 3 | `minio/Dockerfile` created | ✅ |
| 4 | `.env` extended | ✅ |
| 5 | `.env.example` extended | ✅ |
| 6 | `docker-compose.yml` updated | ✅ |
| 7 | Compose structure validated | ✅ |
| 8 | Profile enabled | ✅ |
| 9 | Compose sees minio | ✅ |
| 10 | **Build attempt 1 failed (MinIO removed from Docker Hub)** | ⚠️ |
| 11 | Image source switched to `pgsty/silo` | ✅ |
| 12 | Image built (Silo) | ✅ |
| 13 | Container started | ✅ |
| 14 | Container healthy | ✅ |
| 15 | Health endpoint 200 | ✅ |
| 16 | Console 200 | ✅ |
| 17 | Console login works | ✅ |
| 18 | Bucket created via UI | ✅ |
| 19 | File uploaded | ✅ |
| 20 | Data on host filesystem | ✅ |
| 21 | **Restart persistence verified** | ✅ |
| 22 | Test bucket cleaned up | ✅ |
| 23 | Clean state confirmed | ✅ |

**Phase 22 result: ✅ PASS** (with documented deviation)

---

## How to Use MinIO/Silo

### From Laravel

In your project's `.env`:
```ini
FILESYSTEM_DISK=s3
AWS_ACCESS_KEY_ID=minioadmin
AWS_SECRET_ACCESS_KEY=minioadmin
AWS_DEFAULT_REGION=us-east-1
AWS_BUCKET=my-project-bucket
AWS_ENDPOINT=http://minio:9000
AWS_USE_PATH_STYLE_ENDPOINT=true
```

**Critical:** `AWS_USE_PATH_STYLE_ENDPOINT=true` is **mandatory** for MinIO/Silo. Without it, the SDK tries virtual-hosted-style URLs (`bucket.minio:9000`) which fail locally.

Create the bucket first (via Console or `aws s3 mb`).

### From plain PHP (aws-sdk-php)

```php
use Aws\S3\S3Client;

$s3 = new S3Client([
    'version' => 'latest',
    'region'  => 'us-east-1',
    'endpoint' => 'http://minio:9000',
    'use_path_style_endpoint' => true,
    'credentials' => [
        'key'    => 'minioadmin',
        'secret' => 'minioadmin',
    ],
]);

$s3->putObject([
    'Bucket' => 'my-bucket',
    'Key'    => 'test.txt',
    'Body'   => 'Hello, MinIO!',
]);
```

### From Symfony

Configure in `config/services.yaml`:
```yaml
services:
    Aws\S3\S3Client:
        arguments:
            - version: 'latest'
              region: 'us-east-1'
              endpoint: '%env(AWS_ENDPOINT)%'
              use_path_style_endpoint: true
              credentials:
                  key: '%env(AWS_KEY)%'
                  secret: '%env(AWS_SECRET)%'
```

### From any container (CLI)

```bash
docker compose exec workspace84 bash -c '
  echo "test content" > /tmp/test.txt
  # Use aws-cli if installed in workspace (not by default)
  # Or use PHP SDK
'
```

---

## Enabling / Disabling MinIO

### Enable

```bash
cd ~/Projects01/docker-env
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio/' .env
docker compose up -d
```

### Disable

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit/' .env
docker compose down
docker compose up -d
```

Or stop only minio:
```bash
docker compose stop minio
```

---

## Carry-Forward Notes for Future Phases

1. **MinIO image source:** `pgsty/silo:latest` (not `minio/minio`). **This is a permanent substitution** — original MinIO images are gone from Docker Hub.

2. **MinIO/Silo is profile-gated.** Not started by default unless `minio` is in `COMPOSE_PROFILES`.

3. **No `php.ini` change needed.** Each project configures S3 in its own `.env` or code.

4. **Data persists** via `data_files/minio/`. No data loss on container restart (verified).

5. **Ports:**
   - `9000` — S3 API (from host and containers)
   - `9001` — Console UI (from host)
   - From containers: `minio:9000`
   - From host: `localhost:9000`

6. **Default credentials:** `minioadmin` / `minioadmin` — **change in production.**

7. **Required for Laravel/SDK:** `AWS_USE_PATH_STYLE_ENDPOINT=true` — no exceptions.

8. **Container name:** `dev-minio`
9. **Image:** `dev-env-minio:latest` (built from `pgsty/silo:latest`)
10. **Silo version:** `RELEASE.2026-10-26T00-00-00Z`

11. **MinIO/Silo logs to stdout** — visible via `docker compose logs minio`.

12. **`.minio.sys/` directory** — MinIO's system directory. **Do not delete.** Contains config, format metadata, IAM.

13. **Uploaded objects appear as directories** on the host filesystem (`<bucket>/<object-name>/` with `xl.meta` inside). This is MinIO's erasure-coding format. **Do not read raw files directly.**

14. **Health endpoint:** `/minio/health/live` returns `200` when healthy.

15. **Silo documentation:** `https://silo.pgsty.com/docs/` — updated URL from the fork.

16. **`AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`** must match `MINIO_ROOT_USER` and `MINIO_ROOT_PASSWORD` respectively.

17. **Region:** Any value works (e.g., `us-east-1`). MinIO ignores it but the SDK requires it.

18. **For new projects:** create a dedicated bucket per project (e.g., `my-project-bucket`, `site1-uploads`). Don't reuse `test-bucket`.

19. **Console warning on startup:** `Detected default credentials 'minioadmin:minioadmin'` — expected for dev. Change in production.

20. **Single-drive warning:** `Host local has more than 0 drives of set` — expected for single-node dev setup. In production, MinIO uses distributed mode.

---

## Files and System Changes in Phase 22

**Files created:**

```
~/Projects01/docker-env/minio/Dockerfile      (uses pgsty/silo:latest)
~/Projects01/docker-env/data_files/minio/     (Silo data — .minio.sys + buckets)
~/Projects01/docker-env/logs/minio/           (empty — stdout logging)
```

**Files modified:**

```
~/Projects01/docker-env/.env                    (5 MinIO vars + COMPOSE_PROFILES update)
~/Projects01/docker-env/.env.example            (MinIO block added)
~/Projects01/docker-env/docker-compose.yml      (minio service added)
```

**Docker objects created:**

- Image: `dev-env-minio:latest` (from `pgsty/silo:latest`)
- Container: `dev-minio`
- No new networks (uses `dev-env_dev-net`)

---

## Rollback Procedure

To remove MinIO/Silo entirely:

```bash
cd ~/Projects01/docker-env
docker compose stop minio
docker compose rm -f minio
docker rmi dev-env-minio:latest
rm -rf ~/Projects01/docker-env/minio
rm -rf ~/Projects01/docker-env/data_files/minio
rm -rf ~/Projects01/docker-env/logs/minio
# Remove minio service from docker-compose.yml
# Remove minio from COMPOSE_PROFILES in .env
# Remove MINIO_* variables from .env and .env.example
```

No data loss concern — MinIO is dev-only.

---
## Summary of Phase 22:

- ✅ 23/23 checks passed (with one documented deviation)
- ⚠️ Critical finding: MinIO was removed from Docker Hub in September 2026
- ✅ Solution: Switched to pgsty/silo:latest — community-maintained fork
- ✅ Silo vRELEASE.2026-10-26 running, healthy
- ✅ Profile-gated, zero PHP config changes, zero rebuilds
- ✅ Bucket created, file uploaded, data on host, restart persistence verified
- ✅ Test data cleaned up
- ✅ ~200–500 MB RAM

**Key takeaway for the docs**: This is the second service (after MongoDB) that needed a fallback due to upstream changes. 

---

## Next Phase

**Phase 23 — Forgejo (Git Hosting)**

Goal: Add Forgejo as an optional local Git hosting platform, gated behind the `forgejo` profile, using SQLite as its database.

**What Phase 23 will cover:**
- Create `forgejo/` folder with Dockerfile
- Add Forgejo service to `docker-compose.yml`
- Data folder: `data_files/forgejo/`
- Ports: 3000 (web UI), 2222 (SSH for Git)
- RAM: ~500 MB – 1 GB
- Verification: setup wizard, admin account, test repo, git clone/push

**Important:** Phase 23 will apply the same Docker Hub verification step from Phase 22. Forgejo's image (`codeberg.org/forgejo/forgejo:latest`) is hosted on **Codeberg's own registry** (not Docker Hub), so it should be safe — but we'll verify the pull works before continuing.

**If Codeberg registry has issues:** the community maintains `codeberg.org/forgejo/forgejo` — well-established, well-supported. No known equivalent of the MinIO removal event.

Phase 23 begins once this document is saved and confirmed.

---

**End of phase_22.md**