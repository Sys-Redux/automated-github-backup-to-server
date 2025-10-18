# make directories (on volume2 for config)
mkdir -p /volume2/docker-github-backup/.ssh
mkdir -p /volume2/docker-github-backup/scripts

# generate SSH key used for git@github.com
ssh-keygen -t ed25519 -C "backup@synology" \
  -f /volume2/docker-github-backup/.ssh/id_ed25519 -N ''

# show public key; add this in GitHub → Settings → SSH and GPG keys
cat /volume2/docker-github-backup/.ssh/id_ed25519.pub
