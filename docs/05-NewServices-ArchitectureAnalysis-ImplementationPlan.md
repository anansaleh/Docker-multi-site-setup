# New Services — Architecture Analysis & Implementation Plan

**Project:** Local Multi-Site PHP Development Environment
**Author:** Senior PHP Developer (in collaboration with Anan Saleh)
**Date:** 2026-11-05
**Status:** Plan approved — ready for implementation (no code written yet)

---

## Overview

Add three new optional services to the existing environment:

1. **Mailpit** — Email testing (SMTP catcher)
2. **MinIO** — S3-compatible object storage
3. **Forgejo** — Local Git hosting + issue tracking

**Plane is deferred** — it's a heavy multi-container application (~4 GB RAM) and will be reconsidered separately if needed.

**All three new services are profile-gated** (`COMPOSE_PROFILES`) — they don't start unless explicitly enabled.

---

## Confirmed Decisions

| Item | Decision |
|---|---|
| **Plane** | ❌ Deferred (not in scope) |
| **Services to add** | Mailpit, MinIO, Forgejo |
| **Gating** | All profile-gated |
| **Forgejo database** | SQLite (no extra container) |
| **Mailpit PHP config** | ❌ No `php.ini` change — per-project `.env` instead |
| **Rebuild required** | ❌ None |

---

## Architecture — Follows Existing Pattern

Each new service follows the same structure as existing services:

```
~/Projects01/docker-env/
├── mailpit/
│   └── Dockerfile
├── minio/
│   └── Dockerfile
├── forgejo/
│   └── Dockerfile
├── data_files/
│   ├── mailpit/          (optional persistence)
│   ├── minio/            (required)
│   └── forgejo/          (required)
├── logs/
│   ├── mailpit/          (optional)
│   ├── minio/            (optional)
│   └── forgejo/          (reserved)
├── .env                  (updated with new variables)
├── .env.example          (updated template)
├── docker-compose.yml    (updated with 3 new services)
└── README.md             (updated with new services section)
```

### Service-by-Service Summary

| Service | Complexity | RAM Impact | Data Persistence | Own DB? |
|---|---|---|---|---|
| **Mailpit** | Very Low | ~10 MB | Optional | No (SQLite) |
| **MinIO** | Low | ~200–500 MB | Required | No (filesystem) |
| **Forgejo** | Low–Medium | ~500 MB – 1 GB | Required | Yes (SQLite) |

**Total additional RAM: ~710 MB – 1.5 GB** (depending on usage).

---

## Port Assignments (Confirmed Free)

| Service | Host Port | Purpose |
|---|---|---|
| **Mailpit** | 8025 | Web UI |
| **Mailpit** | 1025 | SMTP |
| **MinIO** | 9000 | S3 API |
| **MinIO** | 9001 | Console UI |
| **Forgejo** | 3000 | Web UI |
| **Forgejo** | 2222 | SSH (git operations) |

**Note on MinIO ports 9000/9001:**
- The `php-fpm84` and `php-fpm74` containers use port 9000 **internally** (Docker network only — never published to Mac host).
- MinIO publishes 9000 and 9001 to the host.
- **No conflict** — `localhost:9000` reaches MinIO, not PHP-FPM. PHP-FPM's port 9000 only exists inside `dev-net`.

---

## Mailpit — Detailed Analysis

### Purpose

Email testing. Catches all outgoing mail from PHP apps so you can inspect them in a web UI instead of sending real emails.

### Architecture

- Single container from `axllent/mailpit:latest`
- Exposes SMTP (1025) and Web UI (8025)
- SQLite storage for message persistence (optional)

### Integration

- Added to `docker-compose.yml` with `profiles: [mailpit]`
- Data folder: `data_files/mailpit/` (optional — can be ephemeral)
- No config file needed — all via environment variables

### SMTP Configuration Strategy

**We do NOT modify `php.ini`.** Instead, each project configures SMTP in its own `.env`:

- **Laravel:** `MAIL_HOST=mailpit`, `MAIL_PORT=1025` in `.env`
- **Symfony:** `MAILER_DSN=smtp://mailpit:1025` in `.env`
- **WordPress:** SMTP plugin config
- **Plain PHP:** `ini_set('SMTP', 'mailpit'); ini_set('smtp_port', 1025);`

**Why not `php.ini`:**
- Hardcoding `SMTP = mailpit` couples every project to Mailpit
- If a project needs a different SMTP server later, `php.ini` would need to change (requires rebuild)
- Modern frameworks ignore `php.ini` SMTP settings anyway
- Per-project configuration is the standard approach

---

## MinIO — Detailed Analysis

### Purpose

S3-compatible object storage for testing file uploads, downloads, and S3 integration without AWS costs.

### Architecture

- Single container from `minio/minio:latest`
- Exposes S3 API (9000) and Console UI (9001)
- Filesystem backend in `data_files/minio/`

### Integration

- Added to `docker-compose.yml` with `profiles: [minio]`
- Data folder: `data_files/minio/` (required)
- Environment variables for root user/password
- Console for bucket management via web UI

### PHP Integration

In your project's `.env`:
```ini
FILESYSTEM_DISK=s3
AWS_ENDPOINT=http://minio:9000
AWS_ACCESS_KEY_ID=minioadmin
AWS_SECRET_ACCESS_KEY=minioadmin
AWS_BUCKET=test-bucket
```

Uses the standard `aws/aws-sdk-php` SDK — same code as production AWS S3.

---

## Forgejo — Detailed Analysis

### Purpose

Local Git hosting + issue tracking. Lightweight alternative to GitLab (which is too heavy for Mac).

### Architecture

- Single container from `codeberg.org/forgejo/forgejo:latest`
- Uses **SQLite** for its database (no extra DB container needed)
- Exposes web UI (3000) and SSH for git operations (2222)

### Integration

- Added to `docker-compose.yml` with `profiles: [forgejo]`
- Data folder: `data_files/forgejo/` (required)
- Configured via environment variables (no config file)
- First-run setup wizard for admin account

### Why Forgejo (not Gitea, not GitLab)

| Aspect | Gitea | Forgejo | GitLab |
|---|---|---|---|
| **Governance** | Commercial (Gitea Ltd.) | Non-profit (Codeberg e.V.) | Commercial |
| **RAM** | ~1 GB | ~1 GB | **4+ GB** |
| **Startup** | Seconds | Seconds | Minutes |
| **For local use** | Good | ✅ Better (community) | ❌ Too heavy |

**Forgejo recommended** because:
- Non-profit governance, community-driven
- Same lightweight footprint as Gitea
- No practical downside for local use
- Long-term project direction aligns with self-hosting

### Task Management via Forgejo Issues

Forgejo includes an issue tracker (similar to GitHub Issues). This covers basic task management without needing Plane.

**If Plane is later needed** (full agile workflows with sprints/cycles), it can be added as a separate isolated stack.

---

## Implementation Phases

### Phase 21 — Mailpit

**Goal:** Add Mailpit as an email catcher, gated behind `mailpit` profile.

**Steps:**
1. Create `mailpit/` folder with `Dockerfile` (thin layer over official image)
2. Create `data_files/mailpit/` and `logs/mailpit/` folders
3. Add `mailpit` service to `docker-compose.yml` with `profiles: [mailpit]`
4. Add `MAILPIT_UI_PORT` and `MAILPIT_SMTP_PORT` to `.env` and `.env.example`
5. Update `README.md` with Mailpit section
6. Build, start, test
7. Write `phase_21.md`

**Tests:**
- Container starts and healthchecks
- UI loads at `http://localhost:8025`
- Send test email via SMTP (`curl` or `nc`)
- Email appears in Mailpit UI
- Restart test (data persists if mounted)

---

### Phase 22 — MinIO

**Goal:** Add MinIO as S3-compatible object storage, gated behind `minio` profile.

**Steps:**
1. Create `minio/` folder with `Dockerfile`
2. Create `data_files/minio/` and `logs/minio/` folders
3. Add `minio` service to `docker-compose.yml` with `profiles: [minio]`
4. Add `MINIO_*` variables to `.env` and `.env.example`
5. Update `README.md` with MinIO section
6. Build, start, test
7. Write `phase_22.md`

**Tests:**
- Container starts and healthchecks
- Console loads at `http://localhost:9001`
- Login with `minioadmin` / `minioadmin`
- Create a test bucket via UI
- Upload a test file via UI
- Verify file appears in `data_files/minio/`
- Restart test (data persists)

---

### Phase 23 — Forgejo

**Goal:** Add Forgejo as a local Git hosting + issue tracking platform, gated behind `forgejo` profile, using SQLite.

**Steps:**
1. Create `forgejo/` folder with `Dockerfile`
2. Create `data_files/forgejo/` and `logs/forgejo/` folders
3. Add `forgejo` service to `docker-compose.yml` with `profiles: [forgejo]`
4. Add `FORGEJO_*` variables to `.env` and `.env.example`
5. Update `README.md` with Forgejo section
6. Build, start, test
7. Write `phase_23.md`

**Tests:**
- Container starts and healthchecks
- Setup wizard loads at `http://localhost:3000`
- Complete setup (SQLite, admin account)
- Create test repository
- Clone via SSH from Mac (`git clone ssh://git@localhost:2222/forgejo-admin/test-repo.git`)
- Push a commit
- Verify in web UI
- Create a test issue
- Restart test (repos + issues persist)

---

## `.env` Additions (All Three Phases)

```ini
# --- Mailpit (profile: mailpit) ---
MAILPIT_UI_PORT=8025
MAILPIT_SMTP_PORT=1025

# --- MinIO (profile: minio) ---
MINIO_API_PORT=9000
MINIO_CONSOLE_PORT=9001
MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=minioadmin

# --- Forgejo (profile: forgejo) ---
FORGEJO_WEB_PORT=3000
FORGEJO_SSH_PORT=2222
FORGEJO_ADMIN_USER=forgejo-admin
FORGEJO_ADMIN_PASSWORD=forgejo-admin-password
FORGEJO_ADMIN_EMAIL=admin@forgejo.local
```

---

## Profile Activation Examples

In `.env`:

```ini
# Just Mailpit
COMPOSE_PROFILES=mailpit

# All three new services + existing admin tools
COMPOSE_PROFILES=phpmyadmin,pgadmin,mongo-express,adminer,mailpit,minio,forgejo

# Just Forgejo (working on git today)
COMPOSE_PROFILES=forgejo

# Everything disabled (minimal environment)
COMPOSE_PROFILES=
```

Then `docker compose up -d` starts only the enabled profiles.

**Note:** `COMPOSE_PROFILES` is additive. If you enable `forgejo` and later add `mailpit`, run `docker compose up -d` again to start the new one. Previously started containers stay running.

---

## What This Enables

### Email Testing (Mailpit)

- Test password resets, order confirmations, notifications
- No real emails sent
- All messages inspected in a web UI
- No per-project setup (just point SMTP at `mailpit:1025`)

### File Upload Testing (MinIO)

- Full S3 integration testing locally
- Same SDK as production (`aws/aws-sdk-php`)
- No AWS costs
- Full S3 API compatibility

### Git Hosting + Task Tracking (Forgejo)

- Local GitHub-like experience
- Push/pull from your Mac or any container
- Issue tracker for task management
- Lightweight (~1 GB RAM)
- Community-governed (unlike Gitea)

---

## What We Do NOT Do

1. **Don't modify `php.ini`** — SMTP configuration is per-project (Option A)
2. **Don't rebuild PHP base images** — no rebuild needed
3. **Don't add Plane** — deferred (heavy, ~4 GB RAM)
4. **Don't share databases with Forgejo** — SQLite is intentional (simpler, isolated)
5. **Don't use Forgejo's SSH on port 22** — use 2222 to avoid macOS SSH conflict
6. **Don't over-engineer** — three services, profile-gated, minimal footprint

---

## Resources Summary

| Metric | Value |
|---|---|
| **Services added** | 3 (Mailpit, MinIO, Forgejo) |
| **Additional containers** | 3 |
| **Additional RAM** | ~710 MB – 1.5 GB |
| **Additional disk (images)** | ~500 MB |
| **Rebuilds required** | 0 |
| **`php.ini` changes** | 0 |
| **PHP base image rebuilds** | 0 |

---

## After All Three Phases

Your environment will have:

- **18 existing containers** (Nginx, Apache, PHP FPM×2, workspaces×2, workers×2, databases×6, admin tools×4)
- **+3 optional services** (Mailpit, MinIO, Forgejo) — only when enabled via profiles

**Total: up to 21 containers** when everything is enabled.

**Disk space growth:** ~500 MB for images + variable for data (Mailpit small, MinIO grows with uploads, Forgejo grows with repos).

**Resource impact when all enabled:** ~1.5 GB additional RAM. Your 8 GB Docker Desktop allocation should handle this comfortably, especially since you can disable profiles when not needed.

---

## Ready to Proceed

All three phases are:
- ✅ **Independently testable**
- ✅ **Profile-gated** — only run when needed
- ✅ **Follow existing architecture** (folder per service, data folder, healthcheck)
- ✅ **No rebuilds required**
- ✅ **Zero `php.ini` changes**

**Say "start phase 21"** and I'll produce the exact files, commands, and test steps for Mailpit.

Then:
- **"start phase 22"** → MinIO
- **"start phase 23"** → Forgejo

Each phase ends with its own `phase_XX.md` documentation file.

---
## Summary of what's in there:

- Confirmed decisions (Plane deferred, three services, profile-gated, SQLite for Forgejo)
- Architecture pattern (follows existing service structure)
- Port assignments (9000/9001 for MinIO — no conflict with php-fpm internal ports explained)
- Detailed analysis per service (Mailpit, MinIO, Forgejo)
- Three phases (21, 22, 23) with steps, tests, deliverables
- `.env` additions
- Profile activation examples
- What NOT to do
- Resource summary (~710 MB – 1.5 GB additional RAM, no rebuilds)


**This becomes the 7th documentation file:**

- analysis.md
- phases_implements.md
- phase_00.md through phase_20.md
- recommendations.md
- future-improvements.md
- local-apps-analysis.md
- new-services-plan.md `← new`

---

**End of new-services-plan.md**