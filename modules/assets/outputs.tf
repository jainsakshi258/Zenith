output "bucket_name" {
  description = "Private asset bucket name."
  value       = aws_s3_bucket.assets.bucket
}

output "bucket_arn" {
  description = "Private asset bucket ARN."
  value       = aws_s3_bucket.assets.arn
}

output "assets_reader_role_arn" {
  description = "IAM role ARN for the EKS service account."
  value       = aws_iam_role.assets_reader.arn
}

output "reader_role_arn" {
  description = "Compatibility alias for the assets-reader IAM role."
  value       = aws_iam_role.assets_reader.arn
}
