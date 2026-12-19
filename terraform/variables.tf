variable "network_name" {
  description = "Docker bridge network provisioned by Terraform for StoryNest"
  type        = string
  default     = "storynest-tf-net"
}

variable "web_image" {
  description = "Container image for the StoryNest Web gateway"
  type        = string
  default     = "storynest-web:latest"
}

variable "web_container_name" {
  description = "Name of the Terraform-managed StoryNest web container"
  type        = string
  default     = "storynest-web-tf"
}

variable "web_external_port" {
  description = "Host port exposed by the Terraform-managed web container"
  type        = number
  default     = 8088
}

variable "static_web_dir" {
  description = "Optional host static directory mount"
  type        = string
  default     = ""
}
