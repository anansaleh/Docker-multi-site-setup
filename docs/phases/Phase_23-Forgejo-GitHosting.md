# Phase 23 — Forgejo (Git Hosting + Task Management)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-06
**Status:** ✅ Complete — all checks passed (with documented deviations)

---

## Objective

Add **Forgejo** as an optional local Git hosting platform with built-in issue tracking (task management). Gated behind the `forgejo` profile, using **SQLite** as its database.

**No `php.ini` changes. No rebuilds.**

---

## ⚠️ Two Deviations From Original Plan

### Deviation 1 — Image Registry Changed

**Original plan:** `codeberg.org/forgejo/forgejo:latest`

**What happened:**
- `docker pull codeberg.org/forgejo/forgejo:latest` returned:
  ```
  Error response from daemon: failed to resolve reference "codeberg.org/forgejo/forgejo:latest":
  codeberg.org/forgejo/forgejo:latest: not found
  ```
- Codeberg's registry garbage-collects old manifests — the `latest` tag was unavailable.

**Solution:** Switched to **`code.forgejo.org/forgejo/forgejo:17`** — Codeberg's official mirror, with a pinned major version tag.

**Pull output:**
```
17: Pulling from forgejo/forgejo
...
Digest: sha256:fcd19ff4ebc85fb098a67e8e1d0d5a84d07dd6e8a23edcfdfd5b71a6178953be
Status: Downloaded newer image for code.forgejo.org/forgejo/forgejo:17
```

### Deviation 2 — Username `admin` is Reserved

**Original assumption:** Could use `admin` as the Forgejo administrator username.

**What happened:** During the setup wizard, Forgejo rejected the username with:
```
Administrator username is invalid, username is reserved
```

**Why:** Forgejo (like Gitea) reserves `admin` because the URL path `/admin` is the administration panel. Other reserved usernames include `api`, `user`, `repo`, `org`, `login`, `assets`, `explore`, `issues`, `pulls`, `notifications`, `ghost`, `forgejo-actions`.

**Solution:** Used **`anansaleh`** as the admin username.

---

## Final State After Phase 23

| Component | Details |
|---|---|
| Container name | `dev-forgejo` |
| Image | `dev-env-forgejo:latest` |
| Image base | **`code.forgejo.org/forgejo/forgejo:17`** |
| Forgejo version | 17.0.1 (Gitea 1.22.0 core) |
| Host web port | 3000 |
| Host SSH port | 2222 (→ container port 22) |
| Data folder (host) | `~/Projects01/docker-env/data_files/forgejo/` |
| Logs folder (host) | `~/Projects01/docker-env/logs/forgejo/` (empty — stdout) |
| Profile | `forgejo` |
| Database | **SQLite** (`data_files/forgejo/gitea/forgejo.db`) |
| Admin username | `anansaleh` |
| SSH key registered | `MacBook-Anans` |
| Network | `dev-env_dev-net` |
| Healthcheck | `curl http://localhost:3000/api/v1/version` |
| RAM usage | ~500 MB – 1 GB |

---

## What We Built

```
~/Projects01/docker-env/
├── forgejo/
│   └── Dockerfile
├── data_files/
│   └── forgejo/
│       ├── gitea/              (Forgejo working dir)
│       │   ├── conf/app.ini    (config)
│       │   ├── forgejo.db      (SQLite database)
│       │   ├── avatars/, attachments/, indexers/, etc.
│       ├── git/                (bare git repositories)
│       │   └── repositories/
│       │       └── anansaleh/
│       │           └── test-repo.git/
│       └── ssh/                (SSH host keys — 700 perms)
├── logs/
│   └── forgejo/                (empty — stdout logging)
├── .env                        (3 Forgejo vars)
├── .env.example                (template)
└── docker-compose.yml          (forgejo service with profile)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Image | **`code.forgejo.org/forgejo/forgejo:17`** | Only viable source (Codeberg mirror) |
| Version pin | `17` (major version) | Avoids `latest` GC issues |
| Database | **SQLite** | No extra container, no credentials |
| Web port | 3000 (host + container) | Forgejo default |
| SSH port | 2222 (host) → 22 (container) | Avoids macOS SSH port 22 conflict |
| Data mount | `data_files/forgejo/` → `/data` | Standard Forgejo data path |
| User UID/GID | 1000 / 1000 | Standard for Forgejo image |
| Profile | `forgejo` | Gated; only starts when enabled |
| Admin username | `anansaleh` | `admin` is reserved |
| Default branch | `main` | Forgejo 17 convention |

---

## The `forgejo/Dockerfile`

```dockerfile
# ============================================================
# Forgejo — Self-hosted Git hosting + issue tracking
# Base image: code.forgejo.org mirror (official Codeberg mirror)
# ============================================================
ARG FORGEJO_VERSION=17
FROM code.forgejo.org/forgejo/forgejo:${FORGEJO_VERSION}

# Default entrypoint and command inherited from base image.
# Configuration via environment variables in docker-compose.yml.
```

---

## The `docker-compose.yml` — Forgejo Service

```yaml
  forgejo:
    build:
      context: ./forgejo
      args:
        FORGEJO_VERSION: ${FORGEJO_VERSION}
    image: dev-env-forgejo
    container_name: dev-forgejo
    restart: unless-stopped
    profiles:
      - forgejo
    ports:
      - "${FORGEJO_WEB_PORT}:3000"
      - "${FORGEJO_SSH_PORT}:22"
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/forgejo:/data
      - ${PROJECTS_ROOT}/docker-env/logs/forgejo:/var/log/forgejo
      - /etc/timezone:/etc/timezone:ro
      - /etc/localtime:/etc/localtime:ro
    environment:
      - TZ=${TZ}
      - USER_UID=1000
      - USER_GID=1000
      - FORGEJO__database__DB_TYPE=sqlite3
      - FORGEJO__database__PATH=/data/gitea/forgejo.db
      - FORGEJO__server__DOMAIN=localhost
      - FORGEJO__server__HTTP_PORT=3000
      - FORGEJO__server__SSH_DOMAIN=localhost
      - FORGEJO__server__SSH_PORT=${FORGEJO_SSH_PORT}
      - FORGEJO__server__ROOT_URL=http://localhost:${FORGEJO_WEB_PORT}/
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3000/api/v1/version"]
      interval: 15s
      timeout: 5s
      retries: 5
      start_period: 30s
    networks:
      - dev-net
```

**Key points:**
- **`profiles: [forgejo]`** — only starts when `forgejo` is in `COMPOSE_PROFILES`
- **`FORGEJO__database__DB_TYPE=sqlite3`** — explicit SQLite
- **`FORGEJO__database__PATH=/data/gitea/forgejo.db`** — SQLite in mounted data folder
- **`FORGEJO__server__SSH_PORT=${FORGEJO_SSH_PORT}`** — clone URLs show port 2222
- **`USER_UID=1000` / `USER_GID=1000`** — standard Forgejo image settings
- **`/etc/timezone` + `/etc/localtime`** — read-only mounts for correct time display

---

## The `.env` Additions

```ini
# --- Forgejo ---
FORGEJO_VERSION=17
FORGEJO_WEB_PORT=3000
FORGEJO_SSH_PORT=2222
```

**Also updated:** `COMPOSE_PROFILES` to include `forgejo`:

```ini
COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo
```

---

## The `.env.example` Additions

```ini
# --- Forgejo (profile: forgejo) ---
# Enable with COMPOSE_PROFILES=...,forgejo
# Web: http://localhost:3000
# SSH: ssh://git@localhost:2222
# Admin account: created in first-run setup wizard
FORGEJO_VERSION=17
FORGEJO_WEB_PORT=3000
FORGEJO_SSH_PORT=2222
```

---

## Step-by-Step Record

### Step 23.0 — Image pull test (FAILED first attempt)

**Command:**
```bash
docker pull codeberg.org/forgejo/forgejo:latest
```

**Output:**
```
Error response from daemon: failed to resolve reference "codeberg.org/forgejo/forgejo:latest":
codeberg.org/forgejo/forgejo:latest: not found
```

**Root cause:** Codeberg's registry garbage-collected the `latest` tag.

**Fix:** Switched to `code.forgejo.org/forgejo/forgejo:17` (Codeberg's official mirror, pinned to major version 17):

```bash
docker pull code.forgejo.org/forgejo/forgejo:17
# Status: Downloaded newer image for code.forgejo.org/forgejo/forgejo:17
```

**Result:** ✅ Image pulled successfully.

---

### Step 23.1 — Port check

```bash
sudo lsof -iTCP:3000 -sTCP:LISTEN
sudo lsof -iTCP:2222 -sTCP:LISTEN
```

**Output:** no output from either.

**Result:** ✅ Both ports free.

---

### Step 23.2 — Folders created

```bash
mkdir -p ~/Projects01/docker-env/forgejo
mkdir -p ~/Projects01/docker-env/data_files/forgejo
mkdir -p ~/Projects01/docker-env/logs/forgejo
chmod 777 ~/Projects01/docker-env/data_files/forgejo
chmod 777 ~/Projects01/docker-env/logs/forgejo
```

**Result:** ✅ All 3 folders created. `data_files/forgejo/` and `logs/forgejo/` with 777 permissions.

**Note on first attempt:** The `forgejo/` folder didn't exist when trying to create the Dockerfile (jumped ahead of the plan). Folders were created after that — Dockerfile then created successfully.

---

### Step 23.3 — `forgejo/Dockerfile` created

Uses `code.forgejo.org/forgejo/forgejo:17` (with the mirror fix from Step 23.0).

**Result:** ✅ File created.

---

### Step 23.4 — `.env` extended

Added 3 variables: `FORGEJO_VERSION=17`, `FORGEJO_WEB_PORT=3000`, `FORGEJO_SSH_PORT=2222`.

**Result:** ✅ Variables appended.

**Note:** `FORGEJO_VERSION=17` (not `latest`) matches the Dockerfile `ARG` and the pulled image.

---

### Step 23.5 — `.env.example` extended

Added Forgejo block with comments.

**Result:** ✅ Template updated.

---

### Step 23.6 — `docker-compose.yml` updated

Added `forgejo` service at line 498, before `networks:` at line 535.

**Validation:**
```bash
grep -n "forgejo:" docker-compose.yml    # 498:  forgejo:
grep -n "^networks:" docker-compose.yml  # 535:networks:
```

Forgejo before networks ✅.

**Result:** ✅ Service correctly added.

---

### Step 23.7 — Compose structure validated

```bash
sed -n '490,535p' docker-compose.yml
```

Confirmed:
- End of `minio` service
- Full `forgejo` service block
- Start of `networks:` section

**Result:** ✅ Pass.

---

### Step 23.8 — Profile enabled

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo/' ~/Projects01/docker-env/.env
```

**Result:** ✅ Profile enabled.

---

### Step 23.9 — Compose sees forgejo

```bash
docker compose config --services | grep -E "mailpit|minio|forgejo"
```

**Output:**
```
minio
forgejo
mailpit
```

**Result:** ✅ All three profile-gated services visible.

---

### Step 23.10 — Build and start

```bash
docker compose build forgejo
docker compose up -d forgejo
docker compose ps forgejo
```

**Output:**
```
[+] Building 0.2s (7/7) FINISHED
✔ Image dev-env-forgejo Built  0.3s
✔ Container dev-forgejo Started

NAME         STATUS                                     PORTS
dev-forgejo  Up Less than a second (health: starting)   0.0.0.0:3000->3000/tcp, 0.0.0.0:2222->22/tcp
```

**Result:** ✅ Build instant (image cached from pull). Container started.

---

### Step 23.11 — Container running but healthcheck failing (install mode)

**Logs:**
```
Generating /data/ssh/ssh_host_ed25519_key...
Generating /data/ssh/ssh_host_rsa_key...
Settings saved to: "/data/gitea/conf/app.ini"
Generating /data/ssh/ssh_host_ecdsa_key...
Server listening on :: port 22.
Server listening on 0.0.0.0 port 22.
Starting Forgejo on PID: 15
Forgejo version: 17.0.1+gitea-1.22.0 built with GNU Make 4.4.1, go1.26.10
RunMode: prod
AppPath: /usr/local/bin/gitea
WorkPath: /data/gitea
Prepare to run install page
Listen: http://0.0.0.0:3000
AppURL(ROOT_URL): http://localhost:3000/
Starting new Web server: tcp:0.0.0.0:3000 on PID: 15

router: completed GET /api/v1/version, 404 Not Found @ install/routes.go:37
(repeated 404s every ~5s)
```

**Root cause:** Forgejo is in **install mode** (first-run wizard). Until setup is completed, API routes return `404`. The healthcheck correctly reports this as "not fully ready."

**Result:** ⚠️ Expected behavior — needs setup completion.

---

### Step 23.12 — Setup wizard completed

Opened `http://localhost:3000` in browser. The wizard loaded.

**First attempt — failed:**
- Tried username `admin`
- Error: `Administrator username is invalid, username is reserved`

**Fix:** Used username `anansaleh`.

**Successful setup:**
- Database: SQLite3 (pre-filled by env vars)
- Database Path: `/data/gitea/forgejo.db` (pre-filled)
- Admin username: `anansaleh`
- Password: (chosen)
- Email: `admin@forgejo.local`
- Clicked Install

**Result:** ✅ Setup completed. Admin user created.

---

### Step 23.13 — Container healthy

```bash
docker compose ps forgejo
curl -sS http://localhost:3000/api/v1/version
```

**Output:**
```
NAME         STATUS                    PORTS
dev-forgejo  Up 8 minutes (healthy)    0.0.0.0:3000->3000/tcp, 0.0.0.0:2222->22/tcp

{"version":"17.0.1+gitea-1.22.0"}
```

**Result:** ✅ Pass — healthcheck now returns 200 after install completion.

---

### Step 23.14 — Data files on host

```bash
ls -la ~/Projects01/docker-env/data_files/forgejo/
ls -la ~/Projects01/docker-env/data_files/forgejo/gitea/
ls -la ~/Projects01/docker-env/data_files/forgejo/gitea/conf/
```

**Output:**
```
data_files/forgejo/
├── git/           (repo storage)
├── gitea/         (Forgejo work dir)
└── ssh/           (700 — SSH host keys)

data_files/forgejo/gitea/
├── actions_artifacts/
├── actions_id_token/
├── actions_log/
├── attachments/
├── avatars/
├── conf/          (app.ini)
├── forgejo.db     (2.36 MB — SQLite)
├── forgejo.db-shm
├── forgejo.db-wal
├── home/
├── indexers/      (700)
├── jwt/
├── log/
├── packages/
├── queues/
├── repo-archive/
├── repo-avatars/
├── sessions/
└── tmp/

data_files/forgejo/gitea/conf/
└── app.ini        (1975 bytes)
```

**Result:** ✅ All Forgejo data on host. SQLite database 2.36 MB.

---

### Step 23.15 — Test repository created

Via Forgejo UI:
- Repo name: `test-repo`
- Visibility: Public
- Initialized with `.gitignore`

**URL:** `http://localhost:3000/anansaleh/test-repo`

**Result:** ✅ Repo created. URL confirmed.

---

### Step 23.16 — SSH clone + commit + push

**Step 1 — Verified SSH key exists** (already had one from previous work).

**Step 2 — Added public key to Forgejo:**
- Title: `MacBook-Anans`
- Fingerprint: `SHA256:rvnuuTE/d670zJVviBw69HV1mSldWW6qsXpQKSOwrkl`

**Step 3 — SSH connection test:**
```bash
ssh -T -p 2222 git@localhost
```

**Output:**
```
Warning: Permanently added '[localhost]:2222' (ED25519) to the list of known hosts.
Hi there, anansaleh! You've successfully authenticated with the key named MacBook-Anans,
but Forgejo does not provide shell access.
```

**First attempt — host key verification failed:** typed `yrs` (typo) and `no` — rejected.
**Fix:** re-ran and typed `yes`.

**Step 4 — Clone:**
```bash
cd /tmp
rm -rf test-repo
git clone ssh://git@localhost:2222/anansaleh/test-repo.git
```

**Output:**
```
Cloning into 'test-repo'...
remote: Enumerating objects: 3, done.
remote: Counting objects: 100% (3/3), done.
remote: Total 3 (delta 0), reused 0 (delta 0), pack-reused 0 (from 0)
Receiving objects: 100% (3/3), done.
```

**Step 5 — Commit + push:**
```bash
cd /tmp/test-repo
echo "# Test Repo" > README.md
echo "This is a test repository for Phase 23." >> README.md
git add README.md
git -c user.name="Anan Saleh" -c user.email="anansaleh@localhost" commit -m "Initial commit from Mac"
git push -u origin master 2>&1 || git push -u origin main 2>&1
```

**Output:**
```
[main eb3d1d3] Initial commit from Mac
 1 file changed, 2 insertions(+), 2 deletions(-)
error: src refspec master does not match any
error: failed to push some refs to 'ssh://localhost:2222/anansaleh/test-repo.git'
Enumerating objects: 5, done.
Counting objects: 100% (5/5), done.
...
To ssh://localhost:2222/anansaleh/test-repo.git
   bf4ca4d..eb3d1d3  main -> main
branch 'main' set up to track 'origin/main'.
```

**Note on `master` failure:** Forgejo 17 uses `main` as the default branch, not `master`. The `master` push failed (expected), then `main` push succeeded.

**Result:** ✅ SSH clone, commit, push all work.

---

### Step 23.17 — Commit visible in web UI

Opened `http://localhost:3000/anansaleh/test-repo` in browser.

**Confirmed:**
- 2 commits visible (`bf4ca4d` initial + `eb3d1d3` from Mac)
- Author shows as `Anan Saleh` for the new commit
- README.md renders with `# Test Repo` content
- Branch dropdown shows `main`

**Result:** ✅ Pass.

---

### Step 23.18 — Git repo structure on host filesystem

```bash
find ~/Projects01/docker-env/data_files/forgejo/git/repositories -maxdepth 3 -type d
```

**Output:**
```
data_files/forgejo/git/repositories
data_files/forgejo/git/repositories/anansaleh
data_files/forgejo/git/repositories/anansaleh/test-repo.git
data_files/forgejo/git/repositories/anansaleh/test-repo.git/objects
data_files/forgejo/git/repositories/anansaleh/test-repo.git/info
data_files/forgejo/git/repositories/anansaleh/test-repo.git/logs
data_files/forgejo/git/repositories/anansaleh/test-repo.git/refs
```

**Bare git repo structure:**
```
test-repo.git/
├── config              (85 bytes)
├── git-daemon-export-ok
├── HEAD                (21 bytes)
├── info/
├── logs/
├── objects/            (commit data)
└── refs/               (branch pointers)
```

**Result:** ✅ Standard bare git repository structure on host.

---

### Step 23.19 — Restart persistence

```bash
docker compose restart forgejo
docker compose ps forgejo
curl -sS http://localhost:3000/api/v1/version
```

**Output:**
```
NAME         STATUS                    PORTS
dev-forgejo  Up 10 seconds (healthy)   0.0.0.0:3000->3000/tcp, 0.0.0.0:2222->22/tcp

{"version":"17.0.1+gitea-1.22.0"}
```

**Result:** ✅ Container back to healthy in ~10 seconds.

---

### Step 23.20 — Repo intact after restart

Opened `http://localhost:3000/anansaleh/test-repo` in browser.

**Confirmed:**
- Repo page loads
- 2 commits still shown
- README.md content still visible

**Result:** ✅ Pass — persistence works.

---

### Step 23.21 — Issue creation works

In Forgejo UI:
- Navigate to `test-repo` → Issues tab → New Issue
- Title: `Test issue from Phase 23`
- Description: `Verifying Forgejo's issue tracker works as task management.`
- Click Create

**Confirmed:**
- Issue appears in Issues list
- `#1` (first issue)
- Status: Open

**Result:** ✅ Pass — Forgejo's built-in task management works.

---

### Step 23.22 — Issue closed + deleted

In Forgejo UI:
- Opened issue
- Closed it (status → Closed)
- Deleted it

**Confirmed:**
- Closed successfully
- Deleted successfully

**Result:** ✅ Pass.

---

## Phase 23 Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Image pulls (from `code.forgejo.org`) | ✅ |
| 2 | Ports 3000/2222 free | ✅ |
| 3 | Folders created + 777 | ✅ |
| 4 | `forgejo/Dockerfile` created | ✅ |
| 5 | `.env` extended | ✅ |
| 6 | `.env.example` extended | ✅ |
| 7 | `docker-compose.yml` updated | ✅ |
| 8 | Compose structure validated | ✅ |
| 9 | Profile enabled | ✅ |
| 10 | Compose sees forgejo | ✅ |
| 11 | Image built (cached) | ✅ |
| 12 | Container started | ✅ |
| 13 | Healthcheck initially fails (install mode) | ✅ Expected |
| 14 | Setup wizard completed | ✅ |
| 15 | **Username `admin` rejected (reserved)** | ⚠️ Deviation |
| 16 | Admin user `anansaleh` created | ✅ |
| 17 | Container healthy after install | ✅ |
| 18 | Data files on host (SQLite, config, SSH) | ✅ |
| 19 | Test repo created via UI | ✅ |
| 20 | SSH key added to Forgejo | ✅ |
| 21 | SSH connection test passes | ✅ |
| 22 | Clone via SSH works | ✅ |
| 23 | Commit + push work | ✅ |
| 24 | Commit visible in web UI | ✅ |
| 25 | Git repo structure on host | ✅ |
| 26 | **Restart persistence verified** | ✅ |
| 27 | Repo intact after restart (browser) | ✅ |
| 28 | Issue creation works | ✅ |
| 29 | Issue closed + deleted | ✅ |

**Phase 23 result: ✅ PASS** (with documented deviations)

---

## How to Use Forgejo

### Web UI

- **URL:** `http://localhost:3000`
- **Login:** `anansaleh` + your password
- **Your profile:** `http://localhost:3000/anansaleh`
- **Admin panel:** `http://localhost:3000/-/admin` (visible only after login as admin)

### Clone via SSH

```bash
git clone ssh://git@localhost:2222/<username>/<repo>.git
```

Example:
```bash
git clone ssh://git@localhost:2222/anansaleh/my-project.git
```

**Copy the exact clone URL** from the repo page (green "Code" button → SSH tab) — it always shows the correct format.

### Clone via HTTP

```bash
git clone http://localhost:3000/<username>/<repo>.git
```

Requires password auth (your Forgejo password). For automation, use a personal access token as the password.

### Add SSH key for a new machine

1. `cat ~/.ssh/id_ed25519.pub`
2. Forgejo UI → avatar → Settings → SSH / GPG Keys → Add Key
3. Paste public key
4. Title: any descriptive name

### Create a repository via UI

1. Click **"+"** (top right) → **"New Repository"**
2. Owner: `anansaleh` (or create an org)
3. Name: `my-project`
4. Visibility: Public or Private
5. Initialize: optional (adds README, .gitignore, license)
6. Create

### Task Management (Issues)

Per-repository (not global):
1. Open any repo → **Issues** tab
2. **New Issue** — add title, description, labels, milestone, assignees
3. **Close Issue** when done
4. Filter, search, assign

**For agile workflows (sprints, cycles)**, see Plane (deferred — would be a separate isolated stack).

---

## Enabling / Disabling Forgejo

### Enable

```bash
cd ~/Projects01/docker-env
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo/' .env
docker compose up -d
```

### Disable

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio/' .env
docker compose down
docker compose up -d
```

Or stop only forgejo:
```bash
docker compose stop forgejo
```

---

## Carry-Forward Notes for Future Phases

1. **Image source:** `code.forgejo.org/forgejo/forgejo:17` (not `codeberg.org/forgejo/forgejo`). The Codeberg registry's `latest` tag was unavailable; the mirror at `code.forgejo.org` works.

2. **Version pin:** `17` (major version) — auto-pulls latest patch. Update by changing `.env` `FORGEJO_VERSION=18` (when 18 is released) and rebuilding.

3. **Admin username:** `anansaleh` — **cannot be `admin`** (reserved by Forgejo's URL routing).

4. **SQLite database:** `data_files/forgejo/gitea/forgejo.db` (2.36 MB after setup). Back this up before destructive operations.

5. **SSH port:** host 2222 → container 22. Clone URLs show `:2222` correctly.

6. **SSH key registered:** `MacBook-Anans` with fingerprint `SHA256:rvnuuTE/d670zJVviBw69HV1mSldWW6qsXpQKSOwrkl`.

7. **Data directory structure:**
   - `data_files/forgejo/gitea/` — Forgejo working dir (config, SQLite, sessions, indexers)
   - `data_files/forgejo/git/` — bare git repositories
   - `data_files/forgejo/ssh/` — SSH host keys (700 perms)

8. **Healthcheck behavior:**
   - **Install mode:** `/api/v1/version` returns `404` — container shows `(health: starting)` indefinitely until setup completes
   - **After install:** `/api/v1/version` returns `200` — container shows `(healthy)`
   - **This is normal** — Forgejo requires browser-based setup on first run

9. **Container start time:**
   - First-ever: ~30 seconds (SQLite init)
   - Restart: ~10 seconds (already initialized)

10. **RAM usage:** ~500 MB – 1 GB

11. **Default branch:** `main` (Forgejo 17 — not `master`)

12. **Forgejo version:** `17.0.1+gitea-1.22.0` — a fork of Gitea 1.22

13. **SSH clone format:** `ssh://git@localhost:2222/<username>/<repo>.git`

14. **HTTP clone format:** `http://localhost:3000/<username>/<repo>.git` (requires password/token)

15. **First SSH connection warning:** `The authenticity of host '[localhost]:2222...'` — type `yes` to accept. The host key is stored in `~/.ssh/known_hosts`.

16. **Forgejo includes Issues** for task management. No sprints/cycles/roadmaps. For those, use Plane (would be a separate isolated stack).

17. **Backup:** Before wiping `data_files/forgejo/`, back up all repos via `git clone` or Forgejo's built-in backup command (CLI).

18. **`FORGEJO_*` env vars:** Applied via Forgejo's `environment-to-ini` at container startup. Changes require container restart (`docker compose restart forgejo`).

19. **The `master` vs `main` error** on push: Forgejo defaults to `main`. If you're pushing to `master`, the push will fail — either use `main` or reconfigure the default branch in Forgejo settings.

20. **`/admin` URL is reserved:** Cannot use `admin` as a username — the URL path `/<username>` would conflict with `/-/admin` (the actual admin panel).

---

## Files and System Changes in Phase 23

**Files created:**

```
~/Projects01/docker-env/forgejo/Dockerfile
~/Projects01/docker-env/data_files/forgejo/            (all Forgejo data)
~/Projects01/docker-env/data_files/forgejo/gitea/      (working dir)
~/Projects01/docker-env/data_files/forgejo/git/        (git repos)
~/Projects01/docker-env/data_files/forgejo/ssh/        (SSH host keys — 700)
~/Projects01/docker-env/logs/forgejo/                  (empty — stdout)
```

**Files modified:**

```
~/Projects01/docker-env/.env                    (3 Forgejo vars + COMPOSE_PROFILES)
~/Projects01/docker-env/.env.example            (Forgejo block)
~/Projects01/docker-env/docker-compose.yml      (forgejo service)
```

**Docker objects created:**

- Image: `dev-env-forgejo:latest` (from `code.forgejo.org/forgejo/forgejo:17`)
- Container: `dev-forgejo`
- No new networks (uses `dev-env_dev-net`)

---

## Rollback Procedure

To remove Forgejo entirely:

```bash
cd ~/Projects01/docker-env
docker compose stop forgejo
docker compose rm -f forgejo
docker rmi dev-env-forgejo:latest
docker rmi code.forgejo.org/forgejo/forgejo:17
rm -rf ~/Projects01/docker-env/forgejo
rm -rf ~/Projects01/docker-env/data_files/forgejo
rm -rf ~/Projects01/docker-env/logs/forgejo
# Remove forgejo service from docker-compose.yml
# Remove forgejo from COMPOSE_PROFILES in .env
# Remove FORGEJO_* variables from .env and .env.example
```

**Warning:** `rm -rf data_files/forgejo` permanently deletes all git repositories and their history.

---

## Phase 23 — Final Summary

**All three new services (Phases 21–23) are now complete:**

| Phase | Service | Status | RAM |
|---|---|---|---|
| 21 | Mailpit | ✅ | ~13 MB |
| 22 | MinIO (Silo fork) | ✅ | ~200–500 MB |
| 23 | **Forgejo** | ✅ | ~500 MB–1 GB |

**Combined resource impact:**
- **~710 MB – 1.5 GB additional RAM** when all three are enabled
- **~500 MB additional disk** (images + data)
- **0 PHP config changes**
- **0 rebuilds**
- All three are profile-gated (opt-in)

**Total environment now has 21 optional services:**
- 18 base services (Phases 0–20)
- 3 new optional services (Phases 21–23)

---
## Summary of Phase 23:

- ✅ 29/29 checks passed (with two documented deviations)
- ⚠️ Deviation 1: Codeberg registry unavailable for latest → switched to code.forgejo.org mirror
- ⚠️ Deviation 2: admin username rejected → used anansaleh
- ✅ Forgejo v17.0.1 (Gitea 1.22.0) running, healthy
- ✅ SQLite database (no extra container)
- ✅ Full Git hosting verified: clone, commit, push via SSH
- ✅ Restart persistence verified
- ✅ Issue tracking works (task management)
- ✅ Profile-gated, zero PHP config changes
- ✅ ~500 MB – 1 GB RAM

**All three new services (Mailpit, MinIO, Forgejo) are now complete.** The environment has 21 optional services total.

---

## Next Phase

**No Phase 24 — Phase 23 is the final implementation phase.**

The environment is now complete with:
- 18 base services running (from Phase 0–20)
- 3 new optional services (Mailpit, MinIO/Silo, Forgejo)
- 24 phase documentation files (`phase_00.md` through `phase_23.md`)
- Supporting docs (`analysis.md`, `phases_implements.md`, `recommendations.md`, `future-improvements.md`, `local-apps-analysis.md`, `new-services-plan.md`)

**Next steps are optional:**
- **Plane** (task management) — deferred; add when needed
- **Other future services** — see `future-improvements.md`

---

**End of phase_23.md**