#!/bin/bash

ALL_SERVICES="smbd"
STOPPED_SERVICES=""

get_codename() {
        local VERSION_CODENAME
        VERSION_CODENAME=$(bash -c '. /etc/os-release; echo $VERSION_CODENAME' | sed 's/.*/\u&/')
        echo "$VERSION_CODENAME"
}

directory_check() {
        echo "Checking for $BACKUP_PATH and creating if missing"
        [ ! -d "$BACKUP_PATH" ] && mkdir -p "$BACKUP_PATH"
}

stopServices() {
        echo "Stopping active Services before backup:"
        for service in $ALL_SERVICES; do
                if systemctl is-active --quiet "$service"; then
                        printf "  - Stopper %-20s ... " "$service"
                        if systemctl stop "$service" 2>/dev/null; then
                                echo "[OK]"
                                STOPPED_SERVICES="$service $STOPPED_SERVICES"
                        else
                                echo "[FEJL]"
                        fi
                fi
        done
        sync
        echo
}

startServices() {
        echo "Starting the stopped Services:"
        for service in $STOPPED_SERVICES; do
                printf "  - Starter %-20s ... " "$service"
                if systemctl start "$service" 2>/dev/null; then
                        echo "[OK]"
                else
                        echo "[FEJL]"
                fi
        done
        echo
}

# Settings
ARCHITECTURE=$(getconf LONG_BIT)
BACKUP_DATO=$(date +%d-%m-%Y)
HOSTNAME=$(hostname -s)
VERSION_CODENAME=$(get_codename)
BACKUP_PATH="/media/Backup/${HOSTNAME}/$(get_codename)${ARCHITECTURE}bits"
BACKUP_ANTAL="3"

# Finder automatisk boot-disken (/dev/mmcblk0, /dev/sda, /dev/nvme0n1 osv.)
ROOT_PART=$(findmnt -n -o SOURCE /)
BOOT_DISK="/dev/$(lsblk -no pkname "$ROOT_PART")"

stopServices
trap startServices EXIT

echo "Starting Backup"
directory_check
if [ -b "$BOOT_DISK" ]; then
        echo "${HOSTNAME} is Backup from ${BOOT_DISK}"
        PV_OPTS="-s $(blockdev --getsize64 "$BOOT_DISK")"
        [ ! -t 1 ] && PV_OPTS="-q"
        dd if="$BOOT_DISK" bs=4M | pv $PV_OPTS | dd of="${BACKUP_PATH}/${HOSTNAME}${ARCHITECTURE}bits-${BACKUP_DATO}.img" bs=4M
else
        echo "FEJL: Kunne ikke finde boot-disken ($BOOT_DISK)"
        exit 1
fi
echo

# Start tjenesterne med det samme efter dd (før PiShrink arbejder på netværksdrevet)
startServices
trap - EXIT
echo

# PiShrink
echo "Starting PiShrink"
pishrink.sh "${BACKUP_PATH}/${HOSTNAME}${ARCHITECTURE}bits-${BACKUP_DATO}.img"
echo

# Delete if there are more than ${BACKUP_ANTAL}
echo "Delete if there are more than $BACKUP_ANTAL"
pushd "${BACKUP_PATH}" >/dev/null && ls -tr "${BACKUP_PATH}/${HOSTNAME}${ARCHITECTURE}bits"* | head -n -${BACKUP_ANTAL} | xargs -r rm && popd >/dev/null
echo
