locals {
  name = "zenith-staging"
  tags = {
    Application = "zenith-checkout"
    Environment = "staging"
    ManagedBy   = "terraform"
    Owner       = "platform"
  }
}

data "aws_caller_identity" "current" {}

module "network" {
  source                  = "../../modules/network"
  name                    = local.name
  vpc_cidr                = var.vpc_cidr
  availability_zone_count = var.availability_zone_count
  public_subnet_cidrs     = var.public_subnet_cidrs
  private_subnet_cidrs    = var.private_subnet_cidrs
  nat_gateway_count       = var.nat_gateway_count
  cloudflare_ipv4_cidrs   = var.cloudflare_ipv4_cidrs
  cloudflare_ipv6_cidrs   = var.cloudflare_ipv6_cidrs
  tags                    = local.tags
}

module "eks" {
  source              = "../../modules/eks"
  name                = local.name
  aws_region          = var.aws_region
  kubernetes_version  = var.kubernetes_version
  private_subnet_ids  = module.network.private_subnet_ids
  node_instance_types = var.node_instance_types
  node_min_size       = var.node_min_size
  node_desired_size   = var.node_desired_size
  node_max_size       = var.node_max_size
  node_disk_size      = var.node_disk_size
  tags                = local.tags
}

module "assets" {
  source                     = "../../modules/assets"
  bucket_name                = var.assets_bucket_name
  env                        = "staging"
  oidc_provider_arn          = module.eks.oidc_provider_arn
  oidc_provider_url          = module.eks.oidc_issuer_url
  kubernetes_namespace       = "checkout"
  kubernetes_service_account = "checkout"
  tags                       = local.tags
}

data "aws_ecr_repository" "shared" {
  name = var.shared_ecr_repository_name
}

resource "aws_budgets_budget" "daily" {
  account_id   = data.aws_caller_identity.current.account_id
  name         = "zenith-staging-daily-cost"
  budget_type  = "COST"
  time_unit    = "DAILY"
  limit_amount = tostring(var.daily_budget_usd)
  limit_unit   = "USD"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = var.daily_budget_usd
    threshold_type             = "ABSOLUTE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}

resource "cloudflare_record" "api" {
  zone_id = var.cloudflare_zone_id
  name    = var.api_hostname
  value   = var.origin_hostname
  type    = "CNAME"
  proxied = true
  ttl     = 1
}
