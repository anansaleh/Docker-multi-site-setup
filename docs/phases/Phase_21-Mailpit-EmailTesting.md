# Phase 21 — Mailpit (Email Testing)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-05
**Status:** ✅ Complete — all checks passed

---

## Objective

Add **Mailpit** as an optional email testing service. Mailpit is a lightweight SMTP server + web UI that catches all outgoing email from PHP applications so you can inspect them in a browser instead of sending real emails.

**Design principles:**
- **Profile-gated** — only starts when `mailpit` is in `COMPOSE_PROFILES`
- **No `php.ini` changes** — per-project SMTP configuration (Option A from planning)
- **No rebuilds** — no changes to `php-base84` or `php-base74`
- **Minimal footprint** — ~13 MB RAM, ~14 MB image size

---

## Final State After Phase 21

| Component | Details |
|---|---|
| Container name | `dev-mailpit` |
| Image | `dev-env-mailpit:latest` |
| Mailpit version | v1.33.0 |
| Host UI port | 8025 |
| Host SMTP port | 1025 |
| Internal UI port | 8025 |
| Internal SMTP port | 1025 |
| Data folder (host) | `~/Projects01/docker-env/data_files/mailpit/` |
| Logs folder (host) | `~/Projects01/docker-env/logs/mailpit/` (empty — logs to stdout) |
| Data persistence | SQLite at `/data/mailpit.db` |
| Profile | `mailpit` |
| Network | `dev-env_dev-net` |
| Healthcheck | `wget http://localhost:8025/api/v1/info` |
| RAM usage | ~13 MB |

---

## What We Built

```
~/Projects01/docker-env/
├── mailpit/
│   └── Dockerfile
├── data_files/
│   └── mailpit/               (SQLite database lives here)
│       ├── mailpit.db         (messages)
│       ├── mailpit.db-shm     (SQLite shared memory — WAL mode)
│       └── mailpit.db-wal     (SQLite write-ahead log)
├── logs/
│   └── mailpit/               (empty — stdout logging)
├── .env                       (Mailpit variables)
├── .env.example               (template)
├── docker-compose.yml         (mailpit service with profile)
└── README.md                  (updated in later cleanup)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Image | `axllent/mailpit:latest` | Official maintained image, ~14 MB |
| Data persistence | SQLite at `/data/mailpit.db` | Messages survive restarts |
| SMTP port | 1025 (host + container) | Standard Mailpit dev port |
| Web UI port | 8025 (host + container) | Standard Mailpit UI port |
| Profile | `mailpit` | Gated; only starts when enabled |
| Logs | stdout (Docker logs) | Mailpit doesn't write to file by default |
| PHP SMTP config | **None** (per-project) | No `php.ini` changes, no rebuilds |
| Data folder permissions | 777 | Cross-UID write access (standard for dev) |

---

## The `mailpit/Dockerfile`

```dockerfile
# ============================================================
# Mailpit — Email testing SMTP server + Web UI
# Version controlled via MAILPIT_TAG in .env (optional)
# Base image: official Mailpit Docker image
# ============================================================
ARG MAILPIT_TAG=latest
FROM axllent/mailpit:${MAILPIT_TAG}

# Default entrypoint and command inherited from base image.
# Configuration via environment variables in docker-compose.yml.
```

**Why thin:** Mailpit's official image does everything. We just add a layer to control the version via `ARG` (allowing future version pinning through `.env`).

---

## The `docker-compose.yml` — Mailpit Service

```yaml
  mailpit:
    build:
      context: ./mailpit
      args:
        MAILPIT_TAG: ${MAILPIT_VERSION}
    image: dev-env-mailpit
    container_name: dev-mailpit
    restart: unless-stopped
    profiles:
      - mailpit
    ports:
      - "${MAILPIT_UI_PORT}:8025"
      - "${MAILPIT_SMTP_PORT}:1025"
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/mailpit:/data
      - ${PROJECTS_ROOT}/docker-env/logs/mailpit:/var/log/mailpit
    environment:
      - TZ=${TZ}
      - MP_DATA_FILE=/data/mailpit.db
    healthcheck:
      test: ["CMD", "wget", "-q", "--spider", "http://localhost:8025/api/v1/info"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 15s
    networks:
      - dev-net
```

**Key points:**
- **`profiles: [mailpit]`** — only starts when `mailpit` is in `COMPOSE_PROFILES`
- **`MP_DATA_FILE=/data/mailpit.db`** — tells Mailpit to use the mounted path (not default)
- **Healthcheck** — hits `/api/v1/info` which returns JSON if Mailpit is alive

---

## The `.env` Additions

```ini
# --- Mailpit ---
MAILPIT_VERSION=latest
MAILPIT_UI_PORT=8025
MAILPIT_SMTP_PORT=1025
```

**Also updated:** `COMPOSE_PROFILES` to include `mailpit`:

```ini
COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit
```

---

## The `.env.example` Additions

```ini
# --- Mailpit (profile: mailpit) ---
# Enable with COMPOSE_PROFILES=...,mailpit
# UI: http://localhost:8025
# SMTP: mailpit:1025 (from containers) or localhost:1025 (from Mac)
MAILPIT_VERSION=latest
MAILPIT_UI_PORT=8025
MAILPIT_SMTP_PORT=1025
```

---

## Step-by-Step Record

### Step 21.1 — Port check

```bash
sudo lsof -iTCP:8025 -sTCP:LISTEN
sudo lsof -iTCP:1025 -sTCP:LISTEN
```

**Output:** no output from either.

**Result:** ✅ Both ports free.

---

### Step 21.2 — Folders created

```bash
mkdir -p ~/Projects01/docker-env/mailpit
mkdir -p ~/Projects01/docker-env/data_files/mailpit
mkdir -p ~/Projects01/docker-env/logs/mailpit
chmod 777 ~/Projects01/docker-env/data_files/mailpit
chmod 777 ~/Projects01/docker-env/logs/mailpit
```

**Result:** ✅ All 3 folders created. Data and logs folders have 777 permissions.

---

### Step 21.3 — `mailpit/Dockerfile` created

**Result:** ✅ File created (see above).

---

### Step 21.4 — `.env` extended

Added `MAILPIT_VERSION`, `MAILPIT_UI_PORT`, `MAILPIT_SMTP_PORT`.

**Result:** ✅ Variables appended, existing config intact.

---

### Step 21.5 — `.env.example` extended

Added Mailpit block with comments.

**Result:** ✅ Template updated.

---

### Step 21.6 — `docker-compose.yml` updated

Added `mailpit` service at line 440, right after `adminer` service and before `networks:` section.

**Initial confusion:** First check with `docker compose config --services | grep -c mailpit` returned `0` — appeared that the service was missing. But a direct `grep -n "mailpit" docker-compose.yml` confirmed the service block existed at line 440.

**Explanation:** `docker compose config --services` hides profile-gated services when the profile isn't active. Since `COMPOSE_PROFILES` didn't include `mailpit` yet at that point, the service was hidden from the output. This is correct behavior.

**Result:** ✅ Service correctly added to compose file.

---

### Step 21.7 — Profile enabled

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit/' ~/Projects01/docker-env/.env
```

**Output:** `COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit`

**Result:** ✅ Profile enabled.

---

### Step 21.8 — Compose sees mailpit

```bash
docker compose config --services | grep mailpit
```

**Output:** `mailpit`

**Result:** ✅ Pass — mailpit now visible to Compose.

---

### Step 21.9 — Build and start

```bash
docker compose build mailpit
docker compose up -d mailpit
docker compose ps mailpit
```

**Output:**
```
[+] Building 2.7s (8/8) FINISHED
✔ Image dev-env-mailpit Built  4.3s
✔ Container dev-mailpit Started

NAME          STATUS                                     PORTS
dev-mailpit   Up Less than a second (health: starting)   0.0.0.0:1025->1025/tcp, 0.0.0.0:8025->8025/tcp
```

**Result:** ✅ Image built in ~4s (base image ~14 MB). Container started. Ports 1025, 8025 mapped.

---

### Step 21.10 — Container healthy

```bash
docker compose ps mailpit
```

**Output:**
```
NAME          STATUS                    PORTS
dev-mailpit   Up 37 seconds (healthy)   0.0.0.0:1025->1025/tcp, 0.0.0.0:8025->8025/tcp
```

**Result:** ✅ Pass — healthy within 15 seconds.

---

### Step 21.11 — API verified

```bash
curl -sS http://localhost:8025/api/v1/info
```

**Output:**
```json
{
  "Version": "v1.33.0",
  "LatestVersion": "v1.33.0",
  "Database": "/data/mailpit.db",
  "DatabaseSize": 94208,
  "Messages": 0,
  "Unread": 0,
  "RuntimeStats": {
    "Uptime": 81,
    "Memory": 13588744,
    "SMTPAccepted": 0,
    ...
  }
}
```

```bash
curl -sS -o /dev/null -w "%{http_code}\n" http://localhost:8025/
```
**Output:** `200`

```bash
curl -sS http://localhost:8025/api/v1/messages
```
**Output:** `{"total":0,"unread":0,"count":0,...}`

**Confirmed:**
- Mailpit v1.33.0 running
- SQLite database at `/data/mailpit.db` (mounted correctly)
- ~13 MB RAM usage
- Empty inbox

**Result:** ✅ Pass.

---

### Step 21.12 — SMTP test from workspace

**Prerequisite:** `workspace84` was not running (stopped since last week). Started it:

```bash
docker compose up -d workspace84
```

Then sent a test email:

```bash
docker compose exec workspace84 python3 -c "
import smtplib
from email.message import EmailMessage
msg = EmailMessage()
msg['Subject'] = 'Test from workspace84'
msg['From'] = 'sender@example.com'
msg['To'] = 'recipient@example.com'
msg.set_content('Hello from the workspace — this is a Phase 21 test.')
with smtplib.SMTP('mailpit', 1025) as s:
    s.send_message(msg)
print('Email sent successfully')
"
```

**Output:** `Email sent successfully`

**Result:** ✅ Pass. Workspace resolved `mailpit` DNS, connected to SMTP port 1025, sent successfully.

---

### Step 21.13 — Email arrived

```bash
curl -sS "http://localhost:8025/api/v1/messages"
```

**Output:**
```json
{
  "total": 1,
  "unread": 1,
  "count": 1,
  "messages": [{
    "ID": "0XkbeLBnMsO28DyN7VfyAb",
    "MessageID": "3I5K8DYy6TFmjvQQmROlYr@mailpit",
    "Read": false,
    "From": {"Address": "sender@example.com"},
    "To": [{"Address": "recipient@example.com"}],
    "Subject": "Test from workspace84",
    "Created": "2026-11-05T12:58:40.185Z",
    "Size": 515,
    "Snippet": "Hello from the workspace — this is a Phase 21 test."
  }]
}
```

**Result:** ✅ Pass. All fields correct.

---

### Step 21.14 — Browser UI verified

Opened in browser: `http://localhost:8025`

**Confirmed:**
- Mailpit UI loads
- Test message appears in inbox
- Click on message → body visible
- Subject, from, to all correct
- UI responds correctly

**Result:** ✅ Pass.

**Note:** Clicking the message marked it as `Read: true` in Mailpit's database.

---

### Step 21.15 — Restart persistence test

```bash
docker compose restart mailpit
```

Wait ~10 seconds, then:

```bash
docker compose ps mailpit
curl -sS "http://localhost:8025/api/v1/messages"
```

**Output:**
- Container: `Up 8 seconds (healthy)`
- Message still present: `total: 1`, same `ID`, same `Subject`
- `Read: true` (state preserved from browser click)

**Result:** ✅ Pass — persistence works. SQLite database survived restart.

**Note on Read status:** The message showed `Read: false` before opening in browser, then `Read: true` after. This is correct — Mailpit persists the read state.

---

### Step 21.16 — Data files on host

```bash
ls -la ~/Projects01/docker-env/data_files/mailpit/
```

**Output:**
```
mailpit.db          94208 bytes   (SQLite database)
mailpit.db-shm      32768 bytes   (SQLite shared memory — WAL mode)
mailpit.db-wal          0 bytes   (Write-ahead log)
```

**Result:** ✅ Pass. SQLite files present and accessible on host.

**Explanation of SQLite files:**
- `mailpit.db` — main database (schema + messages)
- `mailpit.db-shm` — shared memory file for WAL mode (normal for SQLite)
- `mailpit.db-wal` — write-ahead log (empty because writes were committed)

---

### Step 21.17 — Cleanup

```bash
curl -sS -X DELETE "http://localhost:8025/api/v1/messages"
```

**Output:** `ok`

```bash
curl -sS "http://localhost:8025/api/v1/messages"
```

**Output:** `{"total":0,"unread":0,"count":0,...}`

**Result:** ✅ Pass. Inbox empty, ready for real project emails.

---

## Phase 21 Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Ports 8025/1025 free | ✅ |
| 2 | Folders created + 777 permissions | ✅ |
| 3 | `mailpit/Dockerfile` created | ✅ |
| 4 | `.env` extended | ✅ |
| 5 | `.env.example` extended | ✅ |
| 6 | `docker-compose.yml` updated | ✅ |
| 7 | Profile enabled | ✅ |
| 8 | Compose sees mailpit | ✅ |
| 9 | Image built (~4s) | ✅ |
| 10 | Container started | ✅ |
| 11 | Container healthy (~37s) | ✅ |
| 12 | Health endpoint responds | ✅ |
| 13 | UI loads (HTTP 200) | ✅ |
| 14 | SQLite database at correct path | ✅ |
| 15 | Email sent from workspace via SMTP | ✅ |
| 16 | Email received in Mailpit | ✅ |
| 17 | Browser UI shows message | ✅ |
| 18 | Restart persistence verified | ✅ |
| 19 | SQLite files on host | ✅ |
| 20 | Cleanup complete | ✅ |

**Phase 21 result: ✅ PASS**

---

## How to Use Mailpit

### From Laravel

In your project's `.env`:
```ini
MAIL_MAILER=smtp
MAIL_HOST=mailpit
MAIL_PORT=1025
MAIL_USERNAME=
MAIL_PASSWORD=
MAIL_ENCRYPTION=null
MAIL_FROM_ADDRESS="hello@example.com"
MAIL_FROM_NAME="${APP_NAME}"
```

Test:
```bash
docker compose exec workspace84 php /var/www/html/site1/artisan tinker
# >>> Mail::raw('Test', fn($m) => $m->to('test@example.com')->subject('Test'));
```

### From Symfony

In your project's `.env`:
```ini
MAILER_DSN=smtp://mailpit:1025
```

### From WordPress

Install an SMTP plugin (e.g., WP Mail SMTP). Configure:
- Host: `mailpit`
- Port: `1025`
- Encryption: None
- Auth: Off

### From plain PHP (CLI, no framework)

```bash
docker compose exec workspace84 php -r "
ini_set('SMTP', 'mailpit');
ini_set('smtp_port', 1025);
mail('test@example.com', 'Subject', 'Body');
echo 'Sent';
"
```

### From any container using `nc`

```bash
printf "EHLO test\r\nMAIL FROM:<sender@test.com>\r\nRCPT TO:<recipient@test.com>\r\nDATA\r\nSubject: Test\r\n\r\nHello\r\n.\r\nQUIT\r\n" | nc mailpit 1025
```

### From your Mac (host)

Mailpit's SMTP is also accessible at `localhost:1025` (from the host). So GUI mail clients (Thunderbird, etc.) can connect to `localhost:1025` with no auth.

---

## Enabling / Disabling Mailpit

### Enable

```bash
cd ~/Projects01/docker-env
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit/' .env
docker compose up -d
```

### Disable

```bash
sed -i '' 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer/' .env
docker compose down
docker compose up -d
```

Or stop only mailpit:
```bash
docker compose stop mailpit
```

---

## Carry-Forward Notes for Future Phases

1. **Mailpit is profile-gated.** Not started by default unless `mailpit` is in `COMPOSE_PROFILES`.

2. **No `php.ini` change needed.** Each project configures SMTP in its own `.env` or code.

3. **Data persists** via SQLite at `data_files/mailpit/mailpit.db`. No data loss on container restart.

4. **Healthcheck works** — `/api/v1/info` returns JSON.

5. **Ports:**
   - `8025` — Web UI (from host)
   - `1025` — SMTP (from host and containers)

6. **From containers:** `mailpit:1025`
7. **From host:** `localhost:1025`

8. **RAM usage:** ~13 MB — very lightweight.

9. **API endpoints:**
   - `/api/v1/info` — health/info
   - `/api/v1/messages` — list messages
   - `/api/v1/messages` (DELETE) — clear inbox
   - `/api/v1/message/{ID}` — get single message

10. **Browser UI:** `http://localhost:8025` — inbox, search, filter, export, delete.

11. **SQLite files:**
    - `mailpit.db` — main database
    - `mailpit.db-shm`, `mailpit.db-wal` — WAL mode companions
    - Permissions 777 (dev convenience)

12. **No `php.ini` rebuild required.** This is intentional — projects configure SMTP independently.

13. **Test message cleanup:** `curl -X DELETE http://localhost:8025/api/v1/messages` clears all messages.

14. **Bulk operations:** Mailpit API supports bulk delete, tag, and search.

15. **What was NOT changed:**
    - `php.ini` in `php-base84` / `php-base74`
    - Any existing service
    - Any existing `php.ini` setting

---

## Files and System Changes in Phase 21

**Files created:**

```
~/Projects01/docker-env/mailpit/Dockerfile
~/Projects01/docker-env/data_files/mailpit/          (SQLite files created by Mailpit)
~/Projects01/docker-env/logs/mailpit/                (empty)
```

**Files modified:**

```
~/Projects01/docker-env/.env             (3 Mailpit vars + COMPOSE_PROFILES update)
~/Projects01/docker-env/.env.example     (Mailpit block added)
~/Projects01/docker-env/docker-compose.yml (mailpit service added at line 440)
```

**Docker objects created:**

- Image: `dev-env-mailpit:latest` (~14 MB)
- Container: `dev-mailpit`
- No new networks (uses `dev-env_dev-net`)

---

## Rollback Procedure

To remove Mailpit entirely:

```bash
cd ~/Projects01/docker-env
docker compose stop mailpit
docker compose rm -f mailpit
docker rmi dev-env-mailpit:latest
rm -rf ~/Projects01/docker-env/mailpit
rm -rf ~/Projects01/docker-env/data_files/mailpit
rm -rf ~/Projects01/docker-env/logs/mailpit
# Remove mailpit service from docker-compose.yml
# Remove mailpit from COMPOSE_PROFILES in .env
# Remove Mailpit variables from .env and .env.example
```

No data loss concern — Mailpit is dev-only.

---
## Summary of Phase 21:
- ✅ 20/20 checks passed
- ✅ Mailpit v1.33.0 running, healthy
- ✅ Profile-gated (only starts when mailpit in COMPOSE_PROFILES)
- ✅ Zero php.ini changes, zero rebuilds
- ✅ SQLite persistence across restart verified
- ✅ SMTP test from workspace → email arrived → browser UI shows it
- ✅ ~13 MB RAM, ~14 MB disk
- ✅ Data at data_files/mailpit/ on host

---

## Next Phase

**Phase 22 — MinIO (S3 Object Storage)**

Goal: Add MinIO as an optional S3-compatible object storage service, gated behind `minio` profile.

**What Phase 22 will cover:**
- Create `minio/` folder with Dockerfile
- Add MinIO service to `docker-compose.yml`
- Data folder: `data_files/minio/`
- Ports: 9000 (S3 API), 9001 (Console)
- RAM: ~200–500 MB
- Verification: bucket creation, file upload, persistence across restart

**No PHP config changes** — projects set `AWS_ENDPOINT=http://minio:9000` in their `.env`.

Phase 22 begins once this document is saved and confirmed.

---

**End of phase_21.md**