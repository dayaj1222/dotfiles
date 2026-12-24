#!/bin/bash
# One-shot: start the GPU benchmark, pause the guard, measure D4/D3/D2, then clean up.
# Run as your normal user (not with sudo).
D=${THERMAL_LOG_DIR:-/var/log/thermal}; HERE=$(dirname "$(readlink -f "$0")"); mkdir -p "$D"
sudo -v || exit 1
__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia \
  glmark2 --off-screen -s 1920x1080 --run-forever -b terrain > "$D/glmark-fps.log" 2>&1 &
GL=$!
cleanup() { kill $GL 2>/dev/null; sudo systemctl start gpu-thermal-guard; echo "benchmark stopped, guard restarted"; }
trap cleanup EXIT
sleep 20                                   # let the load settle
sudo systemctl stop gpu-thermal-guard
sudo "$HERE/characterize.sh"
