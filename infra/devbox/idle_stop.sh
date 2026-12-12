#!/bin/bash
# Runs every minute from devbox-idle-stop.timer. Shuts the box down (which stops
# the instance and keeps the disk) after IDLE_MINUTES consecutive idle checks.
# Idle = GPU at 0%, no SSM session (shell or SSH over SSM), and low CPU load.
set -uo pipefail

IDLE_MINUTES="${IDLE_MINUTES:-45}"
MAX_LOAD="${MAX_LOAD:-0.5}"
STATE=/run/devbox-idle-minutes # tmpfs, so the count restarts on every boot

active() {
  echo 0 >"$STATE"
  echo "active: $1"
  exit 0
}

# If the GPU can't be read, don't guess: the CloudWatch CPU alarm still applies.
util=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits) || active "nvidia-smi failed"
util=$(sort -n <<<"$util" | tail -1)
[[ "$util" =~ ^[0-9]+$ ]] || active "unexpected GPU utilization: $util"
((util == 0)) || active "GPU at ${util}%"

# The SSM agent runs one worker process per open session.
pgrep -f ssm-session-worker >/dev/null && active "SSM session open"

# Protects CPU-only jobs left running without a session (builds, data prep).
load=$(cut -d' ' -f2 /proc/loadavg) # 5-minute average
awk -v l="$load" -v m="$MAX_LOAD" 'BEGIN { exit !(l > m) }' && active "CPU load $load"

count=$(($(cat "$STATE" 2>/dev/null || echo 0) + 1))
echo "$count" >"$STATE"
echo "idle for $count/$IDLE_MINUTES min"
if ((count >= IDLE_MINUTES)); then
  echo "stopping the instance"
  shutdown -h now
fi
