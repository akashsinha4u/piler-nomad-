# ==============================================================================
# Makefile for Piler on HashiCorp Nomad
# ==============================================================================

.PHONY: all start status logs test stop clean help

all: start

help:
	@echo "Available commands:"
	@echo "  make start   - Initialize directories, start Nomad dev agent, and deploy Piler"
	@echo "  make status  - Check Nomad job allocations and status"
	@echo "  make logs    - Inspect logs for Piler container"
	@echo "  make test    - Send a sample email to Piler SMTP to verify archiving"
	@echo "  make stop    - Stop Piler job and terminate Nomad dev agent"
	@echo "  make clean   - Purge job, kill agent, and remove persistent data volumes"

start:
	@bash ./scripts/run.sh start

status:
	@bash ./scripts/run.sh status

logs:
	@bash ./scripts/run.sh logs

test:
	@bash ./scripts/test-email.sh

stop:
	@bash ./scripts/run.sh stop

clean:
	@bash ./scripts/run.sh clean
