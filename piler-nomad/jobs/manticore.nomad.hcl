# Nomad Job: Manticore Search Engine for Piler

job "manticore" {
  datacenters = ["dc1"]
  type        = "service"

  group "search" {
    count = 1

    volume "piler_manticore" {
      type      = "host"
      source    = "piler_manticore"
      read_only = false
    }

    network {
      mode = "host"
      port "sql" {
        static = 9306
      }
      port "http" {
        static = 9308
      }
    }

    task "manticore" {
      driver = "docker"

      volume_mount {
        volume      = "piler_manticore"
        destination = "/var/lib/manticore"
        read_only   = false
      }

      config {
        image = "manticoresearch/manticore:latest"
        ports = ["sql", "http"]
      }

      resources {
        cpu    = 500
        memory = 512
      }

      service {
        name     = "manticore"
        port     = "sql"
        provider = "nomad"

        check {
          name     = "manticore-sql-check"
          type     = "tcp"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }
}
