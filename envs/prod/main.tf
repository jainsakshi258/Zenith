locals {
  name = "zenith-prod"
  tags = {
    Application = "zenith-checkout"
    Environment = "prod"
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
  env                        = "prod"
  oidc_provider_arn          = module.eks.oidc_provider_arn
  oidc_provider_url          = module.eks.oidc_issuer_url
  kubernetes_namespace       = "checkout"
  kubernetes_service_account = "checkout"
  tags                       = local.tags
}

resource "aws_ecr_repository" "checkout" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = local.tags
}

resource "aws_ecr_lifecycle_policy" "checkout" {
  repository = aws_ecr_repository.checkout.name
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after seven days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the most recent 100 tagged image versions"
        selection = {
          tagStatus   = "tagged"
          countType   = "imageCountMoreThan"
          countNumber = 100
        }
        action = { type = "expire" }
      }
    ]
  })
}

resource "aws_budgets_budget" "daily" {
  account_id   = data.aws_caller_identity.current.account_id
  name         = "zenith-prod-daily-cost"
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

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]
  tags            = local.tags
}

resource "aws_iam_role" "github_deploy" {
  name = "${local.name}-github-deploy"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_repository}:ref:refs/heads/main",
            "repo:${var.github_repository}:ref:refs/tags/v*"
          ]
        }
      }
    }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy" "github_deploy" {
  name = "${local.name}-github-publish"
  role = aws_iam_role.github_deploy.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:CompleteLayerUpload",
          "ecr:BatchGetImage", "ecr:DescribeImages", "ecr:InitiateLayerUpload", "ecr:PutImage",
          "ecr:UploadLayerPart"
        ]
        Resource = aws_ecr_repository.checkout.arn
      },
      {
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster"]
        Resource = module.eks.cluster_arn
      }
    ]
  })
}

resource "cloudflare_record" "api" {
  zone_id = var.cloudflare_zone_id
  name    = var.api_hostname
  value   = var.origin_hostname
  type    = "CNAME"
  proxied = true
  ttl     = 1
}

resource "cloudflare_ruleset" "managed_waf" {
  zone_id     = var.cloudflare_zone_id
  name        = "Zenith managed WAF"
  description = "Cloudflare managed rules for production checkout."
  kind        = "zone"
  phase       = "http_request_firewall_managed"

  rules {
    action = "execute"
    action_parameters {
      id = "efb7b8c949ac4650a09736fc376e9aee"
    }
    expression = "true"
    enabled    = true
  }
}

resource "cloudflare_custom_hostname" "merchant_demo" {
  zone_id  = var.cloudflare_zone_id
  hostname = var.merchant_hostname

  ssl {
    method = "http"
    type   = "dv"
    settings {
      http2           = "on"
      min_tls_version = "1.2"
      tls13           = "on"
    }
  }
}
