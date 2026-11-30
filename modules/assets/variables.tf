variable "bucket_name" {
  description = "Globally unique S3 bucket name for private checkout assets."
  type        = string
}

variable "env" {
  description = "Environment name used in resource names and tags."
  type        = string
}

variable "oidc_provider_arn" {
  description = "IAM OIDC provider ARN for the EKS cluster."
  type        = string
}

variable "oidc_issuer_url" {
  description = "EKS OIDC issuer URL without the https:// prefix."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace allowed to assume the reader role."
  type        = string
  default     = "checkout"
}

variable "service_account_name" {
  description = "Kubernetes service account allowed to assume the reader role."
  type        = string
  default     = "checkout"
}

variable "tags" {
  description = "Tags applied to supported resources."
  type        = map(string)
  default     = {}
}
