#!/usr/bin/env bash
# ==============================================================================
# Piler Email Ingestion Test Wrapper
# Sends email via Python smtplib or swaks/netcat to Piler SMTP port (2525)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SMTP_HOST="${PILER_SMTP_HOST:-127.0.0.1}"
SMTP_PORT="${PILER_SMTP_PORT:-2525}"

echo "=========================================================="
echo "Testing Piler Email Archiving Pipeline via SMTP (${SMTP_HOST}:${SMTP_PORT})"
echo "=========================================================="

if command -v python3 &>/dev/null; then
  python3 "${SCRIPT_DIR}/test_email.py"
elif command -v swaks &>/dev/null; then
  echo "[*] Using swaks to transmit test message..."
  swaks --to "archive@example.com" \
        --from "tester@example.com" \
        --server "${SMTP_HOST}" \
        --port "${SMTP_PORT}" \
        --header "Subject: Nomad Test $(date +%s)" \
        --body "Automated test message sent via swaks into Piler Nomad stack."
else
  echo "[-] Neither python3 nor swaks was found in PATH."
  echo "    Please install python3 or swaks to run automated tests."
  exit 1
fi
