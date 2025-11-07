#!/bin/bash
#
# Author: Efe Bagri
# Automated Vaultwarden Backup Script
#

# Number of threads for compression
THREADS=2

# Default backup location
VAULTWARDEN_BACKUP_LOCATION="/opt/vaultwarden-backup"

# Path to the main backup script
BACKUP_SCRIPT="/opt/vaultwarden_backup_and_restore.sh"

# Backup parameters
BACKUP_PARAMETERS="backup all --delete-days 30"

# Ensure the backup directory exists
mkdir -p "$VAULTWARDEN_BACKUP_LOCATION"

# Run backup
echo "[INFO] Starting Vaultwarden automated backup..."
THREADS=$THREADS VW_BACKUP_LOCATION=$VAULTWARDEN_BACKUP_LOCATION $BACKUP_SCRIPT $BACKUP_PARAMETERS

# Optional: print latest backup folder
LATEST=$(ls -td "$VAULTWARDEN_BACKUP_LOCATION"/vaultwarden-* | head -1 2>/dev/null)
if [ -d "$LATEST" ]; then
  echo "[OK] Latest backup created in: $LATEST"
else
  echo "[WARN] No backup folder found (something might have failed)."
fi

echo "[INFO] Backup process finished."
