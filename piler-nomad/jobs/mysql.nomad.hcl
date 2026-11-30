# Nomad Job: MariaDB for Piler
# Can be deployed individually if running multi-job architecture

job "mysql" {
  datacenters = ["dc1"]
  type        = "service"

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
        MYSQL_PASSWORD            = "piler123"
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
          name     = "mysql-check"
          type     = "tcp"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }
}
