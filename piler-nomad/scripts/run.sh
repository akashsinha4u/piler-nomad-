#!/usr/bin/env bash
# ==============================================================================
# Piler on Nomad: Master Automation Script
# Usage: ./scripts/run.sh [start|stop|status|logs|clean]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DATA_DIR="/tmp/piler-nomad/data"
NOMAD_CONFIG="${PROJECT_ROOT}/config/nomad.hcl"
JOB_FILE="${PROJECT_ROOT}/jobs/piler.nomad.hcl"
NOMAD_ADDR="${NOMAD_ADDR:-http://127.0.0.1:4646}"

log() {
  echo -e "\033[1;34m[INFO]\033[0m $*"
}

warn() {
  echo -e "\033[1;33m[WARN]\033[0m $*"
}

err() {
  echo -e "\033[1;31m[ERROR]\033[0m $*" >&2
}

check_prerequisites() {
  log "Checking prerequisites (nomad, docker)..."
  if ! command -v nomad &>/dev/null; then
    err "Nomad binary not found! Please install HashiCorp Nomad."
    exit 1
  fi
  if ! command -v docker &>/dev/null; then
    err "Docker binary not found! Please install Docker engine."
    exit 1
  fi
}

setup_directories() {
  log "Preparing persistent host volume directories under ${DATA_DIR}..."
  mkdir -p "${DATA_DIR}/mysql"
  mkdir -p "${DATA_DIR}/store"
  mkdir -p "${DATA_DIR}/manticore"
  chmod -R 777 "${DATA_DIR}"
  log "Volume directories ready."
}

start_nomad_dev() {
  if curl -s "${NOMAD_ADDR}/v1/status/leader" &>/dev/null; then
    log "Nomad agent is already running and reachable at ${NOMAD_ADDR}."
  else
    log "Starting Nomad dev agent with ${NOMAD_CONFIG}..."
    sudo nomad agent -dev -config="${NOMAD_CONFIG}" > /tmp/nomad-agent.log 2>&1 &
    local pid=$!
    echo $pid > /tmp/nomad-agent.pid
    log "Nomad agent started in background (PID: $pid). Waiting for leader election..."
    for i in {1..30}; do
      if curl -s "${NOMAD_ADDR}/v1/status/leader" | grep -q '4647'; then
        log "Nomad cluster is healthy and ready!"
        break
      fi
      sleep 1
    done
  fi
}

deploy_job() {
  log "Validating job specification ${JOB_FILE}..."
  nomad job validate "${JOB_FILE}"

  log "Deploying Piler stack to Nomad..."
  nomad job run "${JOB_FILE}"

  log "Waiting for task allocations to stabilize..."
  sleep 5
  nomad job status piler
}

show_status() {
  log "Checking Piler job status..."
  nomad job status piler || true
  echo ""
  log "Nomad Allocations:"
  nomad job allocs piler || true
}

show_logs() {
  local alloc_id
  alloc_id=$(nomad job allocs -t '{{range .}}{{if eq .TaskGroup "piler"}}{{.ID}}{{end}}{{end}}' piler | head -n 1)
  if [ -n "${alloc_id}" ]; then
    log "Streaming logs for piler task in alloc ${alloc_id}..."
    nomad alloc logs "${alloc_id}" piler-app
  else
    err "No allocation found for task group piler."
  fi
}

stop_stack() {
  log "Stopping Piler Nomad job..."
  nomad job stop -purge piler || true

  if [ -f /tmp/nomad-agent.pid ]; then
    local pid
    pid=$(cat /tmp/nomad-agent.pid)
    log "Stopping Nomad dev agent (PID: $pid)..."
    kill "$pid" 2>/dev/null || true
    rm -f /tmp/nomad-agent.pid
  fi
  log "Services stopped."
}

clean_all() {
  stop_stack
  log "Cleaning persistent volume data at ${DATA_DIR}..."
  rm -rf "${DATA_DIR}"
  rm -f /tmp/nomad-agent.log
  log "Clean complete."
}

case "${1:-start}" in
  start)
    check_prerequisites
    setup_directories
    start_nomad_dev
    deploy_job
    echo ""
    log "=========================================================="
    log "Piler Stack Successfully Deployed!"
    log "Nomad Web UI:    http://localhost:4646"
    log "Piler Web GUI:   http://localhost:8080 (admin@local / pilerrocks)"
    log "Piler SMTP:      localhost:2525"
    log "Send test mail:  ./scripts/test-email.sh"
    log "=========================================================="
    ;;
  stop)
    stop_stack
    ;;
  status)
    show_status
    ;;
  logs)
    show_logs
    ;;
  clean)
    clean_all
    ;;
  *)
    echo "Usage: $0 {start|stop|status|logs|clean}"
    exit 1
    ;;
esac
