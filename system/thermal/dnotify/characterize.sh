#!/bin/bash
# Measure each GPU power step under a steady full load (run glmark2 first).
# Order D4 -> D3 -> D2: strongest first, so each step starts from a cooler state
# and warms up to its own settling temperature.
# A step is "settled" when TMEM moves <= 1C over the last 90 s (min 150 s, max 360 s).
# Safety: TMEM >= 87C -> D5 at once, step marked unsafe.
# Needs root. Output: /var/log/thermal/characterize-<time>.csv and a summary.
DIR=$(dirname "$(readlink -f "$0")")
TBL=/sys/kernel/config/acpi/table/dnotify
LOGDIR=${THERMAL_LOG_DIR:-/var/log/thermal}; mkdir -p "$LOGDIR"
OUT=$LOGDIR/characterize-$(date +%H%M).csv
SAFE=87; MIN_S=150; MAX_S=360; WIN=45   # WIN samples x 2 s = 90 s window

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
systemctl is-active -q gpu-thermal-guard && { echo "stop gpu-thermal-guard first" >&2; exit 1; }
modprobe acpi_configfs && modprobe acpi_call || exit 1
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config
[ -d "$TBL" ] || { mkdir "$TBL" && cat "$DIR/dnotify.aml" > "$TBL/aml"; }

zt() { for z in /sys/class/thermal/thermal_zone*; do [ "$(cat $z/type)" = "$1" ] && { echo $(( $(cat $z/temp)/1000 )); return; }; done; }
send() { echo "\\DNTF 0xD$1" > /proc/acpi/call; echo "$(date +%T) sent D$1 (characterize)" >> "$LOGDIR/dstate-events.log"; }
trap 'send 3; echo "stopped - GPU left at D3"; exit 1' INT TERM

echo "time,level,elapsed_s,tmem_c,tskn_c,gpu_c,gpu_util,gpu_mhz" > "$OUT"
declare -A RES

for L in 4 3 2; do
    send $L; echo "== D$L"; start=$(date +%s); hist=(); status=settled
    while :; do
        sleep 2; el=$(( $(date +%s) - start ))
        tm=$(zt TMEM); ts=$(zt TSKN)
        g=$(nvidia-smi --query-gpu=temperature.gpu,utilization.gpu,clocks.gr --format=csv,noheader,nounits | tr -d ' ')
        echo "$(date +%T),$L,$el,$tm,$ts,$g" >> "$OUT"
        printf "\r  %3ss TMEM %sC  GPU(C,%%,MHz) %s   " $el $tm "$g"
        hist+=($tm); (( ${#hist[@]} > WIN )) && hist=("${hist[@]:1}")
        if (( tm >= SAFE )); then send 5; status="UNSAFE (hit ${tm}C)"; sleep 60; break; fi
        if (( el >= MIN_S && ${#hist[@]} == WIN )); then
            mn=$(printf '%s\n' "${hist[@]}" | sort -n | head -1); mx=$(printf '%s\n' "${hist[@]}" | sort -n | tail -1)
            (( mx - mn <= 1 )) && break
        fi
        (( el >= MAX_S )) && { status="still drifting at ${MAX_S}s"; break; }
    done
    avg=$(awk -F, -v L=$L 'NR>1 && $2==L {n++; t[n]=$4; m[n]=$8} END{s=0;c=0;k=0; for(i=(n>30?n-29:1);i<=n;i++){s+=t[i];c+=m[i];k++} printf "TMEM %.1fC, GPU %.0f MHz", s/k, c/k}' "$OUT")
    RES[$L]="$avg - $status"; echo; echo "  D$L: ${RES[$L]}"
done

send 3
echo; echo "=== summary (last 60 s of each step) ==="; for L in 4 3 2; do echo "D$L: ${RES[$L]}"; done
echo "data: $OUT  -  GPU left at D3"
