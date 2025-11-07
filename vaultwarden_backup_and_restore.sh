#!/usr/bin/env bash
#
# Vaultwarden backup/restore helper
# Author: Efe Bagri
#
# Usage examples:
#   ./vaultwarden-backup.sh backup all --delete-days 7
#   ./vaultwarden-backup.sh backup --location /mnt/backups all --delete-days 14
#   ./vaultwarden-backup.sh restore
#   ./vaultwarden-backup.sh restore --location /mnt/backups
#
# Environment:
#   VW_BACKUP_LOCATION  (optional) -> fallback if --location not given
#   THREADS             (optional) default 1
#   CONTAINER_NAME      (optional) default "vaultwarden"
#   VW_DATA             (optional) default "/vw-data"
#

set -euo pipefail

# ---- Defaults ----
CONTAINER_NAME="${CONTAINER_NAME:-vaultwarden}"
VW_DATA="${VW_DATA:-/vw-data}"
THREADS=$(echo "${THREADS:-1}")
ARCH=$(uname -m)

# ---- Parse primary command ----
ACTION="${1:-}"
if [[ ! "${ACTION}" =~ ^(backup|restore)$ ]]; then
  echo "First parameter needs to be 'backup' or 'restore'"
  exit 1
fi
shift || true

# ---- Common options parsing (supports --location for both actions) ----
LOCATION_OPT=""
OTHER_ARGS=()
while (( "$#" )); do
  case "$1" in
    --location)
      shift
      LOCATION_OPT="${1:-}"
      if [[ -z "${LOCATION_OPT}" ]]; then
        echo "--location requires an absolute path" && exit 1
      fi
      ;;
    *)
      OTHER_ARGS+=("$1")
      ;;
  esac
  shift || true
done

# ---- Determine BACKUP_LOCATION (priority: --location > ENV > default) ----
BACKUP_LOCATION="${LOCATION_OPT:-${VW_BACKUP_LOCATION:-/opt/vaultwarden-backup/}}"

# ---- Validate THREADS ----
if ! [[ "${THREADS}" =~ ^[1-9][0-9]?$ ]]; then
  echo "Thread input is not a valid number!"
  exit 1
else
  echo "Using ${THREADS} Thread(s) for this run."
fi

# ---- Path validation ----
if [[ ! ${BACKUP_LOCATION} =~ ^/ ]]; then
  echo "Backup directory must be an absolute path (starting with /)."
  exit 1
fi

if [[ -f ${BACKUP_LOCATION} ]]; then
  echo "${BACKUP_LOCATION} is a file!"
  exit 1
fi

if [[ ! -d ${BACKUP_LOCATION} ]]; then
  echo "${BACKUP_LOCATION} is not a directory"
  read -rp "Create it now? [y|N] " CREATE_BACKUP_LOCATION
  if [[ ! ${CREATE_BACKUP_LOCATION,,} =~ ^(yes|y)$ ]]; then
    exit 1
  else
    mkdir -p "${BACKUP_LOCATION}"
    chmod 755 "${BACKUP_LOCATION}"
  fi
else
  if [[ "${ACTION}" == "backup" ]] && [[ -z $(echo "$(stat -Lc %a "${BACKUP_LOCATION}")" | grep -oE '[0-9][0-9][5-7]') ]]; then
    echo "${BACKUP_LOCATION} is not write-able for others, that's required for a backup."
    exit 1
  fi
fi

BACKUP_LOCATION="$(echo "${BACKUP_LOCATION}" | sed 's#/$##')"
echo "Using ${BACKUP_LOCATION} as backup/restore location."
echo

# ---- Helpers ----
_have() { command -v "$1" >/dev/null 2>&1; }

compress_prog() {
  if _have pigz; then
    echo "pigz -p ${THREADS}"
  else
    echo "gzip --rsyncable"
  fi
}

hotcopy_sqlite() {
  local db="${VW_DATA}/db.sqlite3"
  local stamp="$1"   # DATE string
  local db_hot="${VW_DATA}/db-backup-${stamp}.sqlite3"
  if _have sqlite3 && [[ -f "${db}" ]]; then
    echo "Creating SQLite hot copy..."
    if sqlite3 "${db}" ".backup '${db_hot}'"; then
      echo "${db_hot}"
      return 0
    fi
  fi
  echo ""
  return 1
}

# ---- Actions ----
backup() {
  # Expect: OTHER_ARGS contains 'all' and optionally '--delete-days N'
  if [[ ! "${OTHER_ARGS[*]:-}" =~ (^|[[:space:]])all($|[[:space:]])|(^|[[:space:]])--delete-days($|[[:space:]]) ]]; then
    echo "Second parameter needs to be 'all' or '--delete-days'"
    exit 1
  fi

  local DATE RUN_DIR
  DATE=$(date +"%Y-%m-%d-%H-%M-%S")
  RUN_DIR="${BACKUP_LOCATION}/vaultwarden-${DATE}"
  mkdir -p "${RUN_DIR}"
  chmod 755 "${RUN_DIR}"
  touch "${RUN_DIR}/.${ARCH}"

  for bin in tar; do
    if ! _have "${bin}"; then
      >&2 echo -e "\e[31mCannot find ${bin} in PATH, exiting...\e[0m"
      exit 1
    fi
  done

  # meta-info
  cat > "${RUN_DIR}/vaultwarden.meta" <<META
VW_DATA=${VW_DATA}
CONTAINER_NAME=${CONTAINER_NAME}
DATE=${DATE}
HOST_ARCH=${ARCH}
META

  local idx=0
  while (( idx < ${#OTHER_ARGS[@]} )); do
    arg="${OTHER_ARGS[$idx]}"
    case "${arg}" in
      all)
        if [[ ! -d "${VW_DATA}" ]]; then
          echo "Vaultwarden data directory ${VW_DATA} not found."
          exit 1
        fi

        local COMP ARCHIVE
        COMP="$(compress_prog)"
        ARCHIVE="${RUN_DIR}/backup_vaultwarden.tar.gz"

        local HOT=""
        HOT="$(hotcopy_sqlite "${DATE}")" || true

        if [[ -n "${HOT}" ]]; then
          echo "Packing ${VW_DATA} (exclude live DB; include hot copy within directory)..."
          tar --warning='no-file-ignored' \
              --use-compress-program="${COMP}" \
              -Pcvpf "${ARCHIVE}" \
              --exclude="${VW_DATA}/db.sqlite3" \
              "${VW_DATA}"
          rm -f "${HOT}" || true
        else
          echo "Packing ${VW_DATA} (including current DB file)..."
          tar --warning='no-file-ignored' \
              --use-compress-program="${COMP}" \
              -Pcvpf "${ARCHIVE}" \
              "${VW_DATA}"
        fi
        ;;
      --delete-days)
        ((idx++)) || true
        days="${OTHER_ARGS[$idx]:-}"
        if [[ "${days}" =~ ^[0-9]+$ ]]; then
          find "${BACKUP_LOCATION}"/vaultwarden-* -maxdepth 0 -mmin +$((days*60*24)) -exec rm -rvf {} \;
        else
          echo "Parameter of --delete-days is not a number."
        fi
        ;;
      *)
        echo "Unknown parameter for backup: ${arg}"
        ;;
    esac
    ((idx++)) || true
  done

  echo "Backup finished in ${RUN_DIR}"
}

restore() {
  for bin in tar; do
    if ! _have "${bin}"; then
      >&2 echo -e "\e[31mCannot find ${bin} in PATH, exiting...\e[0m"
      exit 1
    fi
  done

  if _have docker && docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo
    echo "Stopping ${CONTAINER_NAME}..."
    docker stop "${CONTAINER_NAME}" >/dev/null || true
  fi

  local count
  count=$(find "${BACKUP_LOCATION}"/vaultwarden-* -maxdepth 0 -type d 2>/dev/null | wc -l)
  if [[ "${count}" -lt 1 ]]; then
    echo "Selected backup location has no subfolders"
    exit 1
  fi

  local i=1
  declare -A FOLDER_SELECTION
  for folder in $(ls -d "${BACKUP_LOCATION}"/vaultwarden-*/ 2>/dev/null); do
    echo "[ ${i} ] - ${folder}"
    FOLDER_SELECTION[${i}]="${folder}"
    ((i++))
  done
  echo
  local input_sel=0
  while [[ ${input_sel} -lt 1 || ${input_sel} -ge ${i} ]]; do
    read -rp "Select a restore point: " input_sel
  done
  local RESTORE_POINT="${FOLDER_SELECTION[${input_sel}]}"
  echo

  echo "[ 1 ] - Vaultwarden data (${VW_DATA})"
  local ds_sel=0
  while [[ ${ds_sel} -ne 1 ]]; do
    read -rp "Select a dataset to restore: " ds_sel
  done

  local ARCHIVE="${RESTORE_POINT}/backup_vaultwarden.tar.gz"
  if [[ ! -f "${ARCHIVE}" ]]; then
    echo "Archive not found: ${ARCHIVE}"
    exit 1
  fi

  echo
  echo "This will overwrite ${VW_DATA} with the selected backup."
  read -rp "Proceed? [y/N] " PROCEED
  if [[ ! ${PROCEED,,} =~ ^(y|yes)$ ]]; then
    echo "Aborted."
    exit 0
  fi

  echo
  echo "Restoring ${ARCHIVE}..."
  tar --use-compress-program="gzip -d" -Pxvf "${ARCHIVE}"

  if _have docker && docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "Starting ${CONTAINER_NAME}..."
    docker start "${CONTAINER_NAME}" >/dev/null || true
  else
    echo "Container ${CONTAINER_NAME} not found. Start manually, e.g.:"
    echo "  docker run -d --name ${CONTAINER_NAME} -v ${VW_DATA}:/data -p 8000:80 --restart unless-stopped vaultwarden/server:latest"
  fi

  echo
  echo "Restore finished."
}

# ---- Run ----
case "${ACTION}" in
  backup)  backup ;;
  restore) restore ;;
esac
