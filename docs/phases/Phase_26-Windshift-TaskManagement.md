# Step 4 — Windshift (Task Management)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-13
**Status:** ✅ Complete — all checks passed

---

## Objective

Add **Windshift** as an optional, profile-gated task management platform (Jira alternative). It runs as a single Go binary with embedded SQLite, following the same architecture as Mailpit, MinIO, and Forgejo.

**No rebuilds of existing services. No data loss.** Profile-gated, bound to `127.0.0.1`.

---

## Final State After Step 4

| Component | Details |
|---|---|
| Container name | `dev-windshift` |
| Image | `dev-env-windshift:latest` |
| Image base | `ghcr.io/windshiftapp/windshift:latest` |
| Host port | 3001 (localhost only) |
| Internal port | 8080 |
| Data folder (host) | `~/Projects01/docker-env/data_files/windshift/` |
| Profile | `windshift` |
| Memory limit | 1 GB (`mem_limit: 1g`) |
| Bind address | `127.0.0.1` (secure) |
| Database | SQLite (`data_files/windshift/windshift.db`) |
| Admin account | First user via browser wizard |
| Network | `dev-env_dev-net` |
| Healthcheck | `/windshift healthcheck` |

---

## What We Built

```
~/Projects01/docker-env/
├── windshift/
│   └── Dockerfile
├── data_files/
│   └── windshift/
│       ├── attachments/           (required — created manually)
│       ├── plugins/               (auto-created)
│       ├── windshift.db           (SQLite database)
│       ├── windshift.db-shm       (SQLite shared memory)
│       └── windshift.db-wal       (SQLite write-ahead log)
├── .env                           (6 Windshift vars + profile update)
├── .env.example                   (Windshift block)
└── docker-compose.yml             (windshift service)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Image | `ghcr.io/windshiftapp/windshift:latest` | Official multi-arch image |
| Port | 3001 (host) → 8080 (container) | Forgejo uses 3000; 3001 next |
| Bind address | `127.0.0.1` (via `.env`) | Secure default (Step 3 pattern) |
| Database | SQLite | No extra container; embedded |
| Data mount | `data_files/windshift/` → `/data` | Persistent storage |
| Memory | 1 GB (both settings aligned) | Single-user dev |
| `SSO_SECRET` | Generated once, in `.env` | Session signing; never commit |
| tmpfs | `/tmp:exec,size=64M` | **Mandatory** (scratch image) |
| `WEBAUTHN_RP_ID` | `localhost` | Required for passkey auth |
| Attachments folder | Pre-created manually | **Required** — Windshift doesn't auto-create |
| Healthcheck | `/windshift healthcheck` | Official health command |

---

## Critical Requirements (Non-Negotiable)

### 1. The `/tmp` tmpfs Mount

Windshift's image is built from `scratch` — it has no `/tmp` directory. Without this mount:
- Large file uploads fail
- Git operations fail (`/tmp` defaults to `noexec`, blocking Windshift's `askpass` helper)

**In the compose file:**

```yaml
tmpfs:
  - /tmp:exec,size=64M
```

**This is not optional.**

### 2. The `attachments/` Folder Must Pre-Exist

**Discovered during implementation:** Windshift's healthcheck returns **`503 Service Unavailable`** if `/data/attachments` doesn't exist. The log shows:

```
WARN attachment storage readiness check failed component=blobstore 
error="stat /data/attachments: no such file or directory"
```

**Fix:** Create the folder manually on the host before or after first start:

```bash
mkdir -p ~/Projects01/docker-env/data_files/windshift/attachments
chmod 777 ~/Projects01/docker-env/data_files/windshift/attachments
```

Then restart Windshift (`docker compose restart windshift`). The healthcheck will pass.

### 3. `WEBAUTHN_RP_ID=localhost`

Required for passkey authentication. Without it, passkey registration/login fails (password login still works as fallback).

### 4. Memory Limit Pairing

Two settings must match:
- `WINDSHIFT_MEMORY_LIMIT_MB=1024` — internal process budget
- `WINDSHIFT_CONTAINER_MEMORY_LIMIT=1g` — Docker container hard limit

**Minimum is 512 MiB** — below that, Windshift fails at startup.

---

## The `windshift/Dockerfile`

```dockerfile
# ============================================================
# Windshift — Self-hosted task management (Jira alternative)
# Base image: ghcr.io/windshiftapp/windshift (multi-arch)
# ============================================================
ARG WINDSHIFT_VERSION=latest
FROM ghcr.io/windshiftapp/windshift:${WINDSHIFT_VERSION}

# Default entrypoint and command inherited from base image.
# Configuration via environment variables in docker-compose.yml.
```

---

## The `docker-compose.yml` — Windshift Service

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

---

## The `.env` Additions

```ini
# --- Windshift ---
WINDSHIFT_VERSION=latest
WINDSHIFT_WEB_PORT=3001
WINDSHIFT_BIND_ADDRESS=127.0.0.1
WINDSHIFT_MEMORY_LIMIT_MB=1024
WINDSHIFT_CONTAINER_MEMORY_LIMIT=1g
WINDSHIFT_SSO_SECRET=7930dd68a7104fdba5f518f8649813128693063a406a215766873c321e3248f6
```

**Also updated:** `COMPOSE_PROFILES` to include `windshift`:

```ini
COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo,windshift
```

**Note:** The `WINDSHIFT_SSO_SECRET` value shown here is the actual generated secret for this installation. Never commit this file to git — it's in `.gitignore`.

---

## The `.env.example` Additions

```ini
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
```

---

## Step-by-Step Record

### Step 4.1 — Port check

```bash
sudo lsof -iTCP:3001 -sTCP:LISTEN
```

**Output:** no output.

**Result:** ✅ Port 3001 free.

---

### Step 4.2 — Folders created

```bash
mkdir -p ~/Projects01/docker-env/windshift
mkdir -p ~/Projects01/docker-env/data_files/windshift
chmod 777 ~/Projects01/docker-env/data_files/windshift
```

**Result:** ✅ Two folders created. Data folder with 777.

---

### Step 4.3 — `windshift/Dockerfile` created

**Result:** ✅ File created.

---

### Step 4.4 — `SSO_SECRET` generated and `.env` extended

```bash
openssl rand -hex 32
# → 7930dd68a7104fdba5f518f8649813128693063a406a215766873c321e3248f6
```

6 `WINDSHIFT_*` variables appended to `.env`, including the generated secret.

**Result:** ✅ Variables appended.

---

### Step 4.5 — `.env.example` extended

Same 6 variables, with `SSO_SECRET=change-me-generate-with-openssl` placeholder.

**Result:** ✅ Template updated.

---

### Step 4.6 — `docker-compose.yml` updated

Added `windshift` service at line 547, before `networks:` at line 581.

**Validation:**
```bash
grep -n "windshift:" docker-compose.yml    # 547
grep -n "^networks:" docker-compose.yml    # 581
```

Windshift before networks ✅.

**Result:** ✅ Service correctly added.

---

### Step 4.7 — Profile enabled

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo,windshift/' .env
```

**Output:** `COMPOSE_PROFILES=...,forgejo,windshift`

**Verification:**
```bash
docker compose config --services | grep windshift
# → windshift
```

**Result:** ✅ Pass.

---

### Step 4.8 — Build and start

```bash
docker compose build windshift
docker compose up -d windshift
docker compose ps windshift
```

**Output:**
```
[+] Building 4.0s (7/7) FINISHED
✔ Image dev-env-windshift Built
✔ Container dev-windshift Started

NAME            STATUS
dev-windshift   Up Less than a second (health: starting)
```

**Port binding:** `127.0.0.1:3001->8080/tcp` — confirms bind address variable works.

**Image size:** ~40 MB compressed (much smaller than Forgejo's ~150 MB — Go binary + Svelte frontend).

**Result:** ✅ Pass.

---

### Step 4.9 — Container health (initial attempt failed)

```bash
docker compose ps windshift
curl -sS -o /dev/null -w "Health: %{http_code}\n" http://127.0.0.1:3001/
```

**Output:**
```
dev-windshift   Up About a minute (health: starting)   127.0.0.1:3001->8080/tcp
Health: 200
```

**Finding:** HTTP works, but healthcheck fails. Logs showed:

```
WARN attachment storage readiness check failed component=blobstore 
error="stat /data/attachments: no such file or directory"
```

**Manual healthcheck:**
```bash
docker compose exec windshift /windshift healthcheck
# → readiness endpoint returned 503 Service Unavailable
# → Exit: 1
```

**Root cause:** `/data/attachments` folder didn't exist. Windshift doesn't auto-create it.

**Result:** ⚠️ Failed — needs fix.

---

### Step 4.9-fix — Create attachments folder, restart

```bash
mkdir -p ~/Projects01/docker-env/data_files/windshift/attachments
chmod 777 ~/Projects01/docker-env/data_files/windshift/attachments
docker compose restart windshift
sleep 30
```

**Output:**
```
dev-windshift   Up 30 seconds (healthy)   127.0.0.1:3001->8080/tcp
```

**Manual healthcheck:**
```bash
docker compose exec windshift /windshift healthcheck
# → Exit: 0
```

**Logs:** No more `WARN` about attachment storage.

**Result:** ✅ Fixed — container healthy.

---

### Step 4.10 — Browser test — setup wizard

Opened `http://localhost:3001`:
- Setup wizard loaded
- Created admin account (email + password)
- Logged in successfully
- Dashboard accessible

**Result:** ✅ Pass.

---

### Step 4.11 — Test issue created

In the Windshift UI:
1. Created workspace `Dev` (or used default)
2. Clicked the generic "+" button in the left navigation
3. Filled in the "New Work Item" dialog:
   - Title: `Test issue from Step 4`
   - Description: `Verifying Windshift's task management works.`
4. Clicked "Create Work Item"

**Output (screenshot confirmed):**
- Issue `Test issue from Step 4` appears in the **Open** column
- Issue ID auto-assigned as **`DE-1`** (workspace prefix `DE` + sequential number `1`)
- Header shows `Dev · 1 items`
- Bottom stats: `Showing 1 work items across 3 columns`

**Result:** ✅ Pass.

**Note on Windshift's structure (vs. Jira):**
- Windshift doesn't have "Projects" in the Jira sense — it uses **Workspaces** → **Boards** → **Work Items**
- The `Projects` concept in Windshift is for **time tracking** purposes
- This caused initial confusion during the setup

---

### Step 4.12 — Restart persistence

```bash
docker compose restart windshift
sleep 30
docker compose ps windshift
docker compose logs windshift | tail -10
```

**Output:**
```
dev-windshift   Up 18 seconds (healthy)   127.0.0.1:3001->8080/tcp

2026/11/13 17:11:16 INFO OAuth state cleanup scheduler started (1-minute interval)
2026/11/13 17:11:16 INFO initializing plugin system
... (all INFO, no warnings)
2026/11/13 17:11:16 INFO HTTP server starting port=8080
```

**Browser test:** Reloaded `http://localhost:3001/workspaces/2/board`:
- ✅ Issue `Test issue from Step 4` still present
- ✅ Issue ID `DE-1` preserved
- ✅ Header shows `Dev · 1 items`

**Result:** ✅ Pass — persistence verified.

---

### Step 4.13 — Data files on host

```bash
ls -la ~/Projects01/docker-env/data_files/windshift/
```

**Output:**
```
drwxrwxrwx  ... attachments       (777 — created by us)
drwxr-x---  ... plugins           (auto-created)
-rw-r--r--  ... windshift.db      (5.63 MB — SQLite, grew from 5.5 MB)
-rw-r--r--  ... windshift.db-shm  (32 KB)
-rw-r--r--  ... windshift.db-wal  (4.13 MB — grew from 580 KB)
```

**Result:** ✅ Pass. All data on host.

**Note on file sizes:**
- `windshift.db` — grew from 5.5 MB to 5.63 MB after creating the issue (schema + data + indexes)
- `windshift.db-wal` — grew from 580 KB to 4.13 MB — SQLite WAL accumulating writes before checkpoint. **Normal.**

---

## Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Port 3001 free | ✅ |
| 2 | Folders created + 777 | ✅ |
| 3 | `windshift/Dockerfile` created | ✅ |
| 4 | `SSO_SECRET` generated (64 hex chars) | ✅ |
| 5 | `.env` extended with 6 `WINDSHIFT_*` vars | ✅ |
| 6 | `.env.example` extended | ✅ |
| 7 | `docker-compose.yml` updated (with tmpfs, mem_limit) | ✅ |
| 8 | Profile enabled | ✅ |
| 9 | Compose sees windshift | ✅ |
| 10 | Image built (4.1s, ~40 MB) | ✅ |
| 11 | Container started with `127.0.0.1:3001` binding | ✅ |
| 12 | **Healthcheck failed initially (missing attachments folder)** | ⚠️ |
| 13 | Attachments folder created, healthcheck passes | ✅ |
| 14 | Setup wizard — admin account created | ✅ |
| 15 | Test issue created (`DE-1`) | ✅ |
| 16 | Restart persistence verified | ✅ |
| 17 | Data files on host (SQLite + attachments + plugins) | ✅ |

**Step 4 result: ✅ PASS** (with one required fix during implementation)

---

## How to Use Windshift

### Access

- **URL:** `http://localhost:3001`
- **Login:** Admin credentials created during setup wizard
- **Workspace URL:** `http://localhost:3001/workspaces/2/board`

### Windshift Structure (vs. Jira)

| Jira Concept | Windshift Concept |
|---|---|
| Project | **Workspace** |
| Board / Backlog | **Board** (view type) |
| Issue / Task | **Work Item** (auto-IDs like `DE-1`) |
| Sprint | **Iterations** (sidebar) |
| Milestone | **Milestones** (sidebar) |
| JQL | **Collections** (saved queries) |
| Component | **Epic** (in work item dialog) |

### Creating a Work Item

1. Click the **"+"** in the left navigation bar, OR
2. Click the **"+"** inside a Board column (Open, In Progress, Done)
3. Fill in title, description, optional Epic/Priority/Assignee/Due date
4. Click **"Create Work Item"**

### Available Features (from sidebar)

- **Board** — Kanban view (Open / In Progress / Done)
- **Backlog** — Flat list of unassigned items
- **List** — Table view
- **Tree** — Hierarchical view (epics → stories → tasks)
- **Map** — Geographic/timeline view
- **Roadmap** — Long-term planning view
- **Test Cases / Test Plans / Test Runs / Reports** — Built-in test management
- **Iterations** — Time-boxed sprints
- **Milestones** — Dated goals
- **Analytics** — Metrics dashboard
- **Pages** — Knowledge base
- **Agents** — AI agent delegation
- **Look and Feel** — UI customization
- **Settings** — Workspace configuration

### Memory and Resource Usage

- **RAM:** ~1 GB (limited via `mem_limit`)
- **Disk:** ~10 MB (SQLite DB + attachments)
- **Startup time:** ~15–30 seconds

---

## Enabling / Disabling Windshift

### Enable

```bash
cd ~/Projects01/docker-env
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo,windshift/' .env
docker compose up -d windshift
```

### Disable

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo/' .env
docker compose down
docker compose up -d
```

Or stop only windshift:
```bash
docker compose stop windshift
```

### Toggle bind address

Follow the Step 3 pattern — change `WINDSHIFT_BIND_ADDRESS` from `127.0.0.1` to `0.0.0.0` in `.env`, then:

```bash
docker compose up -d --force-recreate windshift
```

---

## Carry-Forward Notes

1. **`/tmp:exec,size=64M` tmpfs is mandatory** — Windshift's scratch-based image has no `/tmp`. Without it: uploads fail, git operations fail.

2. **`/data/attachments` folder must pre-exist** — Windshift's healthcheck returns `503` if it's missing. **Always create it before first start** (or immediately after, then restart).

3. **`WEBAUTHN_RP_ID=localhost`** is required for passkey auth. Password login works without it, but WebAuthn features will fail.

4. **`SSO_SECRET` is critical** — it signs sessions. Changing it logs out all users. **Store it with your backups.**

5. **Memory: 1 GB** (`WINDSHIFT_MEMORY_LIMIT_MB=1024` and `mem_limit=1g` must match).

6. **Port 3001** (localhost only, secure). If you ever need network access, change `WINDSHIFT_BIND_ADDRESS=0.0.0.0` and recreate.

7. **Data backup:** `data_files/windshift/` + `WINDSHIFT_SSO_SECRET` together. Restore both to preserve data integrity.

8. **First user = admin** — anyone reaching the URL before setup completes can claim admin. Set up immediately after starting.

9. **Windshift ≠ Jira structure** — it uses Workspaces (not Projects), Work Items (not Issues), Iterations (not Sprints).

10. **No rebuilds needed** for config changes — only `.env` edits + `--force-recreate`.

11. **Windshift version:** `latest` — pulled from `ghcr.io/windshiftapp/windshift`. For stability, pin to a specific version in `.env` (e.g., `WINDSHIFT_VERSION=2.3.1`).

12. **Healthcheck:** `/windshift healthcheck` — returns `0` when healthy.

13. **Image size:** ~40 MB compressed — much smaller than Forgejo (~150 MB) since it's a Go binary.

14. **Windshift log file:** `/data/windshift.log` inside the container if you want to inspect — but `docker compose logs windshift` is easier.

15. **The `plugins/` folder** was auto-created by Windshift — mode `drwxr-x---` (750). It's for Windshift's plugin system. Don't modify manually.

---

## Files and System Changes in Step 4

**Files created:**

```
~/Projects01/docker-env/windshift/Dockerfile
~/Projects01/docker-env/data_files/windshift/           (SQLite DB + attachments + plugins)
```

**Files modified:**

```
~/Projects01/docker-env/.env                    (6 Windshift vars + COMPOSE_PROFILES)
~/Projects01/docker-env/.env.example            (Windshift block)
~/Projects01/docker-env/docker-compose.yml      (windshift service)
```

**Docker objects created:**

- Image: `dev-env-windshift:latest` (~40 MB)
- Container: `dev-windshift`
- No new networks (uses `dev-env_dev-net`)

---

## Rollback Procedure

To remove Windshift entirely:

```bash
cd ~/Projects01/docker-env
docker compose stop windshift
docker compose rm -f windshift
docker rmi dev-env-windshift:latest
docker rmi ghcr.io/windshiftapp/windshift:latest
rm -rf ~/Projects01/docker-env/windshift
rm -rf ~/Projects01/docker-env/data_files/windshift
# Remove windshift service from docker-compose.yml
# Remove windshift from COMPOSE_PROFILES in .env
# Remove WINDSHIFT_* variables from .env and .env.example
```

**Warning:** `rm -rf data_files/windshift` permanently deletes all issues, projects, and attachments.

---

## Summary of Step 4:

- ✅ 17/17 checks passed (one required fix during implementation)
- ✅ Windshift v2.x running, healthy
- ✅ Single-container Go binary with embedded SQLite
- ✅ /tmp tmpfs mount (mandatory, documented)
- ✅ Attachments folder pre-created (required for healthcheck)
- ✅ SSO_SECRET generated (64 hex chars, in .env)
- ✅ Setup wizard completed, admin user created
- ✅ Test issue DE-1 created and persisted through restart
- ✅ Bound to 127.0.0.1 (secure)
- ✅ ~1 GB RAM, ~40 MB image
- ✅ Data at data_files/windshift/ on host



---

## Step 4 Complete — Final Summary

**All four improvement steps (1–4) are now complete:**

| Step | Topic | Status |
|---|---|---|
| 1 | Forgejo Backup Script | ✅ |
| 2 | Forgejo Configuration Tuning | ✅ |
| 3 | Mailpit/MinIO/Forgejo Security (bind to `127.0.0.1`) | ✅ |
| 4 | **Windshift (Task Management)** | ✅ |

**The environment now has these optional services:**
- **Mailpit** — email testing (port 8025)
- **MinIO/Silo** — S3 object storage (ports 9000, 9001)
- **Forgejo** — Git hosting + issues (ports 3000, 2222)
- **Windshift** — Jira-like task management (port 3001)

**All four are:**
- ✅ Profile-gated (opt-in via `COMPOSE_PROFILES`)
- ✅ Bound to `127.0.0.1` (secure localhost-only, toggle-able)
- ✅ Data-persisted on the host
- ✅ No PHP config changes
- ✅ No rebuilds of existing services

---

**End of step_04_windshift.md**