#!/usr/bin/env bash
# Stops and purges all MailPiler Nomad jobs.
# Pass --clean-data to also stop the background Nomad dev agent and remove host volumes.

set -euo pipefail

export NOMAD_ADDR="${NOMAD_ADDR:-http://127.0.0.1:4646}"
BASE_DIR="/opt/piler-nomad"
PID_FILE="${BASE_DIR}/nomad.pid"
CLEAN_DATA="${1:-}"

if nomad node status >/dev/null 2>&1; then
  for job in piler piler-tika piler-memcached piler-manticore piler-mysql; do
    if nomad job status "${job}" >/dev/null 2>&1; then
      echo "[stop] Purging Nomad job '${job}'..."
      nomad job stop -purge "${job}" >/dev/null
    fi
  done
  nomad var purge piler/secrets >/dev/null 2>&1 || true
else
  echo "[stop] Nomad agent is not running; skipping job purge."
fi

if [ "${CLEAN_DATA}" = "--clean-data" ]; then
  if [ -f "${PID_FILE}" ]; then
    PID="$(cat "${PID_FILE}")"
    echo "[stop] Stopping Nomad dev agent (PID ${PID})..."
    if [ "$(id -u)" -eq 0 ]; then
      kill "${PID}" 2>/dev/null || true
      rm -rf "${BASE_DIR}"
    else
      sudo kill "${PID}" 2>/dev/null || true
      sudo rm -rf "${BASE_DIR}"
    fi
  fi
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  rm -f "${SCRIPT_DIR}/../.env.local"
  echo "[stop] Cleaned up ${BASE_DIR} and local generated secrets."
fi
