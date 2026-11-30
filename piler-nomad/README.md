# Piler Email Archive on HashiCorp Nomad

A production-ready project for deploying the [MailPiler](https://www.mailpiler.org) open-source email archiving solution on **HashiCorp Nomad** (dev mode or cluster) using the Nomad Docker task driver, persistent host volumes, and native service discovery.

---

## Architecture Overview

```mermaid
flowchart TD
    subgraph Host["Host Machine / WSL2"]
        subgraph NomadCluster["HashiCorp Nomad Agent (Dev Mode)"]
            subgraph Job["Nomad Job: piler"]
                TaskDB["Task: mariadb (10.9)<br/>Port: 3306<br/>Volume: /var/lib/mysql"]
                TaskCache["Task: memcached<br/>Port: 11211<br/>In-memory Cache"]
                TaskTika["Task: tika<br/>Port: 9998<br/>Document Extraction"]
                TaskPiler["Task: piler-app (sutoj/piler:1.4.4)<br/>Ports: 2525 (SMTP), 8080 (Web UI)<br/>Volumes: /var/piler/store, /var/piler/manticore"]
            end
        end

        subgraph Storage["Persistent Host Volumes"]
            VolMySQL["/tmp/piler-nomad/data/mysql"]
            VolStore["/tmp/piler-nomad/data/store"]
            VolManticore["/tmp/piler-nomad/data/manticore"]
        end

        ClientSMTP["SMTP Client / test-email.py"] -->|Port 2525| TaskPiler
        Browser["User Web Browser"] -->|Port 8080| TaskPiler
        NomadUI["Nomad Web UI"] -->|Port 4646| NomadCluster
    end

    TaskDB --- VolMySQL
    TaskPiler --- VolStore
    TaskPiler --- VolManticore
    TaskPiler -->|Query / Store Meta| TaskDB
    TaskPiler -->|Cache Session| TaskCache
    TaskPiler -->|Attachment Parse| TaskTika
```

### ASCII Architecture

```text
+-------------------------------------------------------------------------+
|                           Host / WSL2 Node                              |
|                                                                         |
|  [Email Client / Script]                 [Web Browser]                  |
|          | (Port 2525)                         | (Port 8080)            |
|          v                                     v                        |
|  +-------------------------------------------------------------------+  |
|  | Nomad Job: piler                                                  |  |
|  |                                                                   |  |
|  |  +-------------------+        +--------------------------------+  |  |
|  |  | Task: piler-app   |<------>| Task: mariadb (Port 3306)      |  |  |
|  |  | - SMTP (2525)     |        | - Persistent db_data volume    |  |  |
|  |  | - Web GUI (8080)  |        +--------------------------------+  |  |
|  |  | - Manticore Index |                                            |  |
|  |  | - Storage Worker  |<------>+--------------------------------+  |  |
|  |  +-------------------+        | Task: memcached (Port 11211)   |  |  |
|  |          |                    +--------------------------------+  |  |
|  |          +------------------->| Task: tika (Port 9998)         |  |  |
|  |                               +--------------------------------+  |  |
|  +-------------------------------------------------------------------+  |
|          |                                     |                        |
|          v                                     v                        |
|  +--------------------+             +-----------------------+           |
|  | /tmp/.../store     |             | /tmp/.../manticore    |           |
|  | (Encrypted Emails) |             | (Manticore RT Index)  |           |
|  +--------------------+             +-----------------------+           |
+-------------------------------------------------------------------------+
```

---

## Repository Structure

```text
piler-nomad/
├── jobs/
│   ├── piler.nomad.hcl       # Unified stack job spec (DB, Cache, Tika, Piler)
│   ├── mysql.nomad.hcl       # Modular MariaDB job
│   ├── manticore.nomad.hcl   # Modular standalone Manticore search job
│   ├── memcached.nomad.hcl   # Modular Memcached job
│   └── tika.nomad.hcl        # Modular Apache Tika job
├── config/
│   └── nomad.hcl             # Nomad client config with host volumes & Docker driver
├── scripts/
│   ├── run.sh                # Automation script: start, deploy, inspect, stop, clean
│   ├── test-email.sh         # Shell runner for SMTP verification
│   └── test_email.py         # Python RFC822 SMTP sender test script
├── Makefile                  # Simple make commands (start, status, test, stop)
└── README.md                 # Complete documentation
```

---

## Prerequisites

1. **Operating System:** Linux (Ubuntu/Debian recommended) or Windows with WSL2 (Ubuntu).
2. **Docker:** Docker Engine installed and running.
   ```bash
   sudo systemctl start docker
   ```
3. **HashiCorp Nomad:** Nomad binary installed (`nomad version >= 1.4.0`).
   ```bash
   # Quick install on Debian/Ubuntu
   curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
   echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
   sudo apt update && sudo apt install nomad
   ```
4. **Python 3:** For running the email verification script (uses built-in `smtplib`).

---

## Quick Start (One Command)

Clone the repository and run:

```bash
git clone <repo-url> piler-nomad
cd piler-nomad
./scripts/run.sh start
# or: make start
```

### What `run.sh start` does:
1. Verifies `nomad` and `docker` presence.
2. Initializes persistent storage directories at `/tmp/piler-nomad/data/{mysql,store,manticore}`.
3. Launches a local `nomad agent -dev` using `config/nomad.hcl`.
4. Validates and submits `jobs/piler.nomad.hcl`.
5. Waits for health checks to pass and displays endpoint URLs.

---

## Accessing Services

| Service | Endpoint | Default Credentials | Description |
|---|---|---|---|
| **Piler Web GUI** | `http://localhost:8080` | `admin@local` / `pilerrocks` | Search and email management portal |
| **Piler SMTP** | `localhost:2525` | *(No auth needed for journal ingestion)* | Ingests raw emails into the archive |
| **Nomad Web UI** | `http://localhost:4646` | *(None)* | Job status, allocations, and logs |
| **MariaDB** | `localhost:3306` | `piler` / `piler123` | Database backend |
| **Tika** | `http://localhost:9998` | *(None)* | Text and metadata extraction |

---

## Verifying Email Archiving

Send an automated test email to Piler:

```bash
./scripts/test-email.sh
# or: make test
```

### Verification Steps:
1. The script connects to `localhost:2525` via Python's `smtplib`.
2. It transmits a uniquely identified email (with UUID and timestamp).
3. The Piler daemon receives the email on port 25, extracts metadata, saves the encrypted payload into `/var/piler/store`, and creates a full-text search index in Manticore.
4. Open the Piler Web GUI at `http://localhost:8080`.
5. Log in with:
   - **Username:** `admin@local`
   - **Password:** `pilerrocks`
6. Look in the main message list or search for the test ID from the terminal output. The email will appear immediately with full search capabilities!

---

## Management Commands

```bash
# Check running jobs and allocations
./scripts/run.sh status
# or: make status

# View live container logs for Piler
./scripts/run.sh logs
# or: make logs

# Stop Piler jobs and Nomad agent
./scripts/run.sh stop
# or: make stop

# Stop stack and delete volume data
./scripts/run.sh clean
# or: make clean
```

---

## Troubleshooting Guide

### 1. `Cannot connect to MySQL / Database connection failed`
- **Cause:** MariaDB needs 10-15 seconds on initial run to run the initial bootstrap scripts.
- **Fix:** Piler has automatic restart policies (`attempts = 5, delay = 20s`). It will retry and connect once MariaDB finishes bootstrapping. You can check MariaDB logs via:
  ```bash
  nomad alloc logs <alloc-id-of-database> mariadb
  ```

### 2. `Volume db_data / piler_store not found`
- **Cause:** Host volumes were not configured or permissions are missing.
- **Fix:** Verify `config/nomad.hcl` specifies `host_volume` paths and ensure `/tmp/piler-nomad/data/*` exists with proper write permissions (`chmod -R 777 /tmp/piler-nomad/data`).

### 3. `SMTP connection refused on port 2525`
- **Cause:** Piler container is still starting up or port 2525 is occupied.
- **Fix:** Ensure port 2525 is free (`lsof -i :2525` or `netstat -tuln | grep 2525`). Check Piler alloc logs:
  ```bash
  nomad alloc logs <alloc-id-of-piler> piler-app
  ```

---

## Deliverable & Screenshots Checklist

Before submitting your final task deliverable:
- [ ] **Nomad UI Screenshot:** Open `http://localhost:4646`, navigate to **Jobs** -> **piler**, and verify all 4 task groups (`database`, `cache`, `tika`, `piler`) show **Running (Healthy)**.
- [ ] **Piler GUI Screenshot:** Open `http://localhost:8080`, log in as `admin@local`, and capture the search dashboard showing the test email sent by `test-email.sh`.
- [ ] **Terminal Output:** Include output from `./scripts/test-email.sh` showing successful SMTP delivery.
