# Nomad Job: Apache Tika for Piler Document Parsing

job "tika" {
  datacenters = ["dc1"]
  type        = "service"

  group "tika" {
    count = 1

    network {
      mode = "host"
      port "tika" {
        static = 9998
      }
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
          name     = "tika-check"
          type     = "http"
          path     = "/tika"
          interval = "15s"
          timeout  = "3s"
        }
      }
    }
  }
}
