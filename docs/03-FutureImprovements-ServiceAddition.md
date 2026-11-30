# Future Improvements & Service Additions

**Project:** Local Multi-Site PHP Development Environment
**Author:** Senior PHP Developer (in collaboration with Anan Saleh)
**Date:** 2026-10-18
**Context:** Written after all 20 phases were completed.

---

## Overview

The environment you've built is solid, but it's designed as a foundation. The "future improvements" fall into two categories:

1. **Refining what you have** — making it more robust and easier to use daily
2. **Extending it** — adding new services that solve real problems

Below is a breakdown based on what's possible and what would actually be useful for PHP development.

---

## Part 1 — How to Improve the Existing Project

These are foundational upgrades that make the environment more professional and easier to live with daily.

### 1. Add a `Makefile` for Shortcuts

Typing `docker compose exec workspace84 composer install` gets old fast. A simple `Makefile` can turn this into `make composer-install`.

**Example targets:**

```makefile
.PHONY: up down build shell84 shell74 composer npm artisan

up:
	docker compose up -d

down:
	docker compose down

build:
	docker compose build

shell84:
	docker compose exec workspace84 bash

shell74:
	docker compose exec workspace74 bash

composer:
	docker compose exec workspace84 composer $(ARGS)

npm:
	docker compose exec workspace84 npm $(ARGS)

artisan:
	docker compose exec workspace84 php $(SITE)/artisan $(ARGS)
```

**Usage:**
```bash
make up
make shell84
make composer ARGS="install --working-dir=/var/www/html/site1"
make artisan SITE=site1 ARGS="migrate"
```

**Why:** Small change, huge quality-of-life impact. Reduces the friction of daily commands.

---

### 2. Create a `docker-compose.override.yml`

You already have this in your `.gitignore`, but creating a **sample** one is a good idea. This allows you to have machine-specific tweaks without modifying the main `docker-compose.yml` that you might share or commit.

**Common overrides:**

```yaml
# docker-compose.override.yml (example)
services:
  nginx:
    ports:
      - "8000:80"     # Change host port if 80 is taken
      - "8443:443"    # Change HTTPS port
  mysql:
    command: --innodb-buffer-pool-size=512M  # More memory for your Mac
  workspace84:
    environment:
      - XDEBUG_MODE=off  # Disable Xdebug for faster CLI when not debugging
```

**Why:** Machine-specific tweaks without touching shared config. If you ever share this env with a colleague, this prevents "it works on my machine" problems.

---

### 3. Implement Log Rotation

Right now, logs (except PostgreSQL) grow forever. You can add a `max-size` and `max-file` to the logging driver for each service in the compose file.

**Example for the `nginx` service:**

```yaml
  nginx:
    # ...
    logging:
      driver: "json-file"
      options:
        max-size: "10m"
        max-file: "3"
```

**Apply to:** nginx, apache2, php-fpm84/74, workers, mysql, mariadb, mongodb, redis, and all admin tools.

**Why:** Prevents a long-running environment from filling your disk. PostgreSQL already has daily rotation; the others need Docker-level rotation.

**Trade-off:** Logs written to bind mounts (`logs/nginx/`, etc.) are handled by the app, not Docker's logging driver. For those, use `logrotate` on the host or periodic manual truncation.

---

### 4. Formalize Xdebug Testing

As mentioned in the recommendations, set up a dedicated test script or a `README` section that walks through configuring PhpStorm/VS Code path mappings.

**Add a `README` section:**

```markdown
## Xdebug Setup

### PhpStorm
1. Settings → Languages & Frameworks → PHP → Servers
2. Add server: name `dev-env`, host `site1.test`, port 443, HTTPS on
3. Enable "Use path mappings", map `/Users/YOUR_USERNAME/Projects01/sites/site1` → `/var/www/html/site1`
4. Settings → PHP → Debug → DBGp Proxy: IDE key `PHPSTORM`, port 9003
5. Start Listening for PHP Debug Connections
6. Set a breakpoint, then: `curl "http://site1.test/info.php?XDEBUG_SESSION=start"`

### VS Code
1. Install `felixfbecker.php-debug` extension
2. Add `launch.json` with:
   - `port: 9003`
   - `pathMappings`: `{ "/var/www/html/site1": "${workspaceFolder}/sites/site1" }`
3. Start Debug (F5), then trigger the same URL
```

**Why:** Turns Xdebug from "configured but untested" to "verified working." Worth doing **before** you need it.

---

### 5. Add Healthchecks to Workspaces and Workers

Currently, `workspace84`, `workspace74`, `php-worker84`, `php-worker74` have **no healthcheck**. Docker can't tell if they're functional.

**Example for `workspace84`:**

```yaml
  workspace84:
    # ...
    healthcheck:
      test: ["CMD", "php", "-v"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 10s
```

**Example for `php-worker84`:**

```yaml
  php-worker84:
    # ...
    healthcheck:
      test: ["CMD-SHELL", "supervisorctl status placeholder | grep -q RUNNING"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 10s
```

**Why:** `docker compose ps` will show `(healthy)` for all services. Detects broken containers quickly.

---

## Part 2 — Services You Can Add (and Why)

Since you already have the core PHP stack (Nginx, PHP, MySQL, Redis), the next additions should solve specific problems. Here are the most valuable ones for a PHP developer.

### 1. Mailpit (Email Testing)

You don't have a way to test outgoing emails from your applications. **Mailpit** is a lightweight, modern SMTP server with a web UI that catches all emails sent from your PHP apps.

**Why add it:**
- Test password reset flows, notifications, order confirmations
- No need to send real emails during development
- Standard tool for modern PHP development

**How it fits:**

```yaml
  mailpit:
    image: axllent/mailpit:latest
    container_name: dev-mailpit
    restart: unless-stopped
    ports:
      - "1025:1025"   # SMTP
      - "8025:8025"   # Web UI
    environment:
      - TZ=${TZ}
    networks:
      - dev-net
```

**Configure PHP:** Update `php.ini` to point to `mailpit:1025` as SMTP host.

**Web UI:** `http://localhost:8025`

---

### 2. Laravel Horizon (Queue Monitoring)

You have `php-worker` containers running Supervisor, which is great. But if you use Laravel, **Horizon** gives you a beautiful dashboard to monitor queue throughput, job failures, and wait times.

**Why add it:**
- Visual dashboard for queue debugging
- See exactly what's failing, waiting, or processing
- First-party Laravel package — perfect integration

**How it fits:** Replace the generic `php-worker` for Laravel projects with a dedicated `horizon` container:

```yaml
  horizon84:
    build:
      context: ./php-worker84   # or dedicated horizon image
    container_name: dev-horizon84
    restart: unless-stopped
    volumes:
      - ${PROJECTS_ROOT}/sites/site1:/var/www/html/site1
    command: php /var/www/html/site1/artisan horizon
    environment:
      - TZ=${TZ}
    depends_on:
      - redis
    networks:
      - dev-net
```

**Dashboard:** Accessible via Laravel's `/horizon` route (gate-protected).

---

### 3. Laravel Reverb (WebSockets)

If you build real-time features (chat, live notifications, progress bars), you need a WebSocket server. **Laravel Reverb** is the official first-party solution, replacing older tools like Soketi.

**Why add it:**
- Enables real-time communication between PHP backend and JS frontend
- Uses the Pusher protocol — compatible with Laravel Echo
- Designed to run alongside existing stack

**How it fits:**

```yaml
  reverb:
    build:
      context: ./php-worker84   # reuse base with reverb installed
    container_name: dev-reverb
    restart: unless-stopped
    ports:
      - "8080:8080"
    volumes:
      - ${PROJECTS_ROOT}/sites/site1:/var/www/html/site1
    command: php /var/www/html/site1/artisan reverb:start --host=0.0.0.0 --port=8080
    environment:
      - TZ=${TZ}
    depends_on:
      - redis
    networks:
      - dev-net
```

**Configure:** In `.env` of your Laravel project: `REVERB_HOST=reverb`, `REVERB_PORT=8080`.

---

### 4. MinIO (S3-Compatible Object Storage)

Many PHP apps (especially Laravel) use S3 for file storage. **MinIO** gives you a local, S3-compatible API so you can test file uploads/downloads without hitting AWS.

**Why add it:**
- Develop and test file handling logic with the same SDK (`aws/aws-sdk-php`) as production
- No AWS costs during dev
- Full S3 API compatibility

**How it fits:**

```yaml
  minio:
    image: minio/minio:latest
    container_name: dev-minio
    restart: unless-stopped
    ports:
      - "9000:9000"   # S3 API
      - "9001:9001"   # Console UI
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/minio:/data
    environment:
      - MINIO_ROOT_USER=minioadmin
      - MINIO_ROOT_PASSWORD=minioadmin
      - TZ=${TZ}
    command: server /data --console-address ":9001"
    networks:
      - dev-net
```

**Configure Laravel:** `FILESYSTEM_DISK=s3`, `AWS_ENDPOINT=http://minio:9000`, `AWS_ACCESS_KEY_ID=minioadmin`, `AWS_SECRET_ACCESS_KEY=minioadmin`.

**Console:** `http://localhost:9001`

---

### 5. Meilisearch (Search Engine)

If you need fast, typo-tolerant search (like Laravel Scout), **Meilisearch** is a fantastic, lightweight alternative to Elasticsearch.

**Why add it:**
- Easier to set up than Elasticsearch
- Uses less memory (~100 MB vs ~1 GB for Elasticsearch)
- Instant search results
- Clean PHP SDK

**How it fits:**

```yaml
  meilisearch:
    image: getmeili/meilisearch:latest
    container_name: dev-meilisearch
    restart: unless-stopped
    ports:
      - "7700:7700"
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/meilisearch:/meili_data
    environment:
      - MEILI_MASTER_KEY=masterKeyChangeMe
      - MEILI_ENV=development
      - TZ=${TZ}
    networks:
      - dev-net
```

**Configure Laravel Scout:** `SCOUT_DRIVER=meilisearch`, `MEILISEARCH_HOST=http://meilisearch:7700`.

**Dashboard:** `http://localhost:7700`

---

## Part 3 — What I'd Suggest Avoiding (For Now)

Laradock recently added a lot of AI/LLM services (Ollama, Qdrant, etc.). Unless you are specifically building AI features, these will just consume significant CPU/RAM and add complexity to your environment.

**Skip for now:**
- **Ollama / vLLM / LocalAI** — Large language models, 4–8 GB RAM each
- **Qdrant / Weaviate / Chroma** — Vector databases, only needed for AI/RAG projects
- **Kafka / RabbitMQ** — Overkill for most PHP projects; Redis queues work for 99% of cases
- **Elasticsearch** — Meilisearch is lighter and enough for most PHP apps
- **GitLab Runner / Jenkins** — CI/CD belongs elsewhere (GitHub Actions, GitLab CI)
- **Kubernetes** — Not needed for local dev; Docker Compose is sufficient

**Stick to the fundamentals first.**

---

## My Recommendation

### If you want to add ONE service next

**Make it Mailpit.** Email testing is a universal need in web development, and it's a very simple, low-maintenance container to add.

### If you are a Laravel developer

Add **Horizon** and **Reverb** next. They are first-party tools that significantly improve the development experience for queues and real-time features.

### If you build file-upload features

Add **MinIO** next. Testing S3 integration locally without AWS costs is a huge win.

### If you build search features

Add **Meilisearch** next. It's fast, lightweight, and PHP-friendly.

---

## Priority Matrix

| Service | Effort | Value | Priority |
|---|---|---|---|
| **Makefile** | 30 min | High (daily UX) | ⭐⭐⭐⭐⭐ |
| **Mailpit** | 15 min | High (universal need) | ⭐⭐⭐⭐⭐ |
| **Log rotation** | 15 min | Medium (prevents disk issues) | ⭐⭐⭐⭐ |
| **Xdebug verification** | 1 hour | High (before you need it) | ⭐⭐⭐⭐ |
| **docker-compose.override.yml** | 10 min | Medium (portability) | ⭐⭐⭐ |
| **Healthchecks for workers** | 20 min | Low (nice to have) | ⭐⭐ |
| **Horizon** | 1 hour | High (Laravel only) | ⭐⭐⭐⭐ (Laravel) |
| **MinIO** | 1 hour | Medium (only if using S3) | ⭐⭐⭐ |
| **Reverb** | 1 hour | High (real-time apps) | ⭐⭐⭐ (real-time) |
| **Meilisearch** | 1 hour | Medium (search features) | ⭐⭐⭐ (search) |

---

## Suggested Order

**Week 1 (foundation polish):**
1. Add Makefile
2. Add log rotation
3. Verify Xdebug end-to-end
4. `git init` the environment

**Week 2 (first service):**
5. Add Mailpit
6. Configure PHP to use it
7. Test a password-reset flow

**Week 3+ (project-dependent):**
8. Add Horizon (if Laravel)
9. Add MinIO (if S3 uploads)
10. Add Meilisearch (if search)
11. Add Reverb (if real-time features)

---

## How to Add a Service — Generic Workflow

When you decide to add any service:

1. **Create a folder**: `~/Projects01/docker-env/<service>/`
2. **Create a `Dockerfile`** (or use the official image directly in compose)
3. **Create a `data/` folder** in `data_files/` if it needs persistence
4. **Add to `docker-compose.yml`** with:
   - Image or build context
   - Container name
   - Volumes
   - Environment
   - Healthcheck
   - Network `dev-net`
   - Port mappings (if needed)
5. **Update `.env.example`** with new variables
6. **Update `.env`** with actual values
7. **Add to `.gitignore`** if the service writes data
8. **Start it**: `docker compose up -d <service>`
9. **Test it**: `docker compose ps <service>`, then connect and verify
10. **Document it** in a new `phase_XX.md` if you follow the phased approach

---

## Final Word

**You've built a foundation. Now it's about choosing what to add based on what you actually build.**

Don't add services "just because." Add them when a real project needs them. Every service you add is one more thing to maintain, update, and troubleshoot when it breaks.

**The best environment is the one that solves your problems without creating new ones.**

---
## Summary:

- Part 1 — 5 improvements to existing setup (Makefile, override file, log rotation, Xdebug verification, healthchecks)
- Part 2 — 5 services you can add (Mailpit, Horizon, Reverb, MinIO, Meilisearch) with full compose examples
- Part 3 — What NOT to add (AI/LLM, Kafka, Elasticsearch, Kubernetes)
- Priority matrix — cost/value analysis
- Suggested order — week-by-week plan
- Generic workflow — how to add any service

You now have a complete roadmap for evolving this environment over time.
---

**End of future-improvements.md**