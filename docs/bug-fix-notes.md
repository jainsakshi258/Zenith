# Assessment bug-fix notes

## Terraform asset module

| Defect in supplied snippet | Effect | Correction in this implementation |
|---|---|---|
| `aws_iam_role_policy.assets_read` references `aws_iam_role.reader.id`, but only `aws_iam_role.assets_reader` is declared. | Terraform cannot resolve the undeclared resource reference. | Attach the policy to `aws_iam_role.assets_reader.id`. |
| `aws_s3_bucket.assets` sets `acl = "public-read"`. | Exposes objects publicly and conflicts with a private asset-bucket design. | Remove the ACL, enforce `BucketOwnerEnforced`, and block/ignore/restrict all public access. |
| Inline policy grants `s3:*` on `*`. | A compromised workload can mutate or delete unrelated buckets and objects. | Grant only `s3:GetObject` and `s3:GetObjectVersion` on this bucket's objects plus `s3:ListBucket` on this bucket ARN. |
| The shown `data.aws_iam_policy_document.irsa` reference has no corresponding data declaration. | The trust policy is undeclared, so Terraform cannot generate the role assume-policy. | Define the IRSA trust document explicitly and constrain it to the EKS OIDC provider. |
| The IRSA trust is not constrained to a Kubernetes service account. | Any workload able to obtain a token from the OIDC provider could assume the role. | Add `StringEquals` conditions for both `${issuer}:aud = sts.amazonaws.com` and `${issuer}:sub = system:serviceaccount:<namespace>:<service-account>`. |

`modules/assets` is the corrected implementation. S3 bucket names remain caller-provided because they must be globally unique. The module does not publish an ACL, bucket-owner-enforced ownership makes ACLs unavailable by design, and encryption uses AWS KMS with bucket-key support. The module also retains server-side encryption, object versioning, and a bucket-policy denial for insecure transport.

## Pipeline debug: root causes and dependency

The assessment supplied these three errors (they are input evidence, not logs from a live GitHub Actions run):

```text
Run docker build -t $ECR_REGISTRY/$ECR_REPO:$IMAGE_TAG .
  ERROR: failed to solve: failed to read dockerfile:
  open Dockerfile: no such file or directory

Run trivy image --exit-code 1 --severity HIGH,CRITICAL \
    $ECR_REGISTRY/$ECR_REPO:$IMAGE_TAG
  FATAL image not found in local store

Run aws ecr get-login-password --region $AWS_REGION | \
    docker login --username AWS --password-stdin $ECR_REGISTRY
  Error: The security token included in the request is expired.
```

1. **Build context/Dockerfile path is a root cause.** The Docker client is running from a directory/build context that does not contain `Dockerfile`. Build from the repository root with `docker build --file ./Dockerfile .`.
2. **The Trivy "image not found" message is a consequence, not another root cause.** The failed build never created the local image that Trivy was asked to scan. Fixing only the scanner command or adding registry login does not create that image; fix the build context first, then scan the locally built image.
3. **Expired AWS credentials are the second independent root cause.** The ECR login command receives an expired session token (or credentials derived from an expired session). Replace static/expired credentials with GitHub OIDC via `aws-actions/configure-aws-credentials`, then obtain the ECR password and log in immediately before pushing. Logging into ECR does not repair the missing Dockerfile, and fixing the Dockerfile does not refresh AWS credentials.

The corrected workflow builds at the repository root, scans the exact local image, then assumes the publish role with OIDC, logs in, and pushes that already-scanned image. This order prevents both the image-not-found cascade and the expired-token failure mode.
