# Vaultwarden Backup Tools

Automated and interactive backup scripts for [Vaultwarden](https://github.com/dani-garcia/vaultwarden) — a self-hosted Bitwarden-compatible password manager.

These scripts help you easily **create**, **manage**, and **restore** backups of your Vaultwarden instance, including database and data directory.

---

## 🧰 Scripts

### `vaultwarden_backup_and_restore.sh`
A powerful interactive helper for **manual backups** and **restores**.

**Features:**
- Create compressed backups (gzip or pigz)
- Restore from a selected backup folder
- Optional SQLite hot copy to avoid live DB corruption
- Automatic cleanup (`--delete-days N`)
- Docker container stop/start during restore
- Supports environment variables for flexibility

**Usage examples:**
```bash
# Create a backup
./vaultwarden_backup_and_restore.sh backup all

# Create a backup with cleanup
./vaultwarden_backup_and_restore.sh backup all --delete-days 14

# Specify custom location
./vaultwarden_backup_and_restore.sh backup --location /mnt/backups all

# Restore a backup
./vaultwarden_backup_and_restore.sh restore
````

**Environment variables:**

| Variable             | Default                    | Description                          |
| -------------------- | -------------------------- | ------------------------------------ |
| `VW_BACKUP_LOCATION` | `/opt/vaultwarden-backup/` | Default backup directory             |
| `CONTAINER_NAME`     | `vaultwarden`              | Name of the running Docker container |
| `VW_DATA`            | `/vw-data`                 | Vaultwarden data directory           |
| `THREADS`            | `1`                        | Threads used for compression         |

---

### `vaultwarden_backup.sh`

A simple automation wrapper — ideal for cron jobs.

**Example setup:**

```bash
chmod +x /opt/vaultwarden_backup.sh
crontab -e
# Run every day at 3 AM
0 3 * * * /opt/vaultwarden_backup.sh >> /var/log/vaultwarden_backup.log 2>&1

# OR run every 12 hours
0 */12 * * * /opt/vaultwarden_backup.sh >> /var/log/vaultwarden_backup.log 2>&1
```

**Default configuration:**

* Backup location: `/opt/vaultwarden-backup`
* Retention: 30 days (`--delete-days 30`)
* Threads: `2`

---

## 🧱 Requirements

* `bash`
* `tar`
* `gzip` or `pigz`
* `sqlite3` (optional, for hot copy)
* `docker` (optional, for container stop/start)

---

## 🗃 Example Folder Structure

```
/opt/vaultwarden-backup/
 ├── vaultwarden-2025-11-07-03-00-00/
 │    ├── backup_vaultwarden.tar.gz
 │    ├── vaultwarden.meta
 │    └── .x86_64
 ├── vaultwarden_backup_and_restore.sh
 └── vaultwarden_backup.sh
```

---

## ⚙️ Restore Procedure

1. Stop your Vaultwarden container (the script can do this automatically)
2. Run the restore tool:

   ```bash
   ./vaultwarden_backup_and_restore.sh restore
   ```
3. Choose the desired backup and confirm
4. The script will restore data and restart the container

---

## 📄 License

MIT License © 2025 Efe Bagri

---

## 💬 Contributing

Feel free to open issues or PRs if you have improvements (e.g., more compression options, encryption, or remote uploads).

---

## ⭐️ Support

If you find this useful, please ⭐️ the repository on GitHub!