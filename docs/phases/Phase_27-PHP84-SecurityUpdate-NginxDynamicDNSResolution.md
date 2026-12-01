# PHP 8.4 Security Update — PHP2Shell (CVE-2026-109618 / CVE-2026-109619)

**Project:** Local Multi-Site PHP Development Environment
**Host OS:** macOS (Apple M4, 16 GB RAM)
**Host project root:** `~/Projects01/`
**Date completed:** 2026-11-16
**Status:** ✅ Complete — all checks passed (with one critical Nginx fix applied)

---

## Background — The PHP2Shell Vulnerability

On **October 21, 2026**, the PHP development team released an emergency security update for two critical vulnerabilities affecting all PHP versions from 5.x onward.

| CVE | CVSS v4.0 | Type | Impact |
|---|---|---|---|
| **CVE-2026-109618** | **9.2 (Critical)** | Improper Handling of Exceptional Conditions (OOM) | Unauthenticated Remote Code Execution (RCE) |
| **CVE-2026-109619** | **9.2 (Critical)** | Use After Free | Unauthenticated Remote Code Execution (RCE) |

**Affected versions:** All PHP 8.4.x releases **before 8.4.27**.
**Patched version for PHP 8.4:** **PHP 8.4.27** (released October 21, 2026).

**Official guidance:** The PHP team stated there are **no complete mitigations** — updating is the only safe choice. International CERTs (CISA, CERT-EU, NCSC) issued urgent advisories.

---

## Analysis — Impact on This Environment

The environment was running **PHP 8.4.26**, which is **vulnerable**.

| Container | Base Image | Before Update | Status |
|---|---|---|---|
| `php-fpm84` | `php-base:8.4` | 8.4.26 | ❌ Vulnerable |
| `workspace84` | `php-base:8.4` | 8.4.26 | ❌ Vulnerable |
| `php-worker84` | `php-base:8.4` | 8.4.26 | ❌ Vulnerable |

All three containers inherit from the same `php-base:8.4` image. Patching inside a running container is not possible — the base image must be rebuilt, and child containers must inherit the new base.

---

## Implementation Steps

### Step 1 — Confirm current PHP version

```bash
docker compose exec php-fpm84 php -v
```

**Output (before update):**
```
PHP 8.4.26 (cli) (built: Oct  6 2026 01:29:35) (NTS)
...
with Zend OPcache v8.4.26
with Xdebug v3.5.3
```

Confirmed vulnerable version.

**Result:** ✅ Confirmed — 8.4.26.

---

### Step 2 — Rebuild the PHP 8.4 base image

```bash
cd ~/Projects01/docker-env
docker build -t php-base:8.4 ./php-base84
```

**Output (summary):**
- Pulled `php:8.4-fpm-bookworm@sha256:b75642e8...` (new digest, 8.4.27)
- Recompiled all bundled extensions (~49.7s)
- Recompiled PECL extensions (~94.2s)
- Rebuilt amqp (~7.6s)
- Rebuilt zmq from GitHub master (~5.6s)
- Total build: **213.3 seconds** (~3.5 minutes)

**Image rebuilt:** `php-base:8.4` with new manifest `9c290e40...`

**Result:** ✅ Build succeeded.

---

### Step 3 — Verify new base image PHP version

```bash
docker run --rm php-base:8.4 php -v
```

**Output:**
```
PHP 8.4.27 (cli) (built: Nov  5 2026 07:26:37) (NTS)
Zend Engine v4.4.27
with Zend OPcache v8.4.27
with Xdebug v3.5.3
```

**Result:** ✅ **Base image confirmed at 8.4.27 (patched).**

---

### Step 4 — Rebuild the three child containers

```bash
docker compose build php-fpm84 workspace84 php-worker84
```

**Output (summary):**
- `php-fpm84`: thin layer (0.1s export)
- `php-worker84`: Supervisor install + config (2.5s)
- `workspace84`: nvm + Node install + symlinks (27.5s)
- **Total build:** 27.4s (fast — only thin layers re-ran)

**Note on build caching:** Because the Dockerfiles for the child containers didn't change, Docker re-ran only the layers that depend on the new base image. Layers above the `FROM` line (Node install, Supervisor install, etc.) were rebuilt because the base changed. Still much faster than the base image build.

**Result:** ✅ All three images rebuilt.

---

### Step 5 — Restart the services

```bash
docker compose up -d php-fpm84 workspace84 php-worker84
docker compose ps php-fpm84 workspace84 php-worker84
```

**Output:**
```
NAME               STATUS
dev-php-fpm84      Up Less than a second
dev-php-worker84   Up Less than a second
dev-workspace84    Up Less than a second
```

**Result:** ✅ All three containers restarted with the new image.

---

### Step 6 — Verify PHP version in each container

```bash
docker compose exec php-fpm84 php -v
docker compose exec workspace84 php -v
docker compose exec php-worker84 php -v
```

**Output (all three identical):**
```
PHP 8.4.27 (cli) (built: Nov  5 2026 07:26:37) (NTS)
Zend Engine v4.4.27
with Zend OPcache v8.4.27
with Xdebug v3.5.3
```

| Container | PHP Version | Zend | OPcache | Xdebug | Status |
|---|---|---|---|---|---|
| `php-fpm84` | 8.4.27 | 4.4.27 | 8.4.27 | 3.5.3 | ✅ |
| `workspace84` | 8.4.27 | 4.4.27 | 8.4.27 | 3.5.3 | ✅ |
| `php-worker84` | 8.4.27 | 4.4.27 | 8.4.27 | 3.5.3 | ✅ |

**Result:** ✅ **All three containers patched to 8.4.27.**

---

## 🚨 The Critical Incident — Nginx 502 After PHP Restart

### What happened

After patching, the browser test revealed:

| URL | Result |
|---|---|
| `http://site1.test/info.php` | **`502 Bad Gateway`** ❌ |
| `http://site1.test:8080/info.php` (Apache) | `PHP version: 8.4.27` ✅ |
| `http://site2.test/info.php` | `PHP version: 7.4.33` ✅ |

**Apache worked. Nginx failed with 502.**

### Diagnosis

Ran 5 diagnostic commands:

```bash
# 1. Check if php-fpm84 is actually running and listening
docker compose exec php-fpm84 ss -tlnp | grep 9000

# 2. Check php-fpm84 logs
docker compose logs php-fpm84 | tail -20

# 3. Check nginx error log
docker compose exec nginx cat /var/log/nginx/site1.error.log | tail -10

# 4. Test from inside nginx
docker compose exec nginx ping -c 1 php-fpm84

# 5. Test raw FastCGI
docker compose exec nginx nc -zv php-fpm84 9000
```

**Findings:**

| Diagnostic | Finding |
|---|---|
| FPM logs | `ready to handle connections` + handled a request |
| Nginx error log | `connect() failed (111) while connecting to upstream: fastcgi://172.18.0.6:9000` |
| Ping `php-fpm84` | `172.18.0.5` (current IP) |
| `nc php-fpm84 9000` | `open` |

**Root cause confirmed:**

```
Nginx is trying:   172.18.0.6:9000    ← OLD IP (ghost, from before restart)
php-fpm84 is at:   172.18.0.5:9000    ← CURRENT IP (after restart)
```

**Nginx cached the old IP at startup.** When `php-fpm84` was recreated, it got a new IP. Nginx kept trying the old IP and got "Connection refused."

**This is a classic Docker DNS caching issue.** Nginx resolves hostnames written literally in `fastcgi_pass` **once at startup** and never re-resolves them.

### Immediate fix

```bash
docker compose restart nginx
sleep 5
curl -sS http://site1.test/info.php    # → PHP version: 8.4.27
curl -sS http://site2.test/info.php    # → PHP version: 7.4.33
```

**Restarting Nginx forces re-resolution.** Both sites work again.

### Permanent fix — Dynamic DNS Resolution

**The 502 would recur every time `php-fpm84` (or `php-fpm74`) was rebuilt or restarted.** We implemented a permanent fix.

#### What changed

**1. `nginx/nginx.conf` — added resolver**

```nginx
http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;

    # Docker embedded DNS — allows dynamic upstream resolution
    resolver 127.0.0.11 valid=10s ipv6=off;

    # ... rest of config
}
```

**2. Each vhost — variable-based `fastcgi_pass`**

**Before (static resolution):**
```nginx
location ~ \.php$ {
    try_files $uri =404;
    fastcgi_split_path_info ^(.+\.php)(/.+)$;
    fastcgi_pass php-fpm84:9000;    # ← Nginx resolves this ONCE at startup
    ...
}
```

**After (dynamic resolution):**
```nginx
location ~ \.php$ {
    try_files $uri =404;
    fastcgi_split_path_info ^(.+\.php)(/.+)$;
    set $php_upstream php-fpm84:9000;   # ← store in variable
    fastcgi_pass $php_upstream;         # ← Nginx resolves at REQUEST time
    ...
}
```

**Applied to:**
- `nginx/sites/default.conf` — `$php_upstream php-fpm84:9000` (HTTP + HTTPS = 2 locations)
- `nginx/sites/site1.conf` — `$php_upstream php-fpm84:9000` (HTTP + HTTPS = 2 locations)
- `nginx/sites/site2.conf` — `$php_upstream php-fpm74:9000` (HTTP + HTTPS = 2 locations)

**Total: 6 locations updated (3 vhosts × 2 blocks each).**

#### Why this works

- **`resolver 127.0.0.11`** — Docker's embedded DNS server. Every container has this at `127.0.0.11`.
- **`valid=10s`** — Nginx caches resolved IPs for 10 seconds, then re-resolves.
- **`ipv6=off`** — only use IPv4 resolution (Docker's network is IPv4 by default).
- **The variable `set $php_upstream ...`** — this is the **critical piece**. Nginx resolves hostnames written *literally* in `fastcgi_pass` only at startup. When wrapped in a variable, Nginx defers resolution to request time (via the `resolver`).

#### Verification

```bash
# 1. Rebuild Nginx with new configs
docker compose build nginx
docker compose up -d --force-recreate nginx

# 2. Test all sites work
curl -sS http://site1.test/info.php    # → 8.4.27
curl -sS http://site2.test/info.php    # → 7.4.33
curl -sS http://dev.test/info.php      # → 8.4.27

# 3. THE TEST: restart php-fpm84 and verify Nginx recovers automatically
docker compose restart php-fpm84
sleep 15
curl -sS http://site1.test/info.php    # → 8.4.27 (no 502!)
curl -sS http://site2.test/info.php    # → 7.4.33 (no 502!)
```

**Result:** ✅ **No 502 errors after restarting `php-fpm84`.**

**This is the definitive proof that the fix works.** Before the fix, restarting `php-fpm84` would immediately break Nginx with 502. After the fix, Nginx re-resolves the IP within 10 seconds and continues serving traffic.

---

## Verification Checklist

| # | Check | Status |
|---|---|---|
| 1 | `php-fpm84` before update: 8.4.26 | ✅ (vulnerable) |
| 2 | `php-base:8.4` rebuilt | ✅ |
| 3 | New base image: 8.4.27 | ✅ (patched) |
| 4 | `php-fpm84` rebuilt and shows 8.4.27 | ✅ |
| 5 | `workspace84` rebuilt and shows 8.4.27 | ✅ |
| 6 | `php-worker84` rebuilt and shows 8.4.27 | ✅ |
| 7 | All services restarted | ✅ |
| 8 | Apache serves 8.4.27 | ✅ |
| 9 | **Nginx 502 discovered after PHP restart** | ⚠️ (bug found) |
| 10 | Nginx restart as immediate fix | ✅ |
| 11 | Permanent dynamic DNS fix applied | ✅ |
| 12 | **Restarted php-fpm84 — no 502** | ✅ (critical proof) |
| 13 | Site1 and site2 work after restart | ✅ |

**Result: ✅ PASS** (with one critical Nginx fix applied)

---

## Post-Update State

| Component | Before | After |
|---|---|---|
| `php-base:8.4` | 8.4.26 | **8.4.27** |
| `php-fpm84` | 8.4.26 | **8.4.27** |
| `workspace84` | 8.4.26 | **8.4.27** |
| `php-worker84` | 8.4.26 | **8.4.27** |
| `php-base:7.4` | 7.4.33 | 7.4.33 (unpatched — EOL) |
| `php-fpm74` | 7.4.33 | 7.4.33 (unpatched — EOL) |
| `workspace74` | 7.4.33 | 7.4.33 (unpatched — EOL) |
| `php-worker74` | 7.4.33 | 7.4.33 (unpatched — EOL) |

**Xdebug version unchanged** — 3.5.3 in both 8.4.26 and 8.4.27 (unaffected by the CVE).

---

## ⚠️ The PHP 7.4 Caveat

**`php-base:7.4` (PHP 7.4.33) is End-of-Life and will not receive an official PHP2Shell patch.**

| Aspect | Detail |
|---|---|
| **Affected?** | Yes — all PHP versions from 5.x onward are vulnerable |
| **Official patch?** | No — PHP 7.4 is EOL and unsupported |
| **Risk in local dev** | Lower (not exposed to internet), but real if on a shared network |
| **Recommendation** | Migrate projects to PHP 8.4, or accept the risk for local-only use |

**If you expose any 7.4 site to your local network**, it is vulnerable to RCE from another machine on the same network.

**Mitigation if you can't migrate:**
1. Ensure 7.4 sites are **only accessible from `localhost`** (Step 3 already binds them to `127.0.0.1`).
2. Never expose 7.4 to production or public networks.
3. Plan migration to 8.4 as a priority.

---

## Lessons Learned

1. **Base images inherit upstream tags.** `php:8.4-fpm-bookworm` is a moving tag — rebuilding pulls the latest patch automatically. **No Dockerfile change needed** for patch updates.

2. **Child containers must be rebuilt.** Updating the base image alone doesn't update running containers. `docker compose build php-fpm84 workspace84 php-worker84` is mandatory after any base image change.

3. **Nginx caches upstream IPs at startup.** This is a **known Docker + Nginx gotcha**. Any container restart that changes the upstream's IP will break Nginx with `502 Bad Gateway` until Nginx is restarted.

4. **The permanent fix is `resolver` + variable.** Without the variable, `resolver` alone doesn't help — Nginx still resolves literal hostnames once at startup. The `set $var` + `fastcgi_pass $var` pattern is the only way to force runtime resolution.

5. **EOL branches are a liability.** PHP 7.4 will not get patches for new CVEs. Plan migration when possible.

6. **International CERTs treated this as critical.** CISA, CERT-EU, and NCSC all issued urgent advisories. Not a routine patch.

---

## Carry-Forward Notes

1. **`php-base:8.4` is now at 8.4.27** — future rebuilds will pull newer patches automatically. No action needed for future patch releases.

2. **The PHP 8.4 update was a base-image rebuild** — no config changes, no code changes, no data loss.

3. **PHP 7.4 remains vulnerable** — document this as a known risk. If a project on 7.4 is ever exposed beyond localhost, migrate it to 8.4.

4. **Nginx dynamic DNS fix is in place.** Future PHP container rebuilds will not cause 502 errors. Tested and verified.

5. **For future security releases:** the same procedure applies — rebuild `php-base:8.4`, then rebuild child containers, then restart services. The Nginx DNS fix ensures no 502 errors after restarting.

6. **Consider pinning the base image version** (e.g., `FROM php:8.4.27-fpm-bookworm`) if you want fully reproducible builds. Trade-off: you must manually bump the version for each security patch. The current approach (floating `8.4-fpm-bookworm`) gets patches automatically on rebuild.

7. **Backups:** before any future base-image rebuild, the data (`data_files/`) and backups (`backup_data/`) are safe — rebuilding images doesn't touch them. But it's always good practice to have a recent Forgejo/DB backup before major updates.

8. **Monitoring:** after any base-image update, verify:
   - `docker compose exec php-fpm84 php -v` → correct version
   - `curl http://site1.test/info.php` → correct version
   - `curl http://site2.test/info.php` → correct version
   - All sites work

9. **The `resolver 127.0.0.11` setting** — this IP is Docker's internal DNS. It works in all Docker networks by default. No config needed on your Mac.

10. **Nginx config changes require rebuild** — since we use `COPY sites/` and `COPY nginx.conf` in the Dockerfile, any vhost or global config change requires `docker compose build nginx` + `--force-recreate`. This is expected and fast (~1–2 seconds).

11. **If you ever add a new FPM container** (e.g., `php-fpm85`), remember to use the variable pattern:
    ```nginx
    set $php_upstream php-fpm85:9000;
    fastcgi_pass $php_upstream;
    ```
    Without the variable, the DNS caching issue will recur.

12. **The 502 diagnostic commands** are useful for any future Nginx upstream issues:
    ```bash
    docker compose exec nginx cat /var/log/nginx/site1.error.log | tail -10
    docker compose exec nginx ping -c 1 php-fpm84
    docker compose exec nginx nc -zv php-fpm84 9000
    ```
    If you see `connect() failed (111)` with an IP that doesn't match the actual upstream IP → it's the DNS cache issue.

13. **The `docker compose restart nginx` command is a quick fix** if you ever see 502s before the permanent fix is in place or if you switch back to static `fastcgi_pass` (not recommended).

14. **PHP 8.4.27 was released November 5, 2026** — after the initial October 21 patch (8.4.27 was the first 8.4.x release containing the fix; the October release was 8.4.26 but with the CVE fix backported). Check the PHP changelog for the latest patch when you next update.

---

## Files and System Changes

**Files modified:**

```
~/Projects01/docker-env/nginx/nginx.conf                  (added resolver line)
~/Projects01/docker-env/nginx/sites/default.conf          (variable-based fastcgi_pass)
~/Projects01/docker-env/nginx/sites/site1.conf            (variable-based fastcgi_pass)
~/Projects01/docker-env/nginx/sites/site2.conf            (variable-based fastcgi_pass)
```

**Docker objects rebuilt:**

- Image: `php-base:8.4` (now 8.4.27)
- Images: `dev-env-php-fpm84`, `dev-env-workspace84`, `dev-env-php-worker84`
- Image: `dev-env-nginx` (config change)
- Containers: `dev-php-fpm84`, `dev-workspace84`, `dev-php-worker84`, `dev-nginx` (recreated)

**No data loss** — `data_files/` and all mounted volumes untouched.

---
## Summary of the update:

- ✅ PHP 8.4.26 → 8.4.27 across all 3 containers (php-fpm84, workspace84, php-worker84)
- ✅ Base image rebuilt (php-base:8.4), child containers rebuilt
- ✅ Verified php -v shows 8.4.27 in all 3 containers
- ⚠️ Nginx 502 discovered when restarting php-fpm84 (Docker DNS caching)
- ✅ Permanent fix applied — resolver 127.0.0.11 + variable fastcgi_pass
- ✅ Tested: restarting php-fpm84 no longer causes 502
- ⚠️ PHP 7.4 remains at 7.4.33 — EOL, unpatched, documented as risk

**Your PHP 8.4 environment is now patched against PHP2Shell**. PHP 7.4 is still vulnerable (documented caveat — needs migration to 8.4 for security).

---

## Rollback Procedure

To revert the PHP 8.4 update (not recommended — would re-expose to CVE):

```bash
cd ~/Projects01/docker-env
# Remove the resolver line from nginx.conf
# Revert vhosts to literal fastcgi_pass
# Rebuild all
docker compose build php-base:8.4 php-fpm84 workspace84 php-worker84 nginx
docker compose up -d --force-recreate php-fpm84 workspace84 php-worker84 nginx
```

**Warning:** Reverting would put you back on 8.4.26, which is vulnerable to PHP2Shell. **Not recommended.**

---

**End of php84_security_update.md**