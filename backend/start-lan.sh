#!/bin/sh
set -eu
TASK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# Bonjour advertises the Mac's local hostname independently of its DHCP address.
task_local_name="${MERSAD_LOCAL_HOSTNAME:-$(/usr/sbin/scutil --get LocalHostName 2>/dev/null || true)}"
task_local_name=$(printf '%s' "$task_local_name" | tr '[:upper:]' '[:lower:]')
task_default_origins=''
if [ -n "$task_local_name" ]; then
  task_default_origins="http://$task_local_name.local:8080"
fi
task_lan_ip=$(/usr/sbin/ipconfig getifaddr en0 2>/dev/null || true)
if [ -n "$task_lan_ip" ]; then
  task_default_origins="${task_default_origins:+$task_default_origins,}http://$task_lan_ip:8080"
fi
export MERSAD_HOST="${MERSAD_HOST:-0.0.0.0}"
export MERSAD_PORT="${MERSAD_PORT:-8765}"
export MERSAD_SERIAL_PORT="${MERSAD_SERIAL_PORT:-/dev/cu.usbserial-0001}"
export MERSAD_ALLOWED_ORIGINS="${MERSAD_ALLOWED_ORIGINS:-$task_default_origins}"
export MERSAD_DATA_DIR="${MERSAD_DATA_DIR:-$TASK_ROOT/../datasets}"
exec "$TASK_ROOT/run.sh" "$@"
