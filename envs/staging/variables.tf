variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "kubernetes_version" {
  type    = string
  default = "1.34"
}

variable "vpc_cidr" {
  type = string
}

variable "availability_zone_count" {
  type    = number
  default = 3
}

variable "public_subnet_cidrs" {
  type = list(string)
}

variable "private_subnet_cidrs" {
  type = list(string)
}

variable "cloudflare_ipv4_cidrs" {
  description = "Current proxy ranges from https://www.cloudflare.com/ips-v4."
  type        = list(string)
}

variable "cloudflare_ipv6_cidrs" {
  description = "Current proxy ranges from https://www.cloudflare.com/ips-v6."
  type        = list(string)
}

variable "nat_gateway_count" {
  type    = number
  default = 1
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_min_size" {
  type    = number
  default = 2
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 4
}

variable "node_disk_size" {
  type    = number
  default = 30
}

variable "assets_bucket_name" {
  type = string
}

variable "shared_ecr_repository_name" {
  type    = string
  default = "zenith-checkout"
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token with zone DNS edit permissions."
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  type = string
}

variable "api_hostname" {
  description = "DNS label within the zone, for example staging-checkout."
  type        = string
}

variable "origin_hostname" {
  description = "DNS name of the staging ALB origin."
  type        = string
}

variable "postgres_secret_arn" {
  description = "Optional Secrets Manager ARN for a future Postgres deployment; this assessment does not provision Postgres."
  type        = string
  default     = null
}

variable "daily_budget_usd" {
  description = "Daily AWS actual-spend alert threshold. Billing data can be delayed."
  type        = number
  default     = 150
}

variable "budget_alert_email" {
  description = "On-call email address subscribed to the daily AWS Budget alert."
  type        = string
}
