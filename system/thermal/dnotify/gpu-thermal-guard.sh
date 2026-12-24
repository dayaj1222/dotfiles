#!/bin/bash
# GPU thermal guard: throttles the MX350 by sending it platform power-state
# signals (the job Dell's embedded controller should do but doesn't on Linux).
# Watches TMEM, the sensor whose ~89-90C reading triggers the EC's hard power-off.
#
# Measured at full GPU load (glmark2, characterize-1700.csv):
#   D1 1430 MHz -> TMEM climbs past 89C (power cut)
#   D2 1202 MHz -> settles 81.5C     D3 1026 MHz -> settles 72.6C
#   D4  885 MHz -> settles 67.6C     D5 ~420-650 MHz (emergency)
# (Clocks are for glmark2; a lighter game runs faster under the same cap.)
#
# Uses the lightest step that holds TMEM: step up at once when TMEM passes UP[level],
# step down one level when TMEM has stayed at or below DOWN[level] for HOLD seconds.
# While above D1 it re-sends the step every REFRESH seconds and right after a resume,
# because a suspend/resume can reset the GPU to full power without telling us.
# A step set by hand (dstate.sh writes $FLOOR_FILE) is a floor: the guard never goes below it.
# Runs as root (systemd service). Sends D1 on exit. Log: journalctl -u gpu-thermal-guard
DIR=$(dirname "$(readlink -f "$0")")
TBL=/sys/kernel/config/acpi/table/dnotify
FLOOR_FILE=/run/gpu-thermal-guard.floor

#        level:  1  2  3  4  5
UP=(   0        80 82 86 87 99)   # TMEM >= UP[level]   -> level+1
DOWN=( 0        0  76 78 80 82)   # TMEM <= DOWN[level] -> level-1 (after HOLD s)
HOLD=20; INTERVAL=2; REFRESH=30

modprobe acpi_configfs && modprobe acpi_call || exit 1
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config
[ -d "$TBL" ] || { mkdir "$TBL" && cat "$DIR/dnotify.aml" > "$TBL/aml"; } || exit 1

tmem() { for z in /sys/class/thermal/thermal_zone*; do [ "$(cat $z/type)" = TMEM ] && { echo $(( $(cat $z/temp)/1000 )); return; }; done; echo 0; }
floor() { local f; [ -r "$FLOOR_FILE" ] && read -r f < "$FLOOR_FILE"; [[ $f =~ ^[1-5]$ ]] && echo "$f" || echo 1; }
gpu() { nvidia-smi --query-gpu=clocks.sm,utilization.gpu,clocks_event_reasons.active --format=csv,noheader 2>/dev/null || echo "nvidia-smi failed"; }

# send LEVEL [MESSAGE]: signal the GPU and check the firmware's reply (\DNTF returns its argument).
# With a MESSAGE it logs; without one it logs only a failure (used for quiet re-sends).
send() {
    local r
    echo "\\DNTF 0xD$1" > /proc/acpi/call
    r=$(tr -d '\0' < /proc/acpi/call)
    if [ "$r" != "0xd$1" ]; then
        echo "D$1 signal FAILED: firmware returned '$r'"
        return 1
    fi
    [ -n "$2" ] && echo "$2"
    sent=$1; last_send=$EPOCHSECONDS
}

level=1; cool=0; sent=0; check=0
send 1 "TMEM $(tmem)C -> D1 (start)"
trap 'send 1 "TMEM $(tmem)C -> D1 (stop)"; exit 0' INT TERM
prev=$EPOCHSECONDS

while :; do
    t=$(tmem); now=$EPOCHSECONDS
    # sleep doesn't count time spent suspended, so a long gap between loops means a resume
    resumed=$(( now - prev > INTERVAL + 10 )); prev=$now

    if (( level < 5 && t >= UP[level] )); then
        level=$((level+1)); cool=0
    elif (( level > 1 && t <= DOWN[level] )); then
        cool=$((cool+INTERVAL))
        (( cool >= HOLD )) && { level=$((level-1)); cool=0; }
    else
        cool=0
    fi

    f=$(floor); want=$(( level > f ? level : f ))
    if (( check )); then echo "  GPU now: $(gpu)"; check=0; fi
    if (( want != sent )); then
        msg="TMEM ${t}C -> D$want"; (( f > level )) && msg+=" (manual floor D$f)"
        send "$want" "$msg" && check=1
    elif (( resumed )); then
        send "$want" "resume detected, TMEM ${t}C: re-sent D$want" && check=1
    elif (( want > 1 && now - last_send >= REFRESH )); then
        send "$want"
    fi
    sleep $INTERVAL & wait $!
done
