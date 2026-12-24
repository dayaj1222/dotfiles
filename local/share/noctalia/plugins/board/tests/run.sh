#!/usr/bin/env bash
# The plugin host wants require("x.luau"), the standalone runtime wants
# require("x"), so the tests run against stripped copies.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
luau="${LUAU:-luau}"
# A relative path to the runtime would break after the cd below.
[[ "$luau" == */* ]] && luau="$(realpath "$luau")"

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

cp -r -- "$root/lib" "$root/tests" "$tmp/"
find "$tmp" -name '*.luau' -exec sed -i 's/require("\([^"]*\)\.luau")/require("\1")/g' {} +

cd "$tmp/tests"
zones=(Asia/Kolkata America/New_York)
pids=()
for i in "${!zones[@]}"; do
  TZ="${zones[$i]}" "$luau" spec.luau >"$tmp/out.$i" 2>&1 &
  pids+=("$!")
done

status=0
for i in "${!zones[@]}"; do
  wait "${pids[$i]}" || status=1
  echo "== TZ=${zones[$i]}"
  cat "$tmp/out.$i"
done
exit "$status"
