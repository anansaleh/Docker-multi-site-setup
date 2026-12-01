# Step 3 — Mailpit/MinIO/Forgejo Security (Bind to `127.0.0.1`)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-13
**Status:** ✅ Complete — all checks passed

---

## Objective

Restrict Mailpit, MinIO, and Forgejo to **localhost only** (`127.0.0.1`) so their ports aren't accessible from other machines on your local network. This is the security default for local development.

**No rebuilds. No data loss.** Only port binding changes.

---

## Why This Matters

By default, Docker publishes ports to `0.0.0.0` — meaning **any machine on your local network** can reach them. If you're on a coffee shop Wi-Fi, office network, or any shared network, the services are exposed:

| Service | Port | Exposure Risk |
|---|---|---|
| **Mailpit UI** | 8025 | Anyone can read your test emails (no auth) |
| **Mailpit SMTP** | 1025 | Anyone can send mail through your instance |
| **MinIO S3 API** | 9000 | Anyone with `minioadmin`/`minioadmin` can access files |
| **MinIO Console** | 9001 | Anyone can log in with default creds |
| **Forgejo Web** | 3000 | Anyone can browse/clone your git repos |
| **Forgejo SSH** | 2222 | Anyone with a registered key can push |

**Binding to `127.0.0.1` prevents all external network access** while keeping the services accessible from your Mac.

---

## Design — `.env` Variables for Toggle

Rather than hardcoding `127.0.0.1` in `docker-compose.yml` (which makes it hard to toggle), we added **three `.env` variables**:

```ini
MAILPIT_BIND_ADDRESS=127.0.0.1
MINIO_BIND_ADDRESS=127.0.0.1
FORGEJO_BIND_ADDRESS=127.0.0.1
```

The compose file uses them:

```yaml
ports:
  - "${MAILPIT_BIND_ADDRESS}:${MAILPIT_UI_PORT}:8025"
  - "${MAILPIT_BIND_ADDRESS}:${MAILPIT_SMTP_PORT}:1025"
```

**To switch a service to network-accessible:** change its `*_BIND_ADDRESS` to `0.0.0.0` in `.env`, then `docker compose up -d --force-recreate <service>`.

**To switch back:** change back to `127.0.0.1`, recreate.

**Per-service control** — you can have Mailpit local-only and Forgejo network-accessible simultaneously.

---

## What Changed

### 1. `.env` — three new variables

```ini
# --- Bind addresses (127.0.0.1 = localhost only, 0.0.0.0 = network accessible) ---
# Switch to 0.0.0.0 to allow access from other machines on your network.
MAILPIT_BIND_ADDRESS=127.0.0.1
MINIO_BIND_ADDRESS=127.0.0.1
FORGEJO_BIND_ADDRESS=127.0.0.1
```

### 2. `.env.example` — same variables, documented

```ini
# --- Bind addresses ---
# 127.0.0.1 = accessible only from this Mac (secure, default)
# 0.0.0.0   = accessible from other machines on your network (less secure)
MAILPIT_BIND_ADDRESS=127.0.0.1
MINIO_BIND_ADDRESS=127.0.0.1
FORGEJO_BIND_ADDRESS=127.0.0.1
```

### 3. `docker-compose.yml` — port binding format changed

**Before:**
```yaml
    ports:
      - "${MAILPIT_UI_PORT}:8025"
      - "${MAILPIT_SMTP_PORT}:1025"
```

**After:**
```yaml
    ports:
      - "${MAILPIT_BIND_ADDRESS}:${MAILPIT_UI_PORT}:8025"
      - "${MAILPIT_BIND_ADDRESS}:${MAILPIT_SMTP_PORT}:1025"
```

**Same pattern for MinIO and Forgejo** — 6 ports total.

---

## Compose Format — What `${BIND_ADDRESS}:${PORT}:${CONTAINER_PORT}` Means

Docker's port mapping format is:

```
[HOST_IP:]HOST_PORT:CONTAINER_PORT
```

| Part | Meaning |
|---|---|
| `HOST_IP` (optional) | Which interface to bind the host port to. Default: all interfaces (`0.0.0.0`) |
| `HOST_PORT` | Port on the host |
| `CONTAINER_PORT` | Port inside the container |

**With `127.0.0.1`:** the port is bound only to the loopback interface — only `localhost` traffic reaches it.
**With `0.0.0.0`:** the port is bound to all interfaces — any machine on the network can reach it.

---

## Step-by-Step Record

### Step 3.1 — Port binding audit

```bash
docker compose ps mailpit minio forgejo
```

**Before change:**
```
dev-forgejo   Up ...   0.0.0.0:3000->3000/tcp, 0.0.0.0:2222->22/tcp
dev-mailpit   Up ...   0.0.0.0:1025->1025/tcp, 0.0.0.0:8025->8025/tcp
dev-minio     Up ...   0.0.0.0:9000-9001->9000-9001/tcp
```

**Result:** ✅ All three exposed to network (`0.0.0.0`).

---

### Step 3.2 — Scope confirmed

- **Q1:** Bind all three (Mailpit, MinIO, Forgejo) → ✅ **A**
- **Q2:** Ability to toggle later → ✅ Confirmed

---

### Step 3.3 — `.env` extended

Added three bind address variables with `127.0.0.1` default.

**Result:** ✅ Variables appended.

---

### Step 3.4 — `.env.example` extended

Same variables, with comments explaining toggle.

**Result:** ✅ Template updated.

---

### Step 3.5 — `docker-compose.yml` updated

Used `sed` for surgical port binding replacements:

```bash
sed -i '' 's|"${MAILPIT_UI_PORT}:8025"|"${MAILPIT_BIND_ADDRESS}:${MAILPIT_UI_PORT}:8025"|' docker-compose.yml
sed -i '' 's|"${MAILPIT_SMTP_PORT}:1025"|"${MAILPIT_BIND_ADDRESS}:${MAILPIT_SMTP_PORT}:1025"|' docker-compose.yml
sed -i '' 's|"${MINIO_API_PORT}:9000"|"${MINIO_BIND_ADDRESS}:${MINIO_API_PORT}:9000"|' docker-compose.yml
sed -i '' 's|"${MINIO_CONSOLE_PORT}:9001"|"${MINIO_BIND_ADDRESS}:${MINIO_CONSOLE_PORT}:9001"|' docker-compose.yml
sed -i '' 's|"${FORGEJO_WEB_PORT}:3000"|"${FORGEJO_BIND_ADDRESS}:${FORGEJO_WEB_PORT}:3000"|' docker-compose.yml
sed -i '' 's|"${FORGEJO_SSH_PORT}:22"|"${FORGEJO_BIND_ADDRESS}:${FORGEJO_SSH_PORT}:22"|' docker-compose.yml
```

**Result:** ✅ All 6 port entries updated.

---

### Step 3.6 — Compose config validation

```bash
docker compose config | grep -B 1 -A 2 "host_ip"
```

**Output:** All 6 ports show `host_ip: 127.0.0.1`.

**Result:** ✅ Compose parsed variables correctly.

---

### Step 3.7 — Containers recreated

```bash
docker compose up -d --force-recreate mailpit minio forgejo
docker compose ps mailpit minio forgejo
```

**Output:** All three showed `127.0.0.1:PORT->PORT/tcp`.

**Result:** ✅ New bindings applied.

---

### Step 3.8 — Localhost access verified

```bash
curl -sS -o /dev/null -w "Mailpit: %{http_code}\n" http://127.0.0.1:8025/
curl -sS -o /dev/null -w "MinIO: %{http_code}\n" http://127.0.0.1:9000/minio/health/live
curl -sS -o /dev/null -w "Forgejo: %{http_code}\n" http://127.0.0.1:3000/api/v1/version
```

**Output:** All `200`.

**Result:** ✅ Services work from `127.0.0.1`.

---

### Step 3.9 — LAN access test (first attempt)

**Command failed** with `zsh: no such file or directory: LAN_IP` — the `<LAN_IP>` placeholder wasn't substituted.

**Lesson:** Don't use `<...>` placeholders in shell commands — shell interprets `<` as input redirection.

---

### Step 3.9-fix — LAN test with actual IP

**Two issues discovered during toggling:**
1. The toggle test changed `.env` to `0.0.0.0` and didn't revert
2. The `.env` got corrupted with a stray `≈` character at line 1

**First correct LAN test:**

```bash
# Mac's LAN IP: 192.168.0.121 (Wi-Fi on en1)
curl -sS -o /dev/null -w "Mailpit LAN: %{http_code}\n" --connect-timeout 2 "http://192.168.0.121:8025/"
```

**Result:** `curl: (7) Failed to connect` — REFUSED (correct).

But subsequent tests showed `0.0.0.0` bindings — indicating `.env` had been reverted.

---

### Step 3.10-3.15 — The Toggle Test Saga

**What happened (chronological):**

1. **Step 3.10:** Confirmed `.env` was still `0.0.0.0` (from toggle test) → ran sed to set `127.0.0.1`
2. **Step 3.11:** Recreated containers → showed `127.0.0.1` ✅
3. **Step 3.12:** Full verification → localhost `200`, LAN `REFUSED` ✅
4. **Then user attempted the toggle test again** → changed `.env` to `0.0.0.0`, recreated → containers showed `0.0.0.0` (as expected for toggle)
5. **User changed back to `127.0.0.1`, recreated** → but discovered `.env` was corrupted (`≈` character at line 1)
6. **Step 3.13:** Backed up `.env`, removed `≈` via sed → `.env` parsed cleanly
7. **Step 3.14:** Recreated containers → **still showed `0.0.0.0`** (the `.env` variables were still `0.0.0.0`)
8. **Step 3.15:** `grep BIND_ADDRESS` confirmed `.env` was `0.0.0.0` → ran sed to set `127.0.0.1` → recreated → **final verification passed**

---

### Final Verification (Step 3.15)

```bash
# .env state
FORGEJO_BIND_ADDRESS=127.0.0.1
MAILPIT_BIND_ADDRESS=127.0.0.1
MINIO_BIND_ADDRESS=127.0.0.1

# Container status
dev-forgejo   Up 50s (healthy)   127.0.0.1:3000->3000/tcp, 127.0.0.1:2222->22/tcp
dev-mailpit   Up 50s (healthy)   127.0.0.1:1025->1025/tcp, 127.0.0.1:8025->8025/tcp
dev-minio     Up 50s (healthy)   127.0.0.1:9000-9001->9000-9001/tcp

# Localhost
Mailpit: 200
MinIO: 200
Forgejo: 200

# LAN (should be refused)
Mailpit LAN: REFUSED
MinIO LAN: REFUSED
Forgejo LAN: REFUSED
```

**Result:** ✅ **Definitively verified — all services local-only, LAN refused.**

---

## Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | `.env` has `*_BIND_ADDRESS=127.0.0.1` | ✅ |
| 2 | `.env.example` has same variables | ✅ |
| 3 | `docker-compose.yml` port bindings use `${*_BIND_ADDRESS}` | ✅ |
| 4 | `docker compose config` resolves `host_ip: 127.0.0.1` | ✅ |
| 5 | Containers recreated with new bindings | ✅ |
| 6 | `docker compose ps` shows `127.0.0.1:PORT->PORT/tcp` | ✅ |
| 7 | Localhost access works (`200`) | ✅ |
| 8 | LAN access refused (`curl (7)`) | ✅ |
| 9 | Internal container access preserved | ✅ |
| 10 | `.env` corruption (`≈`) fixed | ✅ |

**Step 3 result: ✅ PASS**

---

## The Toggle — Complete Reference

### Switch from localhost-only to network-accessible

**Step 1 — Edit `.env`:**

```bash
cd ~/Projects01/docker-env

# Change ONE service at a time, or all three
sed -i '' 's/^MAILPIT_BIND_ADDRESS=.*/MAILPIT_BIND_ADDRESS=0.0.0.0/' .env
sed -i '' 's/^MINIO_BIND_ADDRESS=.*/MINIO_BIND_ADDRESS=0.0.0.0/' .env
sed -i '' 's/^FORGEJO_BIND_ADDRESS=.*/FORGEJO_BIND_ADDRESS=0.0.0.0/' .env

# Verify BEFORE recreating
grep BIND_ADDRESS .env
```

**Step 2 — Recreate affected containers:**

```bash
docker compose up -d --force-recreate mailpit minio forgejo
```

**Step 3 — Verify the change took effect:**

```bash
# Wait 15 seconds for healthy
sleep 15

# Check bindings show 0.0.0.0
docker compose ps mailpit minio forgejo

# Test from LAN IP
curl -sS -o /dev/null -w "Mailpit LAN: %{http_code}\n" "http://192.168.0.121:8025/"
# Should return 200 (accessible from network)
```

### Switch back to localhost-only

**Step 1 — Edit `.env`:**

```bash
cd ~/Projects01/docker-env
sed -i '' 's/^MAILPIT_BIND_ADDRESS=.*/MAILPIT_BIND_ADDRESS=127.0.0.1/' .env
sed -i '' 's/^MINIO_BIND_ADDRESS=.*/MINIO_BIND_ADDRESS=127.0.0.1/' .env
sed -i '' 's/^FORGEJO_BIND_ADDRESS=.*/FORGEJO_BIND_ADDRESS=127.0.0.1/' .env
grep BIND_ADDRESS .env
```

**Step 2 — Recreate:**

```bash
docker compose up -d --force-recreate mailpit minio forgejo
```

**Step 3 — Verify:**

```bash
# Bindings show 127.0.0.1
docker compose ps mailpit minio forgejo

# LAN test should be REFUSED
curl -sS -o /dev/null -w "Mailpit LAN: %{http_code}\n" --connect-timeout 2 "http://192.168.0.121:8025/" || echo "REFUSED"
```

---

## Common Pitfalls (Lessons Learned)

### 1. `docker compose up -d` alone does NOT recreate on `.env` changes

**Always use `--force-recreate`.** Compose doesn't always detect environment variable changes reliably.

```bash
# WRONG (may not recreate)
docker compose up -d mailpit

# RIGHT (guaranteed recreate)
docker compose up -d --force-recreate mailpit
```

### 2. `.env` is the source of truth — verify after edits

```bash
# Always check after editing
grep BIND_ADDRESS ~/Projects01/docker-env/.env
```

If the variables are `0.0.0.0`, the recreate will apply `0.0.0.0`, not `127.0.0.1`.

### 3. Verify AFTER recreate — don't assume

```bash
# Not enough:
docker compose up -d --force-recreate mailpit

# Also verify:
docker compose ps mailpit | grep PORT
# Should show 127.0.0.1:PORT->PORT/tcp
```

### 4. Stray characters in `.env` break Compose parsing

**Symptom:**
```
failed to read /Users/anansaleh/Projects01/docker-env/.env: 
line 1: unexpected character "≈" in variable name
```

**Cause:** Accidental `≈` (Option+X on Mac) inserted at line 1. Also `—` em-dashes can cause issues.

**Fix:**
```bash
# Backup first
cp ~/Projects01/docker-env/.env ~/Projects01/docker-env/.env.bak

# Remove leading ≈
sed -i '' '1s/^≈//' ~/Projects01/docker-env/.env

# Verify
head -3 ~/Projects01/docker-env/.env
```

**Prevention:** Check `.env` after any edits:
```bash
head -3 ~/Projects01/docker-env/.env
```

### 5. Verify both sides — localhost AND LAN

**Not enough:**
```bash
# Only tests one side
curl http://127.0.0.1:8025/
```

**Both sides:**
```bash
# Localhost should work
curl http://127.0.0.1:8025/
# LAN should be refused
curl http://192.168.0.121:8025/
```

### 6. Internal container access is unaffected

**Port binding controls host access only.** Container-to-container via `dev-net` still works:

```bash
# From workspace84, reach mailpit on internal network
docker compose exec workspace84 bash -c 'curl http://minio:9000/minio/health/live'
# → 200 (internal access preserved)
```

---

## Carry-Forward Notes

1. **The three bind addresses are in `.env`** — default `127.0.0.1`.

2. **Toggle per-service** — you can have Mailpit local-only and Forgejo network-accessible simultaneously.

3. **`--force-recreate` is mandatory after `.env` changes.**

4. **Always verify after changes:**
   - `grep BIND_ADDRESS .env` → confirms env value
   - `docker compose ps | grep PORT` → confirms binding
   - `curl` localhost AND LAN → confirms behavior

5. **The `.env` corruption incident** — a stray `≈` at line 1 broke parsing. Backup before edits, check `head -3 .env` after.

6. **Internal `dev-net` access preserved** — containers still reach each other via service names.

7. **`0.0.0.0` is unsafe on shared networks** — only use it temporarily for testing from other machines.

8. **Data is never lost** — recreating containers doesn't touch `data_files/`.

9. **Container start time** after recreate: ~15–30 seconds for all three to be healthy.

10. **The `.env.bak` backup** — created during the `≈` fix. Contains the corrupted version. Can delete or keep as reference.

11. **`.env.example` updated** — same variables, documented for new users.

12. **Compose format** — `[HOST_IP:]HOST_PORT:CONTAINER_PORT` — the `HOST_IP` is optional; omitting it means `0.0.0.0`.

13. **Services affected:** Mailpit (2 ports), MinIO (2 ports), Forgejo (2 ports) — 6 ports total.

14. **Other services** (databases, web servers, admin tools) — **not affected**. Their port bindings remain as-is. If you want to secure those too:
    - Databases: MySQL 3306, MariaDB 3307, PostgreSQL 5432, MongoDB 27017, CouchDB 5984, Redis 6379
    - Admin tools: phpMyAdmin 8081, pgAdmin 8082, mongo-express 8083, Adminer 8084
    - Web servers: Nginx 80/443, Apache 8080/8443

    **Future step:** Apply the same pattern to these services for full localhost-only security.

---

## Files and System Changes in Step 3

**Files modified:**

```
~/Projects01/docker-env/.env                    (3 bind address vars + toggle test iterations)
~/Projects01/docker-env/.env.example            (3 bind address vars)
~/Projects01/docker-env/docker-compose.yml      (6 port binding entries changed)
~/Projects01/docker-env/.env.bak                (backup during ≈ fix)
```

**Docker objects recreated:**

- Containers: `dev-mailpit`, `dev-minio`, `dev-forgejo`

**No new images, networks, or volumes.**

---

## Rollback Procedure

To revert Step 3 and restore `0.0.0.0` bindings:

```bash
cd ~/Projects01/docker-env

# Option 1 — via .env
sed -i '' 's/^MAILPIT_BIND_ADDRESS=.*/MAILPIT_BIND_ADDRESS=0.0.0.0/' .env
sed -i '' 's/^MINIO_BIND_ADDRESS=.*/MINIO_BIND_ADDRESS=0.0.0.0/' .env
sed -i '' 's/^FORGEJO_BIND_ADDRESS=.*/FORGEJO_BIND_ADDRESS=0.0.0.0/' .env
docker compose up -d --force-recreate mailpit minio forgejo

# Option 2 — restore .env from backup (but backup has ≈ — not recommended)
```

**No data loss** — only port bindings affected.

---
Summary of Step 3:

- ✅ 10/10 checks passed
- ✅ All three services now bound to 127.0.0.1 (localhost-only)
- ✅ Full verification: localhost works (200), LAN refused (curl 7)
- ✅ Internal dev-net access preserved
- ✅ Two incidents documented: toggle test left .env in wrong state, and .env ≈ corruption
- ✅ Complete toggle procedure documented
- ✅ Lessons learned (6 common pitfalls) documented


---

## Next Step

**Step 4 — Windshift (Task Management)**

Optional new service. A lightweight, single-container alternative to Plane for Jira-like task management.

Will cover:
- Adding `windshift/` folder + Dockerfile
- Compose service on port 3001
- Setup wizard (admin account)
- Create a test project + issue
- Persistence verification

**Note:** Windshift is optional. If you don't need a dedicated task manager, Forgejo Issues already handles basic task tracking.

**Say "start step 4"** if you want to add Windshift, or we can skip it and consider the improvement series complete.

---

**End of step_03_bind_security.md**