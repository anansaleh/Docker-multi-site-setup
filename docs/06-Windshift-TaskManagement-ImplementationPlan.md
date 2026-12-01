# Step 4 — Windshift (Task Management) — Implementation Plan

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Status:** 📋 Plan approved — ready for implementation
**Date planned:** 2026-11-13

---

## Objective

Add **Windshift** as an optional, self-hosted task management platform (Jira alternative). It runs as a single Go binary with embedded SQLite, following the same architecture as Mailpit, MinIO, and Forgejo.

**No rebuilds of existing services. No data loss.** Profile-gated, bound to `127.0.0.1`.

---

## Architecture Overview

Windshift is a single-container application:

| Component | Details |
|---|---|
| **Application** | Single Go binary + Svelte frontend |
| **Database** | SQLite (default) — embedded, no separate container |
| **Persistence** | `/data` directory (SQLite DB + attachments) |
| **Port** | 8080 inside container; we'll map to **3001** on host |
| **Auth** | SSO_SECRET signs sessions; first user becomes admin |
| **RAM** | Minimum 512 MiB process memory; we'll set 1 GB |
| **Image** | `ghcr.io/windshiftapp/windshift:latest` (multi-arch ARM64/AMD64) [citation:6] |

### Key Differences from Forgejo

| Aspect | Forgejo | Windshift |
|---|---|---|
| **Database** | SQLite | SQLite (same) |
| **First-run setup** | Browser wizard | Browser wizard (first user = admin) |
| **Required tmpfs** | None | **`/tmp:exec,size=64M`** (mandatory) |
| **WebAuthn** | Not required | `WEBAUTHN_RP_ID=localhost` needed |
| **Memory config** | 1 GB default | 1 GB (we set, default 2 GB) |

---

## Critical Requirements (Non-Negotiable)

### 1. The `/tmp` tmpfs Mount

**Windshift's image is built from `scratch`** — it has no `/tmp` directory. Without this mount:
- Large file uploads fail (write errors when exceeding 32 MiB memory threshold)
- Git operations fail because Docker's default `/tmp` is `noexec`, preventing Windshift's git helper (`askpass`) from executing [citation:10]

**We MUST include:**

```yaml
tmpfs:
  - /tmp:exec,size=64M
```

**This is not optional.** The Windshift Docker guide explicitly marks it as required [citation:4].

### 2. `WEBAUTHN_RP_ID=localhost`

Windshift uses WebAuthn (passkeys). For localhost:
- `localhost` is a **valid** WebAuthn relying-party ID [citation:4]
- Without setting it explicitly, passkey registration/login may fail
- Password login still works as a fallback

**We set:**

```yaml
- WEBAUTHN_RP_ID=localhost
```

### 3. Memory Limit Pairing

Two settings must match:
- `WINDSHIFT_MEMORY_LIMIT_MB` — internal process budget (default 2048)
- `WINDSHIFT_CONTAINER_MEMORY_LIMIT` — Docker hard limit (default `2g`)

**We set both to `1024` / `1g`.** For single-user local dev, 1 GB is plenty. Windshift's docs say **512 MiB is the minimum** process memory; below that it fails at startup.

---

## Proposed Structure

```
~/Projects01/docker-env/
├── windshift/
│   └── Dockerfile
├── data_files/
│   └── windshift/              (SQLite DB + attachments)
└── docker-compose.yml          (windshift service, profile: windshift)
```

**Data folder contents (after setup):**

```
data_files/windshift/
├── windshift.db               (SQLite database — users, projects, issues)
└── attachments/               (uploaded files)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Image | `ghcr.io/windshiftapp/windshift:latest` | Official multi-arch image [citation:6] |
| Port | 3001 (host) → 8080 (container) | Forgejo uses 3000; 3001 is natural next |
| Bind address | `127.0.0.1` (via `.env`) | Secure default (Step 3 pattern) |
| Database | SQLite | No extra container; embedded in binary |
| Data mount | `data_files/windshift/` → `/data` | Persistent storage |
| Memory | 1 GB (both settings aligned) | Single-user dev |
| `SSO_SECRET` | Generated once, stored in `.env` | Session signing; never commit |
| Profile | `windshift` | Gated; opt-in |
| tmpfs | `/tmp:exec,size=64M` | **Mandatory** |
| `WEBAUTHN_RP_ID` | `localhost` | Required for passkey auth |
| Admin setup | First user via browser wizard | Standard Windshift behavior |

---

## Environment Variables

### In `.env`

```ini
# --- Windshift ---
WINDSHIFT_VERSION=latest
WINDSHIFT_WEB_PORT=3001
WINDSHIFT_BIND_ADDRESS=127.0.0.1
WINDSHIFT_MEMORY_LIMIT_MB=1024
WINDSHIFT_CONTAINER_MEMORY_LIMIT=1g
WINDSHIFT_SSO_SECRET=<generated-once>
```

**`WINDSHIFT_SSO_SECRET` generation:**

```bash
openssl rand -hex 32
```

Copy the output into `.env`. **Never commit this value.**

### In `docker-compose.yml`

```yaml
  windshift:
    build:
      context: ./windshift
      args:
        WINDSHIFT_VERSION: ${WINDSHIFT_VERSION}
    image: dev-env-windshift
    container_name: dev-windshift
    restart: unless-stopped
    profiles:
      - windshift
    ports:
      - "${WINDSHIFT_BIND_ADDRESS}:${WINDSHIFT_WEB_PORT}:8080"
    tmpfs:
      - /tmp:exec,size=64M
    mem_limit: ${WINDSHIFT_CONTAINER_MEMORY_LIMIT}
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/windshift:/data
    environment:
      - TZ=${TZ}
      - BASE_URL=http://localhost:${WINDSHIFT_WEB_PORT}
      - SSO_SECRET=${WINDSHIFT_SSO_SECRET}
      - WEBAUTHN_RP_ID=localhost
      - DB_PATH=/data/windshift.db
      - ATTACHMENT_PATH=/data/attachments
      - WINDSHIFT_MEMORY_LIMIT_MB=${WINDSHIFT_MEMORY_LIMIT_MB}
      - SESSION_IP_BINDING=log
    healthcheck:
      test: ["CMD", "/windshift", "healthcheck"]
      interval: 15s
      timeout: 5s
      retries: 5
      start_period: 30s
    networks:
      - dev-net
```

### The `windshift/Dockerfile`

```dockerfile
# ============================================================
# Windshift — Self-hosted task management (Jira alternative)
# Base image: ghcr.io/windshiftapp/windshift
# ============================================================
ARG WINDSHIFT_VERSION=latest
FROM ghcr.io/windshiftapp/windshift:${WINDSHIFT_VERSION}

# Default entrypoint and command inherited from base image.
```

---

## Step-by-Step Implementation Plan

### Step 4.1 — Check port 3001 is free

```bash
sudo lsof -iTCP:3001 -sTCP:LISTEN
```

**If free:** proceed.
**If taken:** switch to `3002` (update `.env` and compose accordingly).

---

### Step 4.2 — Create folder structure

```bash
mkdir -p ~/Projects01/docker-env/windshift
mkdir -p ~/Projects01/docker-env/data_files/windshift
chmod 777 ~/Projects01/docker-env/data_files/windshift
ls -la ~/Projects01/docker-env/windshift/
ls -la ~/Projects01/docker-env/data_files/windshift/
```

---

### Step 4.3 — Create `windshift/Dockerfile`

(Content above.)

---

### Step 4.4 — Generate `SSO_SECRET` and update `.env`

```bash
# Generate secret
openssl rand -hex 32

# Append to .env (paste the generated value)
cat >> ~/Projects01/docker-env/.env <<'EOF'

# --- Windshift ---
WINDSHIFT_VERSION=latest
WINDSHIFT_WEB_PORT=3001
WINDSHIFT_BIND_ADDRESS=127.0.0.1
WINDSHIFT_MEMORY_LIMIT_MB=1024
WINDSHIFT_CONTAINER_MEMORY_LIMIT=1g
WINDSHIFT_SSO_SECRET=<PASTE_GENERATED_SECRET>
EOF
```

**Verify:**

```bash
grep WINDSHIFT ~/Projects01/docker-env/.env
```

---

### Step 4.5 — Update `.env.example`

```bash
cat >> ~/Projects01/docker-env/.env.example <<'EOF'

# --- Windshift (profile: windshift) ---
# Enable with COMPOSE_PROFILES=...,windshift
# Web: http://localhost:3001
# Admin account: first user via browser wizard
WINDSHIFT_VERSION=latest
WINDSHIFT_WEB_PORT=3001
WINDSHIFT_BIND_ADDRESS=127.0.0.1
WINDSHIFT_MEMORY_LIMIT_MB=1024
WINDSHIFT_CONTAINER_MEMORY_LIMIT=1g
# Generate with: openssl rand -hex 32
WINDSHIFT_SSO_SECRET=change-me-generate-with-openssl
EOF
```

---

### Step 4.6 — Add Windshift service to `docker-compose.yml`

Open the file with `nano`, find the `forgejo:` service block (last service before `networks:`), insert the `windshift:` block after it.

**Key points:**
- `profiles: [windshift]`
- `ports:` uses `${WINDSHIFT_BIND_ADDRESS}:${WINDSHIFT_WEB_PORT}:8080`
- `tmpfs: - /tmp:exec,size=64M` — **required**
- `mem_limit: ${WINDSHIFT_CONTAINER_MEMORY_LIMIT}`
- `volumes: ${PROJECTS_ROOT}/docker-env/data_files/windshift:/data`
- `healthcheck:` uses `/windshift healthcheck`

**Validate:**

```bash
cd ~/Projects01/docker-env
grep -n "windshift:" docker-compose.yml
grep -n "^networks:" docker-compose.yml
docker compose config --services | grep windshift
```

---

### Step 4.7 — Enable Windshift profile

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo,windshift/' ~/Projects01/docker-env/.env
grep COMPOSE_PROFILES ~/Projects01/docker-env/.env
```

**Verify Compose sees it:**

```bash
docker compose config --services | grep windshift
```

---

### Step 4.8 — Build and start

```bash
cd ~/Projects01/docker-env
docker compose build windshift
docker compose up -d windshift
docker compose ps windshift
```

**Expected:**
- Image pulls from `ghcr.io` (multi-arch)
- Container starts
- Status: `Up ... (health: starting)` → `(healthy)` after ~30 seconds

---

### Step 4.9 — Wait for healthy and verify

Wait ~30 seconds, then:

```bash
docker compose ps windshift
curl -sS -o /dev/null -w "Health: %{http_code}\n" http://127.0.0.1:3001/
```

**Expected:** `(healthy)` and `200`.

---

### Step 4.10 — Browser test — first-run setup

Open in browser:

```
http://localhost:3001
```

**What to expect:**
- Windshift setup wizard
- Create the first user (becomes administrator)
- Set password

**Confirm the wizard loads and the admin account is created.**

---

### Step 4.11 — Create test project and issue

After login:
1. Create a workspace (or use default)
2. Create a project
3. Create a test issue (e.g., "Test from Step 4")
4. Verify it appears in the list/board

**Confirm the issue is created.**

---

### Step 4.12 — Restart persistence test

```bash
cd ~/Projects01/docker-env
docker compose restart windshift
```

Wait ~20 seconds, then verify:
- `docker compose ps windshift` → `(healthy)`
- Browser → `http://localhost:3001` → login works
- Test issue still visible

**Confirm persistence.**

---

### Step 4.13 — Verify data on host

```bash
ls -la ~/Projects01/docker-env/data_files/windshift/
```

**Expected:**
- `windshift.db` (SQLite database)
- `attachments/` (directory)
- Possibly `plugins/` (if enabled)

**Confirm the data files exist.**

---

### Step 4.14 — Verify LAN access refused

```bash
# Mac's LAN IP (from Step 3): 192.168.0.121
curl -sS -o /dev/null -w "Windshift LAN: %{http_code}\n" --connect-timeout 2 "http://192.168.0.121:3001/" || echo "REFUSED"
```

**Expected:** `REFUSED` (curl exit 7).

---

### Step 4.15 — Cleanup test data (optional)

If you want a clean Windshift instance, delete the test issue/project via UI. Or leave it as your first project.

---

## Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Port 3001 free (or 3002 fallback) | (pending) |
| 2 | Folders created + 777 permissions | (pending) |
| 3 | Dockerfile created | (pending) |
| 4 | `.env` extended with `SSO_SECRET` | (pending) |
| 5 | `.env.example` extended | (pending) |
| 6 | Compose service added (with tmpfs, mem_limit) | (pending) |
| 7 | Profile enabled | (pending) |
| 8 | Compose sees windshift | (pending) |
| 9 | Image built | (pending) |
| 10 | Container started | (pending) |
| 11 | Container healthy | (pending) |
| 12 | Setup wizard loads | (pending) |
| 13 | Admin account created | (pending) |
| 14 | Test issue created | (pending) |
| 15 | Restart persistence verified | (pending) |
| 16 | Data files on host (SQLite) | (pending) |
| 17 | LAN access refused | (pending) |

---

## What Windshift Gives You (Jira-like Features)

Per the official documentation [citation:2][citation:8]:

| Feature | Description |
|---|---|
| **Workspaces** | Self-contained project areas (product, team, initiative) |
| **Work items** | Tasks, bugs, stories, epics — configurable hierarchy |
| **Views** | Board, backlog, list, tree, calendar, roadmap |
| **Collections** | Saved queries (CQL) — like JQL filters |
| **Workflows** | Custom statuses and transitions per workspace |
| **Iterations** | Sprints / releases (time-boxed) |
| **Milestones** | Dated goals that work rolls up into |
| **Time tracking** | Built-in timer on work items |
| **Test management** | Test cases, plans, runs, reports |
| **Customer portals** | External users submit requests |
| **Pages** | Knowledge base next to work |
| **AI assistant** | Built-in AI + coding agent delegation |

**Windshift is a true Jira alternative** — not just an issue tracker like Forgejo. It's the task management tool you deferred Plane for.

---

## Carry-Forward Notes

1. **The `/tmp` tmpfs mount is mandatory.** Without it, large uploads and git operations fail. Don't remove it.

2. **`WEBAUTHN_RP_ID=localhost`** is required for passkey auth. Password login still works without it.

3. **`SSO_SECRET` must be stable.** If you change it, all sessions are invalidated. Store it with your backups [citation:15].

4. **Memory: 1 GB** — both `WINDSHIFT_MEMORY_LIMIT_MB=1024` and `mem_limit=1g` must match. If Windshift crashes at startup, check this.

5. **Port 3001** — if taken, switch to 3002. Update `.env` and compose.

6. **Bind address** — `WINDSHIFT_BIND_ADDRESS=127.0.0.1` follows Step 3 pattern. Toggle to `0.0.0.0` for network access.

7. **Data backup** — back up `data_files/windshift/` (SQLite + attachments) and the `SSO_SECRET` together. Restore with the same secret [citation:15].

8. **First user = admin** — the setup wizard creates the administrator. Until setup completes, anyone reaching the URL can claim admin [citation:15].

9. **Image source** — `ghcr.io/windshiftapp/windshift:latest` (multi-arch ARM64/AMD64). Should work on M4. Verify pull before building.

10. **Healthcheck** — `/windshift healthcheck` is the official health command [citation:1].

11. **No rebuilds of existing services** — Windshift is self-contained.

12. **RAM impact** — ~1 GB when running. Your Docker Desktop has ~8 GB total. With Windshift enabled, the full stack (all databases + web servers + PHP + Forgejo + Windshift) may approach the limit. If you hit memory issues, disable unused services or raise Docker Desktop memory.

---

## Files and System Changes (After Implementation)

**Files created:**

```
~/Projects01/docker-env/windshift/Dockerfile
~/Projects01/docker-env/data_files/windshift/          (SQLite + attachments)
```

**Files modified:**

```
~/Projects01/docker-env/.env                    (6 Windshift vars + COMPOSE_PROFILES)
~/Projects01/docker-env/.env.example            (Windshift block)
~/Projects01/docker-env/docker-compose.yml      (windshift service)
```

**Docker objects created:**

- Image: `dev-env-windshift:latest`
- Container: `dev-windshift`
- No new networks (uses `dev-env_dev-net`)

---

## Summary of the plan:

- ✅ Windshift is a single-container Go binary with embedded SQLite
- ✅ Follows the existing architecture (windshift/ folder + data_files/windshift/)
- ✅ Profile-gated, bound to 127.0.0.1
- ✅ /tmp:exec,size=64M tmpfs mount is mandatory (scratch image, no /tmp)
- ✅ WEBAUTHN_RP_ID=localhost for passkey auth
- ✅ Memory: 1 GB (both settings aligned)
- ✅ 17-step implementation plan with verification checklist
- ✅ Jira-like features documented (workspaces, sprints, boards, roadmaps, etc.)

---

## Next Step

**Begin implementation with Step 4.1 (port check).**

**Say "start step 4"** and we'll proceed through the steps one at a time. Each step will be verified before moving to the next.

---

**End of step_04_windshift_plan.md**