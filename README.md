# 🧭 Synology GitHub Backup (Automated Mirror with Docker)

A simple, reliable way to **mirror all your GitHub repositories** to a **Synology NAS** using Docker.
Built and tested on a **Synology RS4017 (DSM 7.x)** with `SysRedux` as the service user.

This setup uses a lightweight Alpine container to pull and mirror your GitHub repos on a schedule — no permanent containers, no complex dependencies.

---

## ✨ Features

- 🔁 **Automatic daily backups** via Synology Task Scheduler
- 🪞 Full **mirror clones** (branches, tags, wikis, and Git LFS if enabled)
- 🔒 Works with **private repos** and **organizations**
- 🧱 Designed for **DSM 7.x + Docker / Container Manager**
- 📦 No permanent containers — uses `--rm` one-shots
- 🧹 Optional rolling tarball snapshots and log output
- 🧑‍💻 Tested on Synology **RS4017xs+**

---

## 🗂️ Folder Structure

| Path | Purpose |
|------|----------|
| `/volume2/github-backup` | Stores mirrored repositories (`owner/repo.git`) |
| `/volume2/docker-github-backup` | Holds configuration, script, SSH keys, and `.env` |
| `/volume2/docker-github-backup/.ssh` | SSH key used for cloning |
| `/volume2/docker-github-backup/scripts` | Contains `backup_github.sh` |
| `/volume2/docker-github-backup/.env` | Stores GitHub token and settings |

---

## 🔑 Prerequisites

1. **Docker installed** on your Synology (or "Container Manager" on DSM 7.2+)
2. **SSH access** to your NAS for initial setup
3. **GitHub token** (fine-grained or classic) with:
   - `repo` → full read access
   - `read:org` → to access organization repos
4. **User in Docker group**
   Add your Synology user (`SysRedux` or equivalent) to the Docker group:
   ```bash
   sudo synogroup --add docker SysRedux
    ```

# Instructions
### 🪪Step 1. Generate an SSH Key for GitHub
SSH into your NAS and create a keypair:
```
mkdir -p /volume2/docker-github-backup/.ssh
ssh-keygen -t ed25519 -C "backup@synology" -f /volume2/docker-github-backup/.ssh/id_ed25519 -N ''
cat /volume2/docker-github-backup/.ssh/id_ed25519.pub
```
Copy the public key output and add it to GitHub:

**GitHub → Settings → SSH and GPG Keys → New SSH key** \
Title: Synology Backup\
Paste key\
Enable SSO if required by your org
### 🔐Step 2. Create the `.env` File
Create `/volume2/docker-github-backup/.env`:
```
GH_TOKEN=ghp_yourRealTokenHere
GH_OWNERS=your-github-username your-org
ENABLE_LFS=1
SNAPSHOT_ENABLE=1
```
**Notes:** \
You can **generate token** at *GitHub Settings --> Developer Settings \
No quotes, no spaces around `=`. \
`ENABLE_LFS=0` skips large file storage objects. \
`SNAPSHOT_ENABLE=0` disables daily `.tar.gz` snapshots.
### ⚙️Step 3. Add the Backup Script
Save `backup_github.sh` as `/volume2/docker-github-backup/scripts/backup_github.sh` on your NAS/Server. \
Make it executable: \
`chmod +x /volume2/docker-github-backup/scripts/backup_github.sh`
### 🧪Step 4. Test the Backup Manually
Run `docker-run.bash` from SSH. \
After it finishes, check: \
`ls /volume2/github-backup` \
You should see folders for each GitHub owner & repository. \
**Note:** \
You may have permission issues, if so run `docker-prereq.bash`.
### ⏰Step 5. Automate With Synology Task Scheduler
1. **Control Panel → Task Scheduler → Create → User-defined script**
2. **User:** "Your-username"
3. **Schedule:** Daily at 00:00 (Midnight)
4. **Task Settings -> Run Command:** `task-scheduler.bash`
5. Enable **email notifications** or **log output** if desired: \
`/volume2/github-backup/_logs/task.log`
### 🧱Troubleshooting
| Error                                                                   | Likely Cause                              | Fix                                         |
| ----------------------------------------------------------------------- | ----------------------------------------- | ------------------------------------------- |
| `permission denied while trying to connect to the Docker daemon socket` | `SysRedux` not in Docker group            | `sudo synogroup --add docker SysRedux`      |
| `read-only file system`                                                 | `.ssh` mount read-only                    | Remove `:ro` from `.ssh` mount              |
| `No repos found for owner`                                              | Token missing `repo` or `read:org` scopes | Regenerate token with correct scopes        |
| `fatal: Could not read from remote repository`                          | SSH key not authorized                    | Add NAS public key to GitHub and enable SSO |
#### 🧹Optional: Cleanup Old Snapshots
Add a second DSM task to prune snapshots older than 30 days: \
`find /volume2/github-backup/_snapshots -type f -mtime +30 -delete`