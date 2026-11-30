# HashiCorp Nomad client configuration for running MailPiler locally in dev mode.
# Enables the Docker driver with bind mounts and defines host volumes for persistent state.

name       = "piler-dev-node"
datacenter = "dc1"
data_dir   = "/opt/piler-nomad/nomad-data"

client {
  enabled = true

  # Host volumes map persistent host directories into Nomad tasks.
  # Create these directories first (handled automatically by scripts/start-nomad.sh).
  host_volume "piler_mysql" {
    path      = "/opt/piler-nomad/data/mysql"
    read_only = false
  }

  host_volume "piler_manticore" {
    path      = "/opt/piler-nomad/data/manticore"
    read_only = false
  }

  host_volume "piler_var" {
    path      = "/opt/piler-nomad/data/piler-var"
    read_only = false
  }

  host_volume "piler_etc" {
    path      = "/opt/piler-nomad/data/piler-etc"
    read_only = false
  }
}

plugin "docker" {
  config {
    allow_privileged = false

    # Allow mounting rendered Nomad template files (e.g. manticore.conf) into containers.
    volumes {
      enabled = true
    }
  }
}
