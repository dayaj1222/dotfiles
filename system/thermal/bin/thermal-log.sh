#!/bin/bash
# Thermal logger: samples every 2 s until stopped (systemctl --user stop thermal-log).
# Each sample is synced to disk so data survives a sudden power-off.
LOGDIR=${THERMAL_LOG_DIR:-/var/log/thermal}
OUT=${1:-$LOGDIR/thermal-$(date +%F-%H%M).csv}; INTERVAL=2
mkdir -p "$(dirname "$OUT")" || exit 1

hw() { for h in /sys/class/hwmon/hwmon*; do [ "$(cat $h/name)" = "$1" ] && { echo $h; return; }; done; }
CORE=$(hw coretemp); DELL=$(hw dell_smm); NVME=$(hw nvme)
IGPU=$(ls /sys/class/drm/card*/gt_act_freq_mhz 2>/dev/null | head -1)
zt() { for z in /sys/class/thermal/thermal_zone*; do [ "$(cat $z/type)" = "$1" ] && { echo $(( $(cat $z/temp)/1000 )); return; }; done; }
# EC register 0x2E = GPU power state the EC asks for (d1 = full ... d5 = lowest). Readable only as root with ec_sys loaded.
ecd() { dd if=/sys/kernel/debug/ec/ec0/io bs=1 skip=46 count=1 2>/dev/null | od -An -tx1 | tr -d " "; }

echo "time,elapsed_s,pkg_c,core_max_c,cpu_util_pct,cpu_avg_mhz,fan_rpm,fan_pwm,dell_t1,dell_t2,dell_t3,dell_t4,dell_t5,nvme_c,ram_used_mb,swap_used_mb,igpu_mhz,gpu_c,gpu_util_pct,vram_used_mb,gpu_mhz,gpu_slowdown_reasons,pkg_throttle_count,core_throttle_sum,ac_online,bat_pct,profile,no_turbo,tskn_c,tmem_c,ngff_c,tcpu_c,pl1_msr_w,pl1_mmio_w,ec_gpu_dstate" > "$OUT"

read -r _ u n s i w x y z _ < /proc/stat; prev_tot=$((u+n+s+i+w+x+y+z)); prev_idle=$((i+w))
start=$(date +%s)

while :; do
    sleep $INTERVAL
    el=$(( $(date +%s) - start ))
    read -r _ u n s i w x y z _ < /proc/stat; tot=$((u+n+s+i+w+x+y+z)); idle=$((i+w))
    util=$(( (100*((tot-prev_tot)-(idle-prev_idle))) / (tot-prev_tot) )); prev_tot=$tot; prev_idle=$idle
    pkg=$(( $(cat $CORE/temp1_input)/1000 ))
    cmax=0; for f in $CORE/temp*_input; do t=$(( $(cat $f)/1000 )); (( t>cmax )) && cmax=$t; done
    mhz=$(cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq | awk '{s+=$1;n++} END{printf "%d", s/n/1000}')
    dt=""; for k in 1 2 3 4 5; do dt="$dt,$(( $(cat $DELL/temp${k}_input)/1000 ))"; done
    nv=$(( $(cat $NVME/temp1_input)/1000 ))
    ram=$(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2} END{printf "%d",(t-a)/1024}' /proc/meminfo)
    swp=$(awk '/SwapTotal/{t=$2}/SwapFree/{f=$2} END{printf "%d",(t-f)/1024}' /proc/meminfo)
    ig=$(cat $IGPU 2>/dev/null)
    gpu=$(nvidia-smi --query-gpu=temperature.gpu,utilization.gpu,memory.used,clocks.gr,clocks_event_reasons.active --format=csv,noheader,nounits 2>/dev/null | tr -d ' ')
    [ -z "$gpu" ] && gpu=",,,,"
    pthr=$(cat /sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_count)
    cthr=$(cat /sys/devices/system/cpu/cpu*/thermal_throttle/core_throttle_count | awk '{s+=$1} END{print s}')
    echo "$(date +%T),$el,$pkg,$cmax,$util,$mhz,$(cat $DELL/fan1_input),$(cat $DELL/pwm1)$dt,$nv,$ram,$swp,$ig,$gpu,$pthr,$cthr,$(cat /sys/class/power_supply/AC/online),$(cat /sys/class/power_supply/BAT0/capacity),$(cat /sys/firmware/acpi/platform_profile),$(cat /sys/devices/system/cpu/intel_pstate/no_turbo),$(zt TSKN),$(zt TMEM),$(zt NGFF),$(zt TCPU),$(( $(cat /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw)/1000000 )),$(( $(cat /sys/class/powercap/intel-rapl-mmio:0/constraint_0_power_limit_uw)/1000000 )),$(ecd)" >> "$OUT"
    sync "$OUT"
done
