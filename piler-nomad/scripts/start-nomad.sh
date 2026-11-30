#!/usr/bin/env bash
# Starts a local HashiCorp Nomad dev agent configured with Docker + host volumes.
# Usage:
#   ./scripts/start-nomad.sh           # Run in foreground
#   ./scripts/start-nomad.sh --daemon  # Run in background (logs to /opt/piler-nomad/nomad.log)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CLIENT_CFG="${REPO_ROOT}/config/nomad-client.hcl"

BASE_DIR="/opt/piler-nomad"
PID_FILE="${BASE_DIR}/nomad.pid"
LOG_FILE="${BASE_DIR}/nomad.log"

need_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "ERROR: Required command '$1' not found in PATH." >&2
    exit 1
  fi
}

need_cmd nomad
need_cmd docker

# Use sudo for /opt creation only if the current user cannot write to /opt directly.
run_priv() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    "$@"
  fi
}

echo "[start-nomad] Preparing host volume directories under ${BASE_DIR}..."
run_priv mkdir -p \
  "${BASE_DIR}/nomad-data" \
  "${BASE_DIR}/data/mysql" \
  "${BASE_DIR}/data/manticore" \
  "${BASE_DIR}/data/piler-var" \
  "${BASE_DIR}/data/piler-etc"
run_priv chmod -R 777 "${BASE_DIR}/data"

# Prefer docker0 bridge IP so containers can reach Nomad-advertised service addresses
# (127.0.0.1 inside a Docker bridge container refers to the container itself, not the host).
NET_IFACE=""
if ip link show docker0 >/dev/null 2>&1; then
  NET_IFACE="docker0"
else
  NET_IFACE="$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}')"
fi

EXTRA_FLAGS=("-bind=0.0.0.0")
if [ -n "${NET_IFACE}" ]; then
  EXTRA_FLAGS+=("-network-interface=${NET_IFACE}")
  echo "[start-nomad] Using network interface '${NET_IFACE}' for Nomad service advertisement."
fi

if nomad node status >/dev/null 2>&1; then
  echo "[start-nomad] Nomad agent is already running on ${NOMAD_ADDR:-http://127.0.0.1:4646}."
  exit 0
fi

if [ "${1:-}" = "--daemon" ]; then
  echo "[start-nomad] Starting Nomad dev agent in background (logs: ${LOG_FILE})..."
  run_priv sh -c "nohup nomad agent -dev -config='${CLIENT_CFG}' ${EXTRA_FLAGS[*]} > '${LOG_FILE}' 2>&1 & echo \$! > '${PID_FILE}'"

  for _ in $(seq 1 30); do
    if nomad node status >/dev/null 2>&1; then
      echo "[start-nomad] Nomad agent is ready."
      exit 0
    fi
    sleep 1
  done
  echo "ERROR: Nomad agent did not become ready within 30s. Check ${LOG_FILE}." >&2
  exit 1
else
  echo "[start-nomad] Starting Nomad dev agent in foreground (Ctrl+C to stop)..."
  exec run_priv nomad agent -dev -config="${CLIENT_CFG}" "${EXTRA_FLAGS[@]}"
fi
