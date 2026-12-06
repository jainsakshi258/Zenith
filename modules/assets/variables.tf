variable "bucket_name" {
  description = "Globally unique name of the private S3 assets bucket."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "Bucket name must be a valid, globally unique S3 bucket name."
  }
}

variable "env" {
  description = "Deployment environment, e.g. dev, staging, or prod."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the EKS cluster OIDC provider."
  type        = string
}

variable "oidc_provider_url" {
  description = "EKS OIDC issuer URL without https://."
  type        = string
}

variable "kubernetes_namespace" {
  description = "Kubernetes namespace containing the service account."
  type        = string
  default     = "checkout"
}

variable "kubernetes_service_account" {
  description = "Kubernetes service account that may assume the assets-reader IAM role."
  type        = string
  default     = "checkout"
}

variable "tags" {
  description = "Tags applied to supported resources."
  type        = map(string)
  default     = {}
}
