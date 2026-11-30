# Nomad Job: Memcached for Piler

job "memcached" {
  datacenters = ["dc1"]
  type        = "service"

  group "cache" {
    count = 1

    network {
      mode = "host"
      port "memcached" {
        static = 11211
      }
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
          name     = "memcached-check"
          type     = "tcp"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }
}
