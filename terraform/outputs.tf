output "network_id" {
  value = docker_network.storynest_iac_net.id
}

output "container_id" {
  value = docker_container.storynest_web_iac.id
}

output "web_endpoint" {
  value = "http://localhost:${var.web_external_port}"
}
