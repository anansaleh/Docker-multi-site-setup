# Docker Dev Environment

Local multi-site PHP development environment using Docker Compose.

## Overview

- **Web servers:** Nginx (80/443) + Apache (8080/8443)
- **PHP versions:** 8.4 (Bookworm) and 7.4 (Bullseye)
- **Databases:** MySQL 8.0, MariaDB 11, PostgreSQL 15, MongoDB 8.0.4, CouchDB 3, Redis 7
- **Admin tools:** phpMyAdmin, pgAdmin, mongo-express, Adminer (flag-gated)
- **Workspaces:** CLI with PHP, Composer, Node 24/22/20, Git
- **Workers:** Queue workers via Supervisor
- **Sites:** site1.test, site2.test, dev.test

## Prerequisites

- macOS with Docker Desktop (VirtioFS, 8GB+ allocated)
- `/etc/hosts` entries for `*.test` hostnames
- mkcert certs in `docker-env/ssl_files/`

## First-Time Setup

Copy the template and edit PROJECTS_ROOT:

    cp .env.example .env
    nano .env
    docker compose up -d

## URLs

| Site | Nginx | Apache |
|---|---|---|
| site1.test | http://site1.test | http://site1.test:8080 |
| site2.test | http://site2.test | http://site2.test:8080 |
| dev.test | http://dev.test | http://dev.test:8080 |

All sites also over HTTPS (443 Nginx, 8443 Apache).

## Workspaces

    docker compose exec workspace84 bash
    docker compose exec workspace74 bash

Inside a workspace:

    php -v
    composer -V
    node -v
    nvm ls
    nvm use 22
    git --version

## Databases

| Engine | Host | Port | User | Password |
|---|---|---|---|---|
| MySQL | mysql | 3306 | root | root |
| MariaDB | mariadb | 3306 | root | root |
| PostgreSQL | postgres | 5432 | postgres | postgres |
| MongoDB | mongodb | 27017 | root | root |
| CouchDB | couchdb | 5984 | admin | admin |
| Redis | redis | 6379 | - | root |

## Admin Tools

Enable in `.env` via COMPOSE_PROFILES, then docker compose up -d:

- phpMyAdmin: http://localhost:8081
- pgAdmin: http://localhost:8082
- mongo-express: http://localhost:8083
- Adminer: http://localhost:8084
- CouchDB Fauxton: http://localhost:5984/_utils/

## Common Commands

    docker compose up -d
    docker compose ps
    docker compose logs -f nginx
    docker compose restart nginx
    docker compose down
    docker compose build nginx
    docker compose exec mysql mysql -uroot -proot

## Backup / Restore

Backups land in `~/Projects01/backup_data/<engine>/`.

Backup MySQL:

    docker compose exec mysql bash -c 'mysqldump -uroot -proot --databases mydb > /backup/mydb-$(date +%F).sql'

Restore MySQL:

    docker compose exec mysql bash -c 'mysql -uroot -proot < /backup/mydb-2026-10-18.sql'

## Known Limitations

- **MongoDB may crash on restart** - kernel incompatibility with Docker Desktop.
  Fix: wipe data_files/mongodb8/ and restart MongoDB container.
- **Chrome may warn on HTTPS:8443** - one-time "Proceed anyway" per host:port.
- **Logs grow indefinitely** - manual cleanup for long-running envs.

## Troubleshooting

### MongoDB won't start

    docker compose stop mongodb
    docker compose rm -f mongodb
    rm -rf ~/Projects01/docker-env/data_files/mongodb8
    mkdir -p ~/Projects01/docker-env/data_files/mongodb8
    docker compose up -d mongodb

### Container keeps restarting

    docker compose logs --tail=50 <service-name>

### Port in use

    sudo lsof -iTCP:<port> -sTCP:LISTEN