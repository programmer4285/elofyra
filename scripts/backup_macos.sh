#!/usr/bin/env bash
set -euo pipefail

MOUNT_POINT="/Volumes/alexandria"
DEST="${MOUNT_POINT}/cloud/macos"
LOG_FILE="${DEST}/backup_macos.log"

EXCLUDES=(
  --exclude ".git/**"
  --exclude ".DS_Store"
  --exclude ".cache/**"
  --exclude "Thumbs.db"
  --exclude "*.tmp"
  --exclude "*.log"

  # dev caches and build output
  --exclude-if-present "CACHEDIR.TAG"
  --exclude "build/**"
  --exclude "dist/**"

  # python
  --exclude "__pycache__/**"
  --exclude "*.pyc"
  --exclude "venv/**"
  --exclude ".venv/**"
  --exclude ".mypy_cache/**"
  --exclude ".pytest_cache/**"
  --exclude ".ruff_cache/**"
  --exclude ".tox/**"
  --exclude ".nox/**"
  --exclude "*.egg-info/**"
  --exclude ".ipynb_checkpoints/**"
  --exclude ".coverage"
  --exclude "htmlcov/**"

  # js/ts
  --exclude "node_modules/**"
  --exclude ".svelte-kit/**"
  --exclude ".vercel/**"
  --exclude ".netlify/**"
  --exclude ".wrangler/**"
  --exclude ".next/**"
  --exclude ".turbo/**"
  --exclude ".eslintcache"
  --exclude "*.tsbuildinfo"
  --exclude ".output/**"
  --exclude ".wxt/**"
  --exclude ".astro/**"

  # go
  --exclude "coverage.out"

  # partial downloads
  --exclude "*.crdownload"
  --exclude "*.part"
  --exclude "*.download/**"

  # editor swap/backup files
  --exclude "*.swp"
  --exclude "*~"
)

# include top level folders to sync here
SOURCES=(
  "Documents"
  "Downloads"
  "Pictures"
  "Music"
  "Calibre Library"
  "dotfiles"
  "videos"
)

if ! mount | grep -qF " on ${MOUNT_POINT} ("; then
  echo "ERROR: ${MOUNT_POINT} is not mounted. Aborting backup." >&2
  exit 1
fi

start_time=$(date +%s)

for dir in "${SOURCES[@]}"; do
  src="${HOME}/${dir}"
  dest="${DEST}/${dir}"
  filters=()

  # add filters for a source folder here to restrict what gets synced
  case "${dir}" in
  Documents)
    # i only want to sync source code & config files
    for code_dir in "projects" "42trees/projects" "codecrafters"; do
      filters+=(
        --filter "- /${code_dir}/**/tmp/**"
        --filter "- /${code_dir}/**.{db,sqlite,sqlite3,db-shm,db-wal}"
        --filter "- /${code_dir}/**.{m4a,mp3,flac,wav,mp4,mov}"
      )
    done
    ;;
  Pictures)
    # only keep the original photo/video files from the Photos library, not its database or thumbnails
    filters=(
      --filter "+ /Photos Library.photoslibrary/originals/**"
      --filter "- /Photos Library.photoslibrary/**"
    )
    ;;
  videos)
    # only sync video files, ignore Davinci Resolve stuff
    filters=(
      --filter "+ /*.mov"
      --filter "+ /drafts/*.mov"
      --filter "- **"
    )
    ;;
  esac

  echo "==> Syncing: ${src}"

  # NOTE: sync mirrors src to dest, it doesn't do versioned backups. this is intentional,
  # this script is just for backing up files in case of system failure
  # --local-no-clone: stream file contents instead of using macOS copyfile, which fails intermittently on the smb share
  rclone sync "${src}" "${dest}" --progress --delete-excluded --local-no-clone "${EXCLUDES[@]}" ${filters[@]+"${filters[@]}"}
done

elapsed=$(($(date +%s) - start_time))
duration="$((elapsed / 3600))h $((elapsed % 3600 / 60))m $((elapsed % 60))s"

echo "last backup was $(date -Iseconds), took ${duration}" >"${LOG_FILE}"
echo ""
echo "Backup complete! (took ${duration})"
