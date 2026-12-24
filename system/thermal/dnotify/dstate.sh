#!/bin/bash
# Send the MX350 a platform power-state signal (D1 = full power ... D5 = lowest),
# the same signal Dell's embedded controller would send. Needs root.
#   sudo ./dstate.sh 3      -> ask the GPU for D3
#   sudo ./dstate.sh 1      -> back to full power
#   sudo ./dstate.sh unload -> back to D1 and remove the added ACPI table
# Everything here is undone by a reboot.
set -e
DIR=$(dirname "$(readlink -f "$0")")
TBL=/sys/kernel/config/acpi/table/dnotify
LOGDIR=${THERMAL_LOG_DIR:-/var/log/thermal}; mkdir -p "$LOGDIR"

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }

load() {
    modprobe acpi_configfs
    modprobe acpi_call
    mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config
    if [ ! -d "$TBL" ]; then
        mkdir "$TBL"
        cat "$DIR/dnotify.aml" > "$TBL/aml"
        echo "loaded ACPI table dnotify"
    fi
}

send() {
    echo "\\DNTF 0xD$1" > /proc/acpi/call
    echo "sent D$1 -> firmware returned: $(tr -d '\0' < /proc/acpi/call)"
    echo "$(date +%T) sent D$1" >> "$LOGDIR/dstate-events.log"
}

# The guard (gpu-thermal-guard) never goes below the step set here; `1` or `unload` clears it.
FLOOR_FILE=/run/gpu-thermal-guard.floor
case "$1" in
    1) rm -f "$FLOOR_FILE"; load; send 1; echo "manual floor cleared: the guard is back in charge" ;;
    [2-5]) echo "$1" > "$FLOOR_FILE"; load; send "$1"; echo "manual floor D$1: the guard won't go below it (sudo $0 1 to clear)" ;;
    unload)
        rm -f "$FLOOR_FILE"
        [ -d "$TBL" ] && { send 1; rmdir "$TBL"; echo "removed ACPI table dnotify"; } || echo "table not loaded" ;;
    *) echo "usage: sudo $0 1|2|3|4|5|unload" >&2; exit 1 ;;
esac

sleep 2
nvidia-smi --query-gpu=pstate,clocks.gr,clocks.max.gr,utilization.gpu,temperature.gpu,clocks_event_reasons.active --format=csv
