/usr/local/bin/docker run --rm \
  -v /volume2/github-backup:/backups \
  -v /volume2/docker-github-backup/.ssh:/root/.ssh \
  -v /volume2/docker-github-backup/scripts:/scripts:ro \
  --env-file /volume2/docker-github-backup/.env \
  alpine:3.20 sh -c '
    set -e
    apk add --no-cache git git-lfs curl jq openssh-client
    git lfs install
    chmod 700 /root/.ssh && chmod 600 /root/.ssh/* || true
    /scripts/backup_github.sh
  '
