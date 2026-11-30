output "bucket_name" {
  description = "Private asset bucket name."
  value       = aws_s3_bucket.assets.bucket
}

output "bucket_arn" {
  description = "Private asset bucket ARN."
  value       = aws_s3_bucket.assets.arn
}

output "reader_role_arn" {
  description = "IRSA role ARN for the checkout service account."
  value       = aws_iam_role.assets_reader.arn
}
