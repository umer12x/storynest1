terraform {
  required_version = ">= 1.5.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "storynest_iac_net" {
  name = var.network_name
}

resource "docker_image" "storynest_nginx" {
  name         = var.web_image
  keep_locally = true
}

resource "docker_container" "storynest_web_iac" {
  name    = var.web_container_name
  image   = docker_image.storynest_nginx.image_id
  restart = "unless-stopped"

  ports {
    internal = 80
    external = var.web_external_port
  }

  networks_advanced {
    name = docker_network.storynest_iac_net.name
  }

  dynamic "volumes" {
    for_each = var.static_web_dir != "" ? [1] : []
    content {
      host_path      = var.static_web_dir
      container_path = "/usr/share/nginx/html"
      read_only      = true
    }
  }
}
