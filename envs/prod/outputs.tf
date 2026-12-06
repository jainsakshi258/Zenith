output "cluster_name" {
  value = module.eks.cluster_name
}

output "assets_bucket" {
  value = module.assets.bucket_name
}

output "assets_reader_role_arn" {
  value = module.assets.assets_reader_role_arn
}

output "ecr_repository_url" {
  value = aws_ecr_repository.checkout.repository_url
}

output "github_deploy_role_arn" {
  value = aws_iam_role.github_deploy.arn
}

output "karpenter_controller_role_arn" {
  value = module.eks.karpenter_controller_role_arn
}

output "load_balancer_controller_role_arn" {
  value = module.eks.load_balancer_controller_role_arn
}

output "cloudflare_alb_security_group_id" {
  value = module.network.cloudflare_alb_security_group_id
}
