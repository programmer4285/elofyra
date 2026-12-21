#!/usr/bin/env bash

#
# Backup the server to Backblaze B2 using restic
#

set -euo pipefail

# Write output to the log file & terminal
exec > >(tee "/var/log/elofyra-backup.log") 2>&1

REPO_DIR="/home/eloquent/elofyra"
MOUNT="/mnt/alexandria"
SERVICES=(jellyfin navidrome filebrowser immich)

ERRORS=()

log() { echo "[$(date -Iseconds)] $*"; }

start_services() {
  log "==> Starting containers"
  for svc in "${SERVICES[@]}"; do
    if (cd "${REPO_DIR}/docker/${svc}" && docker compose up -d); then
      log "    ${svc} up"
    else
      log "    ERROR: ${svc} failed to start"
      ERRORS+=("up: ${svc}")
    fi
  done
}

log "=== elofyra backup starting ==="

# Make sure the script has root privileges, it's needed
# for docker commands & file access.
if [[ ${EUID} -ne 0 ]]; then
  echo "ERROR: must be run as root" >&2
  exit 1
fi

# Make sure the folder is mounted properly, otherwise restic will create
# empty snapshots.
if ! mountpoint -q "${MOUNT}"; then
  log "ERROR: ${MOUNT} is not mounted. Aborting."
  exit 1
fi

# Load env vars required for restic; see .env.example for more info.
if [[ ! -f "${REPO_DIR}/.env" ]]; then
  log "ERROR: ${REPO_DIR}/.env not found. Aborting."
  exit 1
fi

source "${REPO_DIR}/.env"

log "==> Dumping Immich database"

DB_DUMP="${MOUNT}/appdata/immich/immich-database.sql"

# Write to a tmp file first in case it fails, this preserves any
# existing backup.
if docker exec immich_postgres \
  pg_dumpall --clean --if-exists --username=postgres >"${DB_DUMP}.tmp"; then
  mv "${DB_DUMP}.tmp" "${DB_DUMP}"
  log "    wrote ${DB_DUMP}"
else
  rm -f "${DB_DUMP}.tmp"
  log "    ERROR: pg_dumpall failed; falling back to the pgdata files"
  ERRORS+=("pg_dumpall")
fi

# Create a safety net that will bring the services back up
# if the backup fails partway through.
trap start_services EXIT

# Stop all the containers first and then back them up one
# by one. This is a naive approach but its acceptable.

log "==> Stopping containers"

for svc in "${SERVICES[@]}"; do
  if (cd "${REPO_DIR}/docker/${svc}" && docker compose down); then
    log "    ${svc} down"
  else
    log "    ERROR: ${svc} failed to stop"
    ERRORS+=("down: ${svc}")
  fi
done

SOURCES=(appdata media music photos cloud)

for src in "${SOURCES[@]}"; do
  log "==> Backing up ${MOUNT}/${src}"
  if restic backup "${MOUNT}/${src}" --exclude-file "${REPO_DIR}/scripts/restic_exclude"; then
    log "    ${src} ok"
  else
    log "    ERROR: ${src} failed"
    ERRORS+=("backup: ${src}")
  fi
done

start_services

trap - EXIT

log "==> Removing old snapshots"

# Only keep the 3 most recent snapshots.
# https://restic.readthedocs.io/en/stable/060_forget.html
if restic forget --keep-last 3 --prune; then
  log "    remove ok"
else
  log "    ERROR: remove failed"
  ERRORS+=("remove")
fi

echo
if [[ ${#ERRORS[@]} -gt 0 ]]; then
  log "=== FINISHED WITH ERRORS: ${ERRORS[*]} ==="
  exit 1
fi

log "=== Backup complete ==="
