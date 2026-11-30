# Nomad Job Specification: Piler Email Archiving Stack
# Deploys MariaDB, Memcached, Tika, and Piler (Core SMTP + Web UI + Search)

variable "datacenter" {
  type        = string
  description = "Target Nomad datacenter"
  default     = "dc1"
}

variable "mysql_password" {
  type        = string
  description = "Database password for Piler user"
  default     = "piler123"
}

variable "piler_hostname" {
  type        = string
  description = "FQDN or hostname for Piler Web UI"
  default     = "localhost"
}

job "piler" {
  datacenters = [var.datacenter]
  type        = "service"

  # ---------------------------------------------------------------------------
  # Task Group: Database (MariaDB)
  # ---------------------------------------------------------------------------
  group "database" {
    count = 1

    volume "db_data" {
      type      = "host"
      source    = "db_data"
      read_only = false
    }

    network {
      mode = "host"
      port "db" {
        static = 3306
      }
    }

    restart {
      attempts = 5
      interval = "5m"
      delay    = "15s"
      mode     = "delay"
    }

    task "mariadb" {
      driver = "docker"

      volume_mount {
        volume      = "db_data"
        destination = "/var/lib/mysql"
        read_only   = false
      }

      config {
        image = "mariadb:10.9.7"
        args = [
          "--character-set-server=utf8mb4",
          "--collation-server=utf8mb4_unicode_ci"
        ]
        ports = ["db"]
      }

      env {
        MYSQL_DATABASE            = "piler"
        MYSQL_USER                = "piler"
        MYSQL_PASSWORD            = var.mysql_password
        MYSQL_RANDOM_ROOT_PASSWORD = "yes"
      }

      resources {
        cpu    = 500
        memory = 512
      }

      service {
        name     = "mysql"
        port     = "db"
        provider = "nomad"

        check {
          name     = "mysql-tcp-alive"
          type     = "tcp"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }

  # ---------------------------------------------------------------------------
  # Task Group: Cache (Memcached)
  # ---------------------------------------------------------------------------
  group "cache" {
    count = 1

    network {
      mode = "host"
      port "memcached" {
        static = 11211
      }
    }

    restart {
      attempts = 3
      interval = "3m"
      delay    = "10s"
      mode     = "delay"
    }

    task "memcached" {
      driver = "docker"

      config {
        image = "memcached:latest"
        args  = ["-m", "64"]
        ports = ["memcached"]
      }

      resources {
        cpu    = 200
        memory = 128
      }

      service {
        name     = "memcached"
        port     = "memcached"
        provider = "nomad"

        check {
          name     = "memcached-tcp-alive"
          type     = "tcp"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }

  # ---------------------------------------------------------------------------
  # Task Group: Text Extraction (Apache Tika)
  # ---------------------------------------------------------------------------
  group "tika" {
    count = 1

    network {
      mode = "host"
      port "tika" {
        static = 9998
      }
    }

    restart {
      attempts = 3
      interval = "3m"
      delay    = "10s"
      mode     = "delay"
    }

    task "tika" {
      driver = "docker"

      config {
        image = "sutoj/tika:latest"
        ports = ["tika"]
      }

      resources {
        cpu    = 500
        memory = 512
      }

      service {
        name     = "tika"
        port     = "tika"
        provider = "nomad"

        check {
          name     = "tika-http-alive"
          type     = "http"
          path     = "/tika"
          interval = "15s"
          timeout  = "3s"
        }
      }
    }
  }

  # ---------------------------------------------------------------------------
  # Task Group: Piler Core & Web GUI
  # ---------------------------------------------------------------------------
  group "piler" {
    count = 1

    volume "piler_store" {
      type      = "host"
      source    = "piler_store"
      read_only = false
    }

    volume "piler_manticore" {
      type      = "host"
      source    = "piler_manticore"
      read_only = false
    }

    network {
      mode = "host"
      port "smtp" {
        static = 2525
      }
      port "http" {
        static = 8080
      }
    }

    restart {
      attempts = 5
      interval = "5m"
      delay    = "20s"
      mode     = "delay"
    }

    task "piler-app" {
      driver = "docker"

      volume_mount {
        volume      = "piler_store"
        destination = "/var/piler/store"
        read_only   = false
      }

      volume_mount {
        volume      = "piler_manticore"
        destination = "/var/piler/manticore"
        read_only   = false
      }

      config {
        image = "sutoj/piler:1.4.4"
        ports = ["smtp", "http"]
        port_map {
          smtp = 25
          http = 80
        }
      }

      # Template to inject discovery endpoints & secrets securely
      template {
        data = <<EOF
# Service discovery via Nomad or local fallback
MYSQL_HOSTNAME={{ range nomadService "mysql" }}{{ .Address }}{{ else }}127.0.0.1{{ end }}
MYSQL_DATABASE=piler
MYSQL_USER=piler
MYSQL_PASSWORD={{ with nomadVar "nomad/jobs/piler" }}{{ .mysql_password }}{{ else }}{{ env "NOMAD_VAR_mysql_password" | default "piler123" }}{{ end }}
MEMCACHED_HOSTNAME={{ range nomadService "memcached" }}{{ .Address }}{{ else }}127.0.0.1{{ end }}
TIKA_HOSTNAME={{ range nomadService "tika" }}{{ .Address }}{{ else }}127.0.0.1{{ end }}
PILER_HOSTNAME={{ env "NOMAD_VAR_piler_hostname" | default "localhost" }}
RT=1
EOF
        destination = "secrets/piler.env"
        env         = true
      }

      resources {
        cpu    = 1000
        memory = 1024
      }

      service {
        name     = "piler-smtp"
        port     = "smtp"
        provider = "nomad"

        check {
          name     = "smtp-port-alive"
          type     = "tcp"
          interval = "15s"
          timeout  = "3s"
        }
      }

      service {
        name     = "piler-web"
        port     = "http"
        provider = "nomad"

        check {
          name     = "web-gui-alive"
          type     = "http"
          path     = "/"
          interval = "20s"
          timeout  = "5s"
        }
      }
    }
  }
}
