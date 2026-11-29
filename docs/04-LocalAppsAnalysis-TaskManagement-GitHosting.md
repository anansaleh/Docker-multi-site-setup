# Local Apps Analysis — Task Management & Git Hosting

**Project:** Local Multi-Site PHP Development Environment
**Author:** Senior PHP Developer (in collaboration with Anan Saleh)
**Date:** 2026-10-18
**Context:** Written after all 20 phases were completed. Analysis of adding task management (Jira alternative) and Git hosting (GitLab alternative) services to the environment.

---

## Question 1 — Jira-Like Task Management (Local Only)

**User's question:** "I need a service like Jira to manage my tasks just local. What is your opinion — can I use it locally?"

### Short Answer

**Yes, you can absolutely run task management locally.** The key is choosing a tool lightweight enough to share resources with your existing Docker stack.

### Recommendation: Plane

For a local, self-hosted Jira replacement, **Plane** is the strongest candidate.

**Why Plane fits your setup:**

- **Self-Hosted:** Deployable via Docker Compose, keeping all data on your Mac.
- **Resource-Friendly:** While it recommends 4GB RAM for a comfortable experience, it is significantly lighter than running a full GitLab instance.
- **Feature Set:** Covers the core Jira workflows (issues, sprints, roadmaps) without the enterprise bloat. Designed explicitly as an open-source alternative to Jira and Linear.

**Caveat:** Plane is a complex multi-container application (uses its own Postgres, Redis, RabbitMQ, and MinIO). It's a "heavy" addition compared to your current single-purpose containers.

### Alternative: Gitea's Built-in Issue Tracker

If you're already adding Gitea (see Question 2), you get **Git hosting + issues** in one lightweight package. This is the leaner path — no additional service needed for basic task tracking.

**Trade-off:** Gitea's issue tracker is simpler than Plane (no sprints, no custom workflows). For basic task tracking, it's sufficient. For full agile workflow, use Plane.

---

## Question 2 — Git Hosting (GitLab Alternative, Local Only)

**User's question:** "I need a Git service which integrates like GitLab — can I use it locally?"

### Short Answer

**Yes, but do NOT use GitLab.** GitLab CE is too heavy for a local Mac Docker setup.

### The GitLab Problem

| Concern | Reality |
|---|---|
| **RAM required** | At least 4GB, 8GB recommended |
| **Impact on your Mac** | Your Docker Desktop has 8GB allocated. GitLab would consume the entire budget |
| **Disk footprint** | Massive — several GB, plus growth |
| **Startup time** | Minutes |
| **Overkill** | Full DevOps platform (CI/CD, security scanning, registries) — you would use ~5% of it |

**Verdict:** Running GitLab locally will cripple your Mac's Docker performance and consume resources needed by your PHP services.

### The Better Alternatives: Gitea vs Forgejo

Both are ultra-lightweight (~1GB RAM or less), start in seconds, and provide Git hosting + issues + pull requests + web UI. Both are single-container applications.

**Comparison:**

| Aspect | Gitea | Forgejo |
|---|---|---|
| **Governance** | Backed by Gitea Ltd. (commercial company) | Governed by Codeberg e.V. (non-profit) |
| **Origin** | Original project | Fork of Gitea (late 2022) |
| **Reason for fork** | — | Community concerns about commercial direction |
| **Feature parity** | Nearly identical | Nearly identical |
| **API compatibility** | Standard | Compatible with Gitea |
| **Maturity** | Broadly adopted | Powers Codeberg.org |
| **Actions/CI** | Gitea Actions | Forgejo Actions |
| **Future direction** | Company-driven | Community-driven |

### Recommendation: Forgejo

**For a new, local, long-term self-hosted setup in 2026, Forgejo is the better choice.**

**Why:**

1. **Governance matters for longevity.** You are investing time in a tool. Forgejo's non-profit structure ensures the project cannot be suddenly steered in a commercial direction. The original fork happened precisely because the community felt sidelined.

2. **The "hard fork" is complete.** In early 2024, Forgejo became a hard fork, meaning it is free to fix technical debt and implement features without waiting for Gitea's commercial roadmap. The project is actively maintained.

3. **No practical downside for local use.** It looks the same, works the same, runs in the same container pattern. Day-to-day, you cannot tell them apart.

4. **Community-first philosophy.** Forgejo is explicitly community-run. If self-hosting and open-source governance matter to you, Forgejo is the alignment choice.

**Caveat:** As a hard fork, Gitea and Forgejo databases are no longer guaranteed to be compatible after certain versions. This only matters if you try to switch back and forth after upgrading. For a clean local install, it is irrelevant.

**Bottom line:** For a local setup, **Forgejo is the pragmatic choice.** It costs nothing extra, works identically to Gitea, and has stronger long-term governance.

### Skip GitLab

Running GitLab locally would:
- Consume your entire Docker memory allocation
- Slow down your PHP services
- Waste disk space
- Require significant maintenance

**For local Git hosting, Forgejo (or Gitea) is the standard recommendation.**

---

## Recommended Combined Setup

**Option A — Lean and Simple (Recommended)**

| Service | Purpose | RAM |
|---|---|---|
| **Forgejo** | Git hosting + task management (issues) | ~1 GB |

**One tool, both needs.**

- Git hosting: Forgejo's core feature
- Task management: Forgejo's built-in issue tracker
- No additional service needed for basic task tracking
- Minimal resource impact on your Mac

**Option B — Full-Featured**

| Service | Purpose | RAM |
|---|---|---|
| **Forgejo** | Git hosting | ~1 GB |
| **Plane** | Task management (Jira-like) | ~4 GB |

**Two separate tools, richer features.**

- Git hosting: Forgejo (best-in-class lightweight)
- Task management: Plane (full agile workflow: sprints, cycles, modules)
- Total additional RAM: ~5 GB
- **Requires stopping some existing services** (or having more Docker memory allocated)

**My recommendation: Start with Option A.** Forgejo's issue tracker covers 90% of task management needs. If you find it insufficient, add Plane later.

---

## How These Fit Into the Existing Environment

Both Forgejo and Plane can be added to your `docker-compose.yml` as new services, alongside your existing 18 containers.

### Forgejo (Lean)

```yaml
  forgejo:
    image: codeberg.org/forgejo/forgejo:1.21
    container_name: dev-forgejo
    restart: unless-stopped
    ports:
      - "3000:3000"    # Web UI
      - "2222:22"      # SSH (git)
    volumes:
      - ${PROJECTS_ROOT}/docker-env/data_files/forgejo:/data
    environment:
      - TZ=${TZ}
    networks:
      - dev-net
```

**Access:** `http://localhost:3000`

**First-run:** Complete the setup wizard (admin account, database — use the existing MySQL or its built-in SQLite).

### Plane (Full-Featured, if needed)

Plane is a multi-container application. Deployment requires:
- Plane web + API containers
- Its own Postgres (or use your existing)
- Redis (or use your existing)
- RabbitMQ (must be new — you don't have it)
- MinIO (must be new)

**Estimated additional RAM: ~4 GB.** This is a significant addition.

See Plane's official Docker Compose documentation for setup.

---

## What I'd Advise

### Do this

1. **Add Forgejo** to your compose file (~1 GB RAM impact)
2. **Use Forgejo's issues** for task management initially
3. **Evaluate** after a few weeks — do you need Plane's extra features?
4. **If yes, add Plane later** (only when you actually need it)

### Don't do this

1. **Don't install GitLab** — too heavy for local Mac
2. **Don't install both Forgejo and Plane upfront** — start lean, add complexity only when required
3. **Don't over-engineer** — a simple Git server + issue tracker solves 90% of local dev needs

---

## Summary

| Question | Recommendation | Why |
|---|---|---|
| Jira-like task management? | **Plane** (or Forgejo's issues) | Plane = full features; Forgejo issues = lightweight |
| GitLab-like Git hosting? | **Forgejo** (or Gitea) | Skip GitLab — too heavy for Mac |
| Which to use: Gitea vs Forgejo? | **Forgejo** | Non-profit governance, community-driven, no practical downside |
| Start with? | **Forgejo only** | One tool covers Git + tasks, ~1 GB RAM |
| When to add Plane? | **Only when needed** | 4 GB RAM is a real cost; use Gitea/Forgejo issues first |

---

## Final Word

**You can run both task management and Git hosting entirely locally.** The key is choosing tools that respect your Mac's resources.

**Forgejo is the sweet spot** — it gives you a local GitHub-like experience with minimal footprint, and its issue tracker handles task management without needing an additional service like Plane.

If you later need full agile workflows (sprints, cycles, custom roadmaps), add Plane. But start lean. Most developers never need more than Git + issues.

---

**End of local-apps-analysis.md**