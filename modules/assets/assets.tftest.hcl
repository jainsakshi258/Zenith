mock_provider "aws" {}

run "private_bucket_and_lease_scoped_irsa" {
  override_data {
    target = data.aws_iam_policy_document.irsa
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect = "Allow"
          Action = "sts:AssumeRoleWithWebIdentity"
          Principal = {
            Federated = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE"
          }
          Condition = {
            StringEquals = {
              "oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE:aud" = "sts.amazonaws.com"
              "oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE:sub" = "system:serviceaccount:checkout:checkout"
            }
          }
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.assets_require_tls
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Action    = "s3:*"
          Resource  = ["arn:aws:s3:::test-checkout-assets", "arn:aws:s3:::test-checkout-assets/*"]
          Principal = "*"
          Condition = {
            Bool = {
              "aws:SecureTransport" = "false"
            }
          }
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.assets_read
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect   = "Allow"
            Action   = ["s3:GetObject", "s3:GetObjectVersion"]
            Resource = "arn:aws:s3:::test-checkout-assets/*"
          },
          {
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = "arn:aws:s3:::test-checkout-assets"
          }
        ]
      })
    }
  }

  variables {
    bucket_name                = "test-checkout-assets"
    env                        = "test"
    oidc_provider_arn          = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE"
    oidc_provider_url          = "oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE"
    kubernetes_namespace       = "checkout"
    kubernetes_service_account = "checkout"
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.assets.block_public_acls == true
    error_message = "The bucket ACL public access block must be enabled."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.assets.block_public_policy == true
    error_message = "The bucket policy public access block must be enabled."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.assets.ignore_public_acls == true
    error_message = "Existing public ACLs must be ignored."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.assets.restrict_public_buckets == true
    error_message = "Public bucket policies must be restricted."
  }

  assert {
    condition     = length(aws_s3_bucket_ownership_controls.assets.rule) == 1 && tolist(aws_s3_bucket_ownership_controls.assets.rule)[0].object_ownership == "BucketOwnerEnforced"
    error_message = "Bucket ownership must be enforced for ACL safety."
  }

  assert {
    condition     = aws_s3_bucket_versioning.assets.versioning_configuration[0].status == "Enabled"
    error_message = "Bucket versioning must be enabled."
  }

  assert {
    condition     = length(aws_s3_bucket_server_side_encryption_configuration.assets.rule) == 1 && tolist(tolist(aws_s3_bucket_server_side_encryption_configuration.assets.rule)[0].apply_server_side_encryption_by_default)[0].sse_algorithm == "aws:kms"
    error_message = "Bucket encryption must use AWS KMS."
  }

  assert {
    condition     = aws_iam_role.assets_reader.name == "test-assets-reader"
    error_message = "The IRSA role must use the declared assets_reader resource."
  }

  assert {
    condition     = strcontains(data.aws_iam_policy_document.irsa.json, "system:serviceaccount:checkout:checkout")
    error_message = "The IRSA trust policy must contain the exact checkout service-account subject."
  }

  assert {
    condition     = strcontains(data.aws_iam_policy_document.irsa.json, "sts.amazonaws.com")
    error_message = "The IRSA trust policy must contain the sts.amazonaws.com audience."
  }

  assert {
    condition     = strcontains(data.aws_iam_policy_document.assets_read.json, "s3:GetObject")
    error_message = "The workload policy must allow object reads."
  }

  assert {
    condition     = strcontains(data.aws_iam_policy_document.assets_read.json, "s3:ListBucket")
    error_message = "The workload policy must allow bucket listing."
  }

  assert {
    condition     = !strcontains(data.aws_iam_policy_document.assets_read.json, "s3:*")
    error_message = "The workload policy must not grant s3:*."
  }
}
