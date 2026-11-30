variable "name" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "availability_zone_count" {
  type = number
}

variable "public_subnet_cidrs" {
  type = list(string)
}

variable "private_subnet_cidrs" {
  type = list(string)
}

variable "nat_gateway_count" {
  description = "Production uses one NAT per AZ; staging may share one to reduce cost."
  type        = number

  validation {
    condition     = var.nat_gateway_count >= 1 && var.nat_gateway_count <= var.availability_zone_count
    error_message = "nat_gateway_count must be between one and availability_zone_count."
  }
}

variable "cloudflare_ipv4_cidrs" {
  description = "Current Cloudflare proxy IPv4 ranges allowed to reach the HTTPS ALB."
  type        = list(string)
}

variable "cloudflare_ipv6_cidrs" {
  description = "Current Cloudflare proxy IPv6 ranges allowed to reach the HTTPS ALB."
  type        = list(string)
}

variable "tags" {
  type    = map(string)
  default = {}
}
