#!/bin/bash
# ============================================================
# Forgejo Backup Script
# Stops Forgejo, copies data to backup_data, restarts Forgejo
# ============================================================

# Exit immediately if any command fails
set -e

# Configuration
CONTAINER_NAME="dev-forgejo"
SOURCE_DIR="../docker-env/data_files/forgejo"
BACKUP_BASE="../backup_data/forgejo"
TIMESTAMP=$(date +%Y-%m-%d_%H-%M-%S)
TARGET_DIR="$BACKUP_BASE/$TIMESTAMP"

echo "=== Starting Forgejo Backup ==="
echo "Stopping $CONTAINER_NAME..."

# 1. Stop Forgejo (as required by official docs to ensure consistent DB/git state)
# docker compose -f "$HOME/Projects01/docker-env/docker-compose.yml" stop forgejo
docker compose -f "./docker-compose.yml" stop forgejo

# 2. Ensure backup directory exists
mkdir -p "$TARGET_DIR"

echo "Copying data to $TARGET_DIR..."
# 3. Copy the entire forgejo data folder
cp -a "$SOURCE_DIR/." "$TARGET_DIR/"

echo "Restarting $CONTAINER_NAME..."
# 4. Restart Forgejo
# docker compose -f "$HOME/Projects01/docker-env/docker-compose.yml" start forgejo
docker compose -f "./docker-compose.yml" start forgejo

echo "=== Backup Complete ==="
echo "Backup saved to: $TARGET_DIR"
echo "Size of backup:"
du -sh "$TARGET_DIR"
