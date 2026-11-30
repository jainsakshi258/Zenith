# Security baseline

## Identity and access

- Use GitHub OIDC with short-lived AWS credentials. The production trust policy permits only the configured repository's `main` branch and version tags; configure protected GitHub Environments and restrict who can update those refs.
- CI can push only to the named ECR repository and describe the named EKS cluster. It does not receive Kubernetes admin credentials. Argo CD is the deployer.
- EKS runtime access uses service-account-specific IRSA trust. The asset reader can only list the configured bucket and read its objects.
- Karpenter and the AWS Load Balancer Controller use dedicated IRSA roles. EC2 discovery APIs require broad describe access; Karpenter instance and generated instance-profile creation is limited by this account, cluster ownership, node-pool, EC2NodeClass, and region tags, while termination is restricted to this cluster's tagged instances. Validate these AWS tag conditions against the deployed Karpenter release before production.
- Keep cloud access tokens, database credentials, TLS private keys, and kubeconfigs in AWS Secrets Manager or an approved secret store. Do not put secret values in Terraform variables committed to Git, manifests, CI logs, or Terraform outputs.

## Network and data

- EKS API and nodes use private subnets; the ingress exposes HTTPS/443 only, with an ALB security group restricted to the current Cloudflare proxy ranges. Cloudflare proxies production DNS and applies the managed WAF ruleset. Refresh the published Cloudflare CIDRs before apply. Configure Cloudflare SSL/TLS mode to Full (strict), and pin validated origin certificates on the ALB.
- The demo ALB terminates HTTPS and forwards HTTP to port 8080 inside the private VPC. For a strict end-to-end TLS requirement, add authenticated service-mesh mTLS or TLS to the pod before production; this reference does not claim pod-to-ALB encryption.
- The asset bucket has S3 Block Public Access enabled, bucket-owner-enforced ownership, versioning, and SSE-S3 encryption. IAM is deny-by-default except the narrowly scoped reader policy.
- Staging shares the production AWS account and has no Cloudflare WAF. Do not place real customer data or production credentials in staging.

## Supply chain and response

- CI fails on all Trivy HIGH/CRITICAL findings, including vulnerabilities without a currently available fix; triage must happen before deployment.
- Container tags are immutable in ECR; promotion targets a digest, not a mutable tag. Third-party GitHub Actions in the workflow are pinned to full commit SHAs; review upstream changes before intentionally updating a pinned SHA.
- Protect Terraform state with encryption, versioning, access logging, TLS-only access, narrow IAM, and recovery testing. Keep `.tfplan` files private because they can contain sensitive values.
- Rotate credentials, revoke compromised OIDC roles/tokens, pause production promotion with `PAUSE_PROD_DEPLOYS=true`, preserve audit logs, and use the rollback workflow documented in [ON-CALL.md](ON-CALL.md).

## Remaining production work

This is an assessment scaffold, not a security certification. Replace all `REPLACE_WITH_*` and example domain values, verify Cloudflare entitlements and permission scopes, narrow EC2/Karpenter mutation permissions with tested tag conditions, configure AWS Config/GuardDuty/CloudTrail, enable image signing/admission verification, add automated dependency/action pinning, and test restore/rollback in an isolated account before handling customer traffic.
