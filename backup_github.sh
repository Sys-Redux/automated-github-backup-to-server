#!/usr/bin/env sh
# Mirror all repos for the owners listed in GH_OWNERS to BACKUP_ROOT.
# Designed to run inside the Alpine container in your DSM Task.
# Expects env vars: GH_TOKEN (required), GH_OWNERS (required), ENABLE_LFS (optional: 0/1)

set -eu

# -------- Config (container paths) --------
BACKUP_ROOT="${BACKUP_ROOT:-/backups}"        # mounted from /volume1/github-backups
SNAPSHOT_ENABLE="${SNAPSHOT_ENABLE:-1}"       # 1=create rolling tarball snapshot, 0=skip
LOG_DIR="${BACKUP_ROOT}/_logs"
SNAP_DIR="${BACKUP_ROOT}/_snapshots"

# -------- Required env vars --------
: "${GH_TOKEN:?GH_TOKEN is required (put it in /volume2/docker-github-backup/.env)}"
: "${GH_OWNERS:?GH_OWNERS is required (space-separated usernames/orgs)}"
ENABLE_LFS="${ENABLE_LFS:-0}"

DATE_STAMP="$(date -u +"%Y-%m-%dT%H%M%SZ")"
mkdir -p "${BACKUP_ROOT}" "${LOG_DIR}"

log() { printf '%s %s\n' "${DATE_STAMP}" "$*" | tee -a "${LOG_DIR}/run.log" >&2; }

# -------- SSH known_hosts hardening --------
# Avoid interactive prompt on first contact with github.com
if [ -d /root/.ssh ]; then
  chmod 700 /root/.ssh || true
  : > /root/.ssh/known_hosts
  ssh-keyscan -t rsa,ecdsa,ed25519 github.com 2>/dev/null >> /root/.ssh/known_hosts || true
  chmod 600 /root/.ssh/known_hosts || true
fi

# -------- Helpers --------

# GitHub REST list with pagination.
# Usage: list_repos <owner> <kind:user|org>
list_repos() {
  owner="$1"; kind="$2"; page=1
  while :; do
    if [ "$kind" = "user" ]; then
      url="https://api.github.com/users/${owner}/repos?per_page=100&type=owner&sort=full_name&page=${page}"
    else
      url="https://api.github.com/orgs/${owner}/repos?per_page=100&type=all&sort=full_name&page=${page}"
    fi

    resp="$(curl -fsSL \
      -H "Authorization: Bearer ${GH_TOKEN}" \
      -H "Accept: application/vnd.github+json" \
      "$url")" || break

    # empty page?
    [ "$(echo "$resp" | jq 'length')" -eq 0 ] && break

    # owner  name  ssh_url (skip archived)
    echo "$resp" | jq -r '.[] | select(.archived|not) | [.owner.login, .name, .ssh_url] | @tsv'
    page=$((page+1))
  done
}

# Robust mirror with retries.
mirror_one() {
  owner="$1"; name="$2"; ssh_url="$3"
  dest_dir="${BACKUP_ROOT}/${owner}/${name}.git"
  mkdir -p "$(dirname "$dest_dir")"

  # Retry loop for transient network errors
  attempts=0
  while :; do
    attempts=$((attempts+1))
    if [ -d "$dest_dir" ]; then
      log "Updating: ${owner}/${name}"
      if git -C "$dest_dir" remote update --prune; then break; fi
    else
      log "Cloning:  ${owner}/${name}"
      if git clone --mirror "$ssh_url" "$dest_dir"; then break; fi
    fi
    [ "$attempts" -ge 3 ] && { log "FAILED: ${owner}/${name} after 3 tries"; return 1; }
    log "Retry ${attempts} for ${owner}/${name} in 5s…"; sleep 5
  done

  # Optional: fetch all Git LFS objects
  if [ "${ENABLE_LFS}" = "1" ]; then
    if command -v git >/dev/null 2>&1; then
      ( GIT_DIR="$dest_dir" git lfs fetch --all || true )
    fi
  fi

  # Optional: mirror wiki if it exists
  wiki_url="${ssh_url%.git}.wiki.git"
  wiki_dest="${BACKUP_ROOT}/${owner}/${name}.wiki.git"
  if git ls-remote "$wiki_url" >/dev/null 2>&1; then
    mkdir -p "$(dirname "$wiki_dest")"
    if [ -d "$wiki_dest" ]; then
      git -C "$wiki_dest" remote update --prune || true
    else
      git clone --mirror "$wiki_url" "$wiki_dest" || true
    fi
  fi
}

# -------- Main --------
log "==== GitHub backup start (owners: ${GH_OWNERS}) ===="

for o in $GH_OWNERS; do
  log "Listing repos for ${o}"
  rows="$(list_repos "$o" user || true)"
  [ -z "$rows" ] && rows="$(list_repos "$o" org || true)"

  if [ -z "$rows" ]; then
    log "WARN: No repos found for ${o} (check token scopes, org SSO, or owner name)."
    continue
  fi

  echo "$rows" | while IFS=$'\t' read -r owner name ssh_url; do
    [ -z "$owner" ] && continue
    mirror_one "$owner" "$name" "$ssh_url" || true
  done
done

# Optional rolling snapshot (tar.gz)
if [ "${SNAPSHOT_ENABLE}" = "1" ]; then
  mkdir -p "${SNAP_DIR}"
  tar -C "${BACKUP_ROOT}" -czf "${SNAP_DIR}/github-backup-${DATE_STAMP}.tar.gz" . \
    --exclude="_snapshots" --exclude="_logs" || true
  log "Snapshot written: ${SNAP_DIR}/github-backup-${DATE_STAMP}.tar.gz"
fi

log "==== GitHub backup completed ===="
