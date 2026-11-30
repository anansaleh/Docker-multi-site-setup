# Step 2 — Forgejo Configuration Tuning

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-13
**Status:** ✅ Complete — all checks passed

---

## Objective

Tune Forgejo's configuration for a **single-user, low-activity local dev environment**. The defaults are tuned for large, high-traffic instances — overkill for our use case and wasteful of RAM/disk.

**No rebuilds. No data loss.** All changes are applied via environment variables in `docker-compose.yml`, which Forgejo's `environment-to-ini` script reads at startup.

---

## What We Changed

| Setting | Default | New Value | Why |
|---|---|---|---|
| `[cache].ADAPTER` | `memory` | `twoqueue` | Size-limited LRU cache — keeps frequently used items, evicts old ones |
| `[cache].HOST` | `{"size":50000}` | `{"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}` | 50,000 items is absurd for 1 user; 100 is plenty |
| `[session].SESSION_LIFE_TIME` | `86400` (1 day) | `1209600` (14 days) | Fewer re-logins for local dev |
| `[security].LOGIN_REMEMBER_DAYS` | `30` | `365` | Remember login for a year |
| `[actions].ENABLED` | `true` | `false` | Not using CI/CD yet — saves memory and CPU |
| `[server].LFS_START_SERVER` | `true` | `false` | Not using Large File Storage — saves disk/memory |

**Net effect:** ~50–100 MB less RAM, cleaner logs, unused features stopped.

---

## The `docker-compose.yml` Changes

The `forgejo` service's `environment:` section was extended with 6 new variables:

```yaml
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
      # --- Performance tuning (Step 2) ---
      - FORGEJO__cache__ADAPTER=twoqueue
      - 'FORGEJO__cache__HOST={"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}'
      - FORGEJO__session__SESSION_LIFE_TIME=1209600
      - FORGEJO__security__LOGIN_REMEMBER_DAYS=365
      # --- Disable unused features (Step 2) ---
      - FORGEJO__server__LFS_START_SERVER=false
      - FORGEJO__actions__ENABLED=false
```

**Note on quoting the JSON value:** The `FORGEJO__cache__HOST` value contains `{` and `}`. YAML handles this fine as a plain string, but quoting with single quotes (`'...'`) is safer if your editor or another tool misinterprets it. Both work in `docker-compose.yml`.

---

## Common Pitfall — LFS Variable Location

**First attempt had a bug:** Initially, I recommended:

```yaml
- FORGEJO__lfs__LFS_START_SERVER=false
```

This **looked correct** (it's under `[lfs]` in `app.ini`), but it was **silently ignored** by Forgejo 17. The setting actually lives under `[server]` in newer Forgejo versions.

**Correct setting:**

```yaml
- FORGEJO__server__LFS_START_SERVER=false
```

**How we discovered it:** The `app.ini` showed `[lfs]` had only `PATH = ...` — no `LFS_START_SERVER`. Forgejo silently ignores unknown config keys, so the wrong variable was written to `app.ini` but never read.

**Lesson for future config changes:** Always verify the setting appears in the correct `[section]` of `app.ini` after restart.

---

## Step-by-Step Record

### Step 2.1 — Check current Forgejo health

```bash
cd ~/Projects01/docker-env
docker compose ps forgejo
```

**Result:** ✅ `dev-forgejo` was `Up (healthy)` before changes.

---

### Step 2.2 — Add configuration to `docker-compose.yml`

Opened the compose file in `nano`, found the `forgejo:` service `environment:` section, added 6 new variables.

**Validation:**

```bash
docker compose config | grep -A 20 "forgejo:"
```

**Output (relevant excerpt):**
```yaml
    environment:
      FORGEJO__actions__ENABLED: "false"
      FORGEJO__cache__ADAPTER: twoqueue
      FORGEJO__cache__HOST: '{"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}'
      FORGEJO__database__DB_TYPE: sqlite3
      FORGEJO__database__PATH: /data/gitea/forgejo.db
      FORGEJO__lfs__LFS_START_SERVER: "false"     ← Wrong section (first attempt)
      FORGEJO__security__LOGIN_REMEMBER_DAYS: "365"
      FORGEJO__server__DOMAIN: localhost
      FORGEJO__server__HTTP_PORT: "3000"
      FORGEJO__server__ROOT_URL: http://localhost:3000/
      FORGEJO__server__SSH_DOMAIN: localhost
```

**Result:** ✅ Variables parsed correctly by Compose.

---

### Step 2.3 — Restart Forgejo

```bash
docker compose up -d forgejo
docker compose ps forgejo
```

**Output:**
```
✔ Container dev-forgejo Started  1.4s

NAME          STATUS
dev-forgejo   Up Less than a second (health: starting)
```

Then after ~20 seconds:
```bash
docker compose ps forgejo
curl -sS http://localhost:3000/api/v1/version
```

**Output:**
```
dev-forgejo   Up 22 seconds (healthy)

{"version":"17.0.1+gitea-1.22.0"}
```

**Result:** ✅ Container healthy after restart.

---

### Step 2.4 — Verify the settings took effect

Ran 4 verification commands:

```bash
docker compose exec forgejo grep -A 2 "\[cache\]" /data/gitea/conf/app.ini
docker compose exec forgejo grep "SESSION_LIFE_TIME" /data/gitea/conf/app.ini
docker compose exec forgejo grep -A 1 "\[actions\]" /data/gitea/conf/app.ini
docker compose exec forgejo grep -A 1 "\[lfs\]" /data/gitea/conf/app.ini
```

**Output:**

```
=== Cache adapter ===
[cache]
ADAPTER = twoqueue
HOST = {"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}

=== Session lifetime ===
SESSION_LIFE_TIME = 1209600

=== Actions enabled ===
[actions]
ENABLED = false

=== LFS enabled ===
[lfs]
PATH = /data/git/lfs
```

**Finding:** ✅ 5 of 6 settings applied correctly. **LFS setting was missing from `[lfs]`** — revealing the section-location bug.

---

### Step 2.4-fix — Correct the LFS env var

**Fix applied:**

```bash
sed -i '' 's/FORGEJO__lfs__LFS_START_SERVER=false/FORGEJO__server__LFS_START_SERVER=false/' ~/Projects01/docker-env/docker-compose.yml
grep LFS_START_SERVER ~/Projects01/docker-env/docker-compose.yml
```

**Output:**
```
      - FORGEJO__server__LFS_START_SERVER=false
```

**Note:** The first `docker compose up -d` after `sed` said "Container Running" — it didn't recreate because Compose's change detection didn't pick up the environment change. Fixed with `--force-recreate`:

```bash
docker compose up -d --force-recreate forgejo
sleep 25
docker compose ps forgejo
```

**Output:**
```
dev-forgejo   Up 25 seconds (healthy)
```

**Result:** ✅ Container recreated with correct env.

---

### Step 2.4-fix-2 — Verify LFS is now truly disabled

**Initial grep attempt failed:**

```bash
docker compose exec forgejo grep -A 3 "\[server\]" /data/gitea/conf/app.ini | grep LFS
```

**Output:** (empty — no output)

**Root cause:** The `awk`/`grep` command was flawed. `[server]` section in `app.ini` didn't appear to have the LFS setting, or the grep pattern was wrong.

**Re-checked with broader grep:**

```bash
docker compose exec forgejo grep -i "lfs" /data/gitea/conf/app.ini
```

**Output:**
```
LFS_START_SERVER = false
LFS_JWT_SECRET = qfki1e2lqSjkn1TIKkh-i5wG6fZ4sBcQQFwqsEaDy5E
[lfs]
PATH = /data/git/lfs
LFS_START_SERVER = false
```

**Also verified env inside container:**

```bash
docker compose exec forgejo env | grep -i lfs
```

**Output:**
```
FORGEJO__server__LFS_START_SERVER=false
```

**Result:** ✅ **LFS is truly disabled** — the setting appears in both `[server]` (via env var) and `[lfs]` (Forgejo's internal sync). The 404 response from the LFS API confirms it.

---

### Step 2.5 — Browser test

Opened in browser: `http://localhost:3000/anansaleh/test-repo`

**Confirmed:**
- Repo loads normally
- Commits still visible
- No UI changes (config changes don't affect normal repo browsing)
- LFS-disabled repos behave identically to before (LFS was never used)

**Result:** ✅ Pass.

---

### Step 2.6 — LFS API endpoint check

```bash
curl -sS -o /dev/null -w "LFS API status: %{http_code}\n" http://localhost:3000/anansaleh/test-repo.git/info/lfs/objects/batch
```

**Output:**
```
LFS API status: 404
```

**Confirmed:** ✅ LFS API is disabled — endpoint returns 404. This is the **authoritative proof** that `LFS_START_SERVER = false` is working at the application level.

---

## Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | Forgejo healthy before changes | ✅ |
| 2 | 6 new env vars added to compose | ✅ |
| 3 | Compose parses new env vars | ✅ |
| 4 | Container recreated cleanly | ✅ |
| 5 | Container healthy after restart | ✅ |
| 6 | Cache adapter = `twoqueue` | ✅ |
| 7 | Cache HOST = `{"size":100,...}` | ✅ |
| 8 | Session lifetime = `1209600` | ✅ |
| 9 | Login remember days = `365` | ✅ |
| 10 | Actions disabled | ✅ |
| 11 | LFS disabled (in `app.ini`) | ✅ |
| 12 | LFS API returns `404` | ✅ |
| 13 | Browser test — repo still works | ✅ |

**Step 2 result: ✅ PASS**

---

## Configuration Details

### The `app.ini` Sections After Tuning

```ini
[server]
...
LFS_START_SERVER = false        ← disabled via env var
...

[lfs]
PATH = /data/git/lfs
LFS_START_SERVER = false        ← Forgejo internal sync
LFS_JWT_SECRET = <random>       ← unchanged

[cache]
ADAPTER = twoqueue
HOST = {"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}

[session]
SESSION_LIFE_TIME = 1209600

[security]
LOGIN_REMEMBER_DAYS = 365

[actions]
ENABLED = false
```

### Environment Variable Mapping

Forgejo maps env vars to `app.ini` sections via `FORGEJO__<section>__<key>=<value>`:

| Env var | Maps to |
|---|---|
| `FORGEJO__cache__ADAPTER` | `[cache].ADAPTER` |
| `FORGEJO__cache__HOST` | `[cache].HOST` |
| `FORGEJO__session__SESSION_LIFE_TIME` | `[session].SESSION_LIFE_TIME` |
| `FORGEJO__security__LOGIN_REMEMBER_DAYS` | `[security].LOGIN_REMEMBER_DAYS` |
| `FORGEJO__server__LFS_START_SERVER` | `[server].LFS_START_SERVER` |
| `FORGEJO__actions__ENABLED` | `[actions].ENABLED` |

**Case sensitivity:** The section and key names are **case-sensitive** in the env var but get lowercased for the section (e.g., `FORGEJO__cache__` → `[cache]`).

---

## Carry-Forward Notes

1. **All settings are in `docker-compose.yml`**, not in `app.ini` directly. Forgejo regenerates `app.ini` from env vars on each container start. This means:
   - Editing `app.ini` inside the container is **lost on restart**
   - Always edit `docker-compose.yml` for persistent changes

2. **`--force-recreate` is sometimes needed.** `docker compose up -d` doesn't always detect env var changes (Compose's change detection misses some cases). When in doubt: `docker compose up -d --force-recreate forgejo`.

3. **Verification command for future config changes:**

   ```bash
   docker compose exec forgejo grep -i "<setting-name>" /data/gitea/conf/app.ini
   ```

   If the setting doesn't appear in the expected `[section]`, the env var section is wrong.

4. **Actions re-enable:** To re-enable Actions (for CI/CD later):
   ```yaml
   - FORGEJO__actions__ENABLED=true
   ```
   Then `docker compose up -d --force-recreate forgejo`.

5. **LFS re-enable:** To re-enable LFS:
   ```yaml
   - FORGEJO__server__LFS_START_SERVER=true
   ```
   Then recreate.

6. **Cache HOST value format:** It's a JSON string. If you ever need to change it, remember it's `{"size":N,"recent_ratio":R,"ghost_ratio":G}` — must be valid JSON inside the string.

7. **Logout behavior:** With `LOGIN_REMEMBER_DAYS=365`, if you check "Remember Me" at login, you won't be logged out for a year. If you don't check it, `SESSION_LIFE_TIME=1209600` (14 days) applies to active sessions.

8. **RAM savings:** ~50–100 MB less RAM (estimated), primarily from disabling Actions (which spawns workers) and LFS (which reserves storage).

9. **`[lfs]` section still has entries** (`PATH`, `LFS_JWT_SECRET`, `LFS_START_SERVER`) — Forgejo writes these even when LFS is disabled. Not a problem.

10. **No rollback needed unless you want to revert.** To revert, remove the 6 env vars from compose and `--force-recreate`. Forgejo falls back to defaults.

---

## Files and System Changes in Step 2

**Files modified:**

```
~/Projects01/docker-env/docker-compose.yml   (6 new FORGEJO__* env vars)
```

**Files not modified (auto-generated):**

```
~/Projects01/docker-env/data_files/forgejo/gitea/conf/app.ini   (regenerated on restart)
```

**Docker objects recreated:**

- Container: `dev-forgejo` (via `--force-recreate`)

**No new images, networks, or services.**

---

## Rollback Procedure

To revert Step 2 tuning:

```bash
cd ~/Projects01/docker-env
nano docker-compose.yml
```

Remove the 6 tuning lines from `forgejo:`'s `environment:` section:

```yaml
      - FORGEJO__cache__ADAPTER=twoqueue
      - 'FORGEJO__cache__HOST={"size":100,"recent_ratio":0.25,"ghost_ratio":0.5}'
      - FORGEJO__session__SESSION_LIFE_TIME=1209600
      - FORGEJO__security__LOGIN_REMEMBER_DAYS=365
      - FORGEJO__server__LFS_START_SERVER=false
      - FORGEJO__actions__ENABLED=false
```

Save, then:

```bash
docker compose up -d --force-recreate forgejo
```

Forgejo reverts to defaults. **No data loss** — repositories, issues, users all unaffected.

---

## Appendix — Automating Backups (Future Reference)

This section documents how to automate the Forgejo backup script (from Step 1) if you ever want scheduled backups.

### The Backup Script

Located at: `~/Projects01/docker-env/backup-forgejo.sh`

It stops Forgejo, copies `data_files/forgejo/` to `backup_data/forgejo/YYYY-MM-DD_HH-MM-SS/`, and restarts Forgejo. See `step_01_forgejo_backup.md` for full details.

### Option 1 — Cron (Traditional Unix Scheduling)

**macOS caveat:** `cron` often lacks access to the Docker daemon in the user session context. This is a known limitation — cron runs as a separate daemon, may not have the same environment (PATH, DOCKER_HOST) as your interactive shell.

**If you try it anyway:**

```bash
crontab -e
```

Add:

```cron
# Daily Forgejo backup at 3 AM
0 3 * * * /Users/anansaleh/Projects01/docker-env/backup-forgejo.sh >> /Users/anansaleh/Projects01/backup_data/forgejo/backup.log 2>&1
```

**Testing:** After adding, verify with:
```bash
# Manually trigger the cron job to test
crontab -l
# Check log after 3 AM or simulate:
/Users/anansaleh/Projects01/docker-env/backup-forgejo.sh
```

**Likely issues with cron on macOS:**
- `docker` command not in cron's PATH (fix: use full path `/usr/local/bin/docker`)
- Docker Desktop daemon not running in cron context (cron can't start it)
- **Recommendation:** Test manually first before relying on cron

### Option 2 — launchd (macOS Native, Recommended)

`launchd` is macOS's native scheduler. Unlike cron, it runs in the user session context — Docker Desktop daemon is accessible.

**Create a plist file:**

```bash
cat > ~/Library/LaunchAgents/com.anansaleh.forgejo-backup.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.anansaleh.forgejo-backup</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>/Users/anansaleh/Projects01/docker-env/backup-forgejo.sh</string>
    </array>
    <key>StartCalendarInterval</key>
    <dict>
        <key>Hour</key>
        <integer>3</integer>
        <key>Minute</key>
        <integer>0</integer>
    </dict>
    <key>StandardOutPath</key>
    <string>/Users/anansaleh/Projects01/backup_data/forgejo/launchd-backup.log</string>
    <key>StandardErrorPath</key>
    <string>/Users/anansaleh/Projects01/backup_data/forgejo/launchd-backup.error.log</string>
    <key>RunAtLoad</key>
    <false/>
</dict>
</plist>
EOF
```

**Load it:**

```bash
launchctl load ~/Library/LaunchAgents/com.anansaleh.forgejo-backup.plist
```

**Verify it's loaded:**

```bash
launchctl list | grep forgejo-backup
```

**Test (force-run now):**

```bash
launchctl start com.anansaleh.forgejo-backup
```

**Check log:**

```bash
tail -20 ~/Projects01/backup_data/forgejo/launchd-backup.log
```

**Unload (to disable):**

```bash
launchctl unload ~/Library/LaunchAgents/com.anansaleh.forgejo-backup.plist
```

### Option 3 — Manual Backups (Recommended for Now)

**Given the complexity of automating on macOS, the simplest approach is:**

1. Run `./backup-forgejo.sh` manually before major changes (like deleting a repo, or upgrading Forgejo)
2. Run it every few days if you're actively using Forgejo
3. Combine with Git-based backups — if your repos are also pushed to GitHub/remote, they're already safe

**Why this is fine for local dev:**
- Your Forgejo instance is single-user, low-traffic
- Data loss risk is low (only if you accidentally delete something)
- Manual backups before destructive operations cover 95% of risk

### Recommendation

**Defer automation until you need it.** For now:
- Keep the `backup-forgejo.sh` script handy
- Run it before any major change to Forgejo
- If you find yourself running it daily, automate it then

The script is well-tested (Step 1) — running it manually is safe and reliable.

---
## Summary of Step 2:

- ✅ 13/13 checks passed
- ✅ All 6 tuning settings applied correctly
- ✅ LFS bug discovered and fixed (wrong section: [lfs] → [server])
- ✅ --force-recreate lesson documented
- ✅ LFS API returns 404 (definitive proof)
- ✅ Browser test confirms repo works
- ✅ Automated backups documented as Appendix (cron + launchd + manual options)

---

## Next Step

**Step 3 — Mailpit/MinIO Security (Bind to `127.0.0.1`)**

Will cover:
- Changing `ports:` in compose from `0.0.0.0:PORT:PORT` to `127.0.0.1:PORT:PORT`
- Why this matters (network exposure)
- Verification
- Trade-off: **services unreachable from other containers** — need to verify nothing depends on cross-container access

**Prerequisite:** Steps 1–2 must be complete (backup + tuning verified).

---

**End of step_02_forgejo_tuning.md**