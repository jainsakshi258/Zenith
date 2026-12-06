# Zenith AI checkout platform assessment

This repository implements the assessment as a local, reviewable reference. It is not a deployed AWS/Cloudflare environment. Account IDs, domains, hosted state buckets, certificates, and GitHub repository settings are intentionally placeholders; no credentials or private keys belong in this repository.

## What is included

- `modules/assets`: private, versioned, encrypted S3 bucket and a narrowly scoped EKS IRSA reader role.
- `modules/network` and `modules/eks`: isolated VPCs, multi-AZ EKS managed node groups, EKS OIDC, Karpenter roles/queue, and the AWS Load Balancer Controller role.
- `envs/prod` and `envs/staging`: separate remote state keys and environment configurations. Staging uses a separate VPC in the same AWS account, smaller nodes, one shared NAT gateway, the production ECR repository, Cloudflare DNS without WAF, and its own private assets bucket.
- `.github/workflows/ci.yml`: unit tests, container build, Trivy gate, GitHub OIDC/ECR publishing, staging promotion + health gate, then production approval + health gate.
- `deploy/argocd`: app-of-apps root and per-cluster ApplicationSets for checkout and platform controllers.
- `deploy/k8s`: HTTPS-only ALB ingress, `/healthz`, Argo Rollouts canary, health analysis, Karpenter node pools, and environment overlays.
- `app/` and `Dockerfile`: dependency-free HTTP demo service in a non-root Alpine image, with refreshed OS packages and a container health check.
- `SECURITY.md`, `ON-CALL.md`, `COST_NOTES.md`, `dashboards.md`, and `docs/bug-fix-notes.md`: operational decisions and assessment-specific findings.

## Key Decisions

1. **Separate staging VPC instead of a second AWS account.** This reduces setup overhead and still avoids overlapping production/staging CIDRs and most network-level blast radius. It does not isolate IAM, billing, quotas, or account-level control-plane risk; a real production platform should put staging in a separate account.
2. **Private EKS API and nodes; public ALB only.** This narrows the attack surface and lets Argo CD reconcile from inside each cluster. Initial cluster access and emergency administration require a controlled private-network path; CI does not need cluster-admin credentials.
3. **Karpenter plus a small managed node group.** The managed group provides reliable bootstrap/system capacity; Karpenter handles workload scale-out and consolidation. This is more operationally complex than one autoscaler and needs careful disruption budgets and capacity limits.
4. **One immutable ECR repository shared across environments.** It avoids duplicate image storage and ensures staging and production promote the same digest. It couples environments to one account/region and requires strict repository IAM and retention.
5. **Cloudflare DNS/proxy in both environments, WAF only in production.** This preserves the production edge path in staging while limiting WAF cost and tuning noise. Staging consequently has weaker L7 protection and is not a production security boundary.
6. **GitOps owns Kubernetes state; CI only publishes and changes the desired image digest.** This avoids long-lived cluster credentials in GitHub and makes rollback a Git change. A GitHub Environment approval and external health URL are required to promote.
7. **Postgres is deliberately not provisioned.** `postgres_secret_arn` is only a future integration point; the runbook describes a proposed backup/restore plan without pretending a database exists.

## Honest scope and mocks

The following items are intentional assessment-time boundaries, not deployed production services:

| Item | Honest status | Ship next |
|---|---|---|
| AWS infrastructure | Terraform modules and environment configurations are implemented and locally validated, but no AWS account, state bucket, or cluster was provisioned. | Supply short-lived AWS credentials and a secured S3 backend, then run plan/apply in a real account and verify every provider resource. |
| Cloudflare edge | WAF, DNS, origin, and certificate values are examples or placeholders; no zone or TLS resource was created. | Supply real zone IDs, API credentials, DNS names, and ACM/Cloudflare certificates, then test origin routing and WAF behavior. |
| Checkout service | The HTTP app is real and runnable, but it is a dependency-free demo implementation rather than the checkout business system. | Replace it with the real checkout service, database integration, metrics, tracing, and end-to-end test suite. |
| Argo CD and deployments | Application and ApplicationSet manifests are real Kubernetes resources, but no cluster or live Argo CD instance reconciled them. | Bootstrap Argo CD in real clusters, register environment-labeled clusters, replace placeholders, and run staged canary/rollback drills. |
| GitHub Actions and promotion | CI workflow, Trivy gate, and promotion scripts are real, but AWS/ECR variables and protected environments are not configured; no live publish or deployment occurred. | Configure OIDC, ECR, protected environments, health URLs, and reviewers, then run a real publish and promotion with rollback verification. |
| Database and migration | PostgreSQL is not provisioned and no restore/backup was tested in AWS. | Provision a managed database with secrets, backup, monitoring, restore drills, and an expand/contract migration flow. |

No placeholder is presented as deployed infrastructure. The local checks demonstrate syntax and behavior only; cloud, DNS, database, ECR, and live GitOps outcomes require the real external configuration described above.

## Prerequisites and one-time setup

1. Create a private, versioned, encrypted S3 bucket for Terraform state with public access blocked and TLS-only bucket policy. The backend bucket must exist before `terraform init`; use separate state keys shown in `envs/{prod,staging}/backend.hcl.example`. S3 native state locking (`use_lockfile`) requires Terraform 1.10 or later.
2. Use an AWS identity permitted to create the listed VPC/EKS/IAM/S3/ECR resources and to access the remote state bucket. Configure AWS credentials with a short-lived role/profile outside this repository.
3. Create a Cloudflare API token with zone DNS edit permissions; production additionally needs managed WAF ruleset and Custom Hostnames/SaaS permissions. Export it as `TF_VAR_cloudflare_api_token` in the shell that runs Terraform. Never write it into a committed tfvars file.
4. Copy each `terraform.tfvars.example` to an untracked `terraform.tfvars`; supply globally unique bucket names, real zone IDs, repository owner/name, origin DNS names, and non-overlapping CIDRs.
5. Replace `YOUR_GITHUB_OWNER/YOUR_REPOSITORY` in Argo CD manifests. Configure GitHub repository variables `AWS_REGION`, `ECR_REPOSITORY`, `AWS_PUBLISH_ROLE_ARN`, `STAGING_HEALTH_URL`, and `PROD_HEALTH_URL` (base HTTPS URLs without a trailing slash). Configure protected GitHub Environments named `staging` and `production`; add required reviewers to both (at least one reviewer for production). Allow the approved deployment workflow's `GITHUB_TOKEN` to write the GitOps commit to `main` (or adapt promotion to a PR workflow if direct writes are prohibited). Set repository variable `PAUSE_PROD_DEPLOYS=true` to pause production promotion.
6. Configure cluster access entries/Argo CD cluster credentials, label each registered Argo CD cluster with `environment=staging` or `environment=prod`, register the public Karpenter OCI Helm repository with OCI enabled, install Argo CD, and bootstrap its root application from `deploy/argocd/root.yaml`.
7. Refresh the Cloudflare IPv4/IPv6 lists in both example tfvars files from the official endpoints ([IPv4](https://www.cloudflare.com/ips-v4), [IPv6](https://www.cloudflare.com/ips-v6)) before applying. After Terraform creates the clusters and role ARNs, replace the `REPLACE_WITH_*` values in `deploy/k8s/base/ingress.yaml` (including `terraform output -raw cloudflare_alb_security_group_id`), `deploy/k8s/base/serviceaccount.yaml`, `deploy/k8s/overlays/{prod,staging}/karpenter.yaml`, and `deploy/argocd/platform/{prod,staging}`. Keep the `topology.kubernetes.io/region` tag in each NodeClass aligned with `aws_region` in that environment. Supply an ACM certificate ARN before syncing the ingress. Bootstrap the platform controllers and checkout app through Argo CD; once the ingress creates its ALB, update `origin_hostname` to that ALB DNS name and re-apply Terraform to point Cloudflare at the real origin. Replace example hostnames with your actual Cloudflare names. A real Cloudflare-for-SaaS hostname remains pending until its ownership and certificate validation records are published.

No AWS or Cloudflare credentials or real state bucket were available during local validation. Terraform v1.17.2 is installed locally; backend-disabled initialization, formatting, and prod/staging validation pass. A real plan/apply remains blocked by missing credentials and the placeholder bucket. The first push triggered [Actions run #1](https://github.com/jainsakshi258/Zenith/actions/runs/47405727324), which failed before tests because `trivy-action@v0.28.0` referenced unavailable nested `setup-trivy@v0.2.1`. That pin was fixed in commit `ac676cc`. [Runs #2](https://github.com/jainsakshi258/Zenith/actions/runs/47414344327) and [#3](https://github.com/jainsakshi258/Zenith/actions/runs/47418576698) passed build, tests, image scan, and artifact upload, then stopped at the publish guard because repository Actions variables `ECR_REPOSITORY`, `AWS_REGION`, and `AWS_PUBLISH_ROLE_ARN` are not configured. Commit `ce78f0c` updated the checkout, Python setup, and artifact actions to Node 24; run #3 completed without the earlier deprecation warnings. No AWS publishing or deployment is claimed.

## Terraform commands

Run these commands from PowerShell. First provision and secure the remote state bucket separately; the backend files are examples, not a bucket bootstrap.

```powershell
# Configure the prod backend and real variables. These local files are ignored by Git.
Copy-Item envs/prod/backend.hcl.example envs/prod/backend.hcl
Copy-Item envs/prod/terraform.tfvars.example envs/prod/terraform.tfvars
# Edit the two copied files and set TF_VAR_cloudflare_api_token securely.
terraform -chdir=envs/prod init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform -chdir=envs/prod validate
terraform -chdir=envs/prod plan -var-file=terraform.tfvars -out=../../artifacts/prod.tfplan
terraform -chdir=envs/prod show -no-color ../../artifacts/prod.tfplan > artifacts/prod.plan.txt
terraform -chdir=envs/prod apply ../../artifacts/prod.tfplan

# Staging uses a distinct state key/VPC and reads the production ECR repository.
Copy-Item envs/staging/backend.hcl.example envs/staging/backend.hcl
Copy-Item envs/staging/terraform.tfvars.example envs/staging/terraform.tfvars
# Edit the copied files and set TF_VAR_cloudflare_api_token securely.
terraform -chdir=envs/staging init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform -chdir=envs/staging validate
terraform -chdir=envs/staging plan -var-file=terraform.tfvars -out=../../artifacts/staging.tfplan
terraform -chdir=envs/staging show -no-color ../../artifacts/staging.tfplan > artifacts/staging.plan.txt
terraform -chdir=envs/staging apply ../../artifacts/staging.tfplan
```

`artifacts/*.tfplan` may contain sensitive values: keep both saved plans and rendered plans private, do not commit them, and expire them after use. Terraform v1.17.2 is installed; backend-disabled initialization, formatting, and both environment validations passed. The saved [isolated assets-module plan](artifacts/assets-plan.txt) proves the corrected IRSA/public-access/IAM resources generate a valid plan: `Plan: 8 to add, 0 to change, 0 to destroy`. It uses dummy OIDC values and `-refresh=false`, and is not a real AWS environment plan. No AWS credentials, Cloudflare token, or real backend are configured, so credentialed prod/staging plans cannot be produced here. See [docs/validation-log.md](docs/validation-log.md) for exact command results and blocker logs.

## Deliverables checklist

- [x] Public GitHub repository and incremental commit history.
- [x] Production and staging Terraform modules, variables, remote-state examples, and environment compositions.
- [x] Isolated assets-module plan evidence and environment plan-status record in `artifacts/`.
- [x] Documented Terraform assets-module defects and pipeline root-cause analysis in `docs/bug-fix-notes.md`.
- [x] GitHub Actions CI/promotions, Argo CD app-of-apps manifests, Kustomize overlays, and Argo Rollouts.
- [x] Containerized demo service with `/healthz`.
- [x] README Key Decisions, security, on-call, cost, and observability documentation.
- [ ] Pipeline-run screenshots and live staging URL: optional deliverables not available until credentials and environments are configured.

## CI artifact and promotion flow

1. Pull requests and pushes to `main` run Python unit tests, build the root-context `Dockerfile`, and scan the local image. HIGH/CRITICAL findings fail the workflow. The verification job has no `id-token: write` permission.
2. The verification job saves the scanned Docker image as a one-day GitHub Actions artifact. Only main/tag push events download that artifact into a separate publish job, request a short-lived AWS role via OIDC, and push immutable SHA and (for `vMAJOR.MINOR.PATCH`) SemVer tags. The publisher loads the artifact; it does not rebuild. ECR returns the image digest.
3. The protected `staging` Environment gates a commit of that digest to the staging Kustomize overlay. Argo CD syncs the commit; the workflow then polls `STAGING_HEALTH_URL/healthz`. Production cannot run if this job fails.
4. The protected `production` Environment gates the same digest promotion. The job updates the prod overlay and checks `PROD_HEALTH_URL/healthz`; a failed health check Git-reverts the promotion commit when a previous known-good digest exists. If no known-good digest was bootstrapped, the job reports that condition rather than reverting to a fake image.
5. `PAUSE_PROD_DEPLOYS=true` (or `workflow_dispatch` input `pause_prod_deploy=true`) skips production while retaining the staging result. Promotion commits change only ignored deployment/docs paths and are excluded from the build trigger to avoid recursive builds.

For manual rollback after a verified previous digest is selected:

```powershell
pwsh ./scripts/rollback.ps1 -Environment prod -Digest sha256:PUT_64_LOWERCASE_HEX_DIGEST_HERE
```

The script updates the Argo CD target, creates a Git commit, and pushes it; Argo CD then reconciles the prior image. It deliberately refuses a tag-only rollback.

## Technical deep-dive answers

**Q1 — External hostnames fail but ClusterIP DNS works:** cluster DNS and east-west routing are working. Investigate pod egress routing, private-subnet default routes, NAT/SNAT, security groups, NACLs, NetworkPolicy, and proxy or service-mesh egress. Test an external IP before DNS (`curl` or `nc` to 1.1.1.1:443); an external IP failure points to routing/firewall/egress, while an IP success with hostname failure points back to DNS.

**Q2 — Overlapping VPC CIDRs:** two VPCs using intersecting private ranges cannot be routed unambiguously through peering or Transit Gateway. Prefer a non-overlapping CIDR plan or re-address the smaller/easier VPC; use centralized AWS VPC IPAM. If re-addressing is impractical, narrowly scope PrivateLink or private NAT/translation and accept the added cost and operational complexity.

**Q3 — Rollback after a NOT NULL migration:** use expand/migrate/contract. Make the column nullable or give it a safe default, backfill existing rows, deploy dual-compatible code, and enforce `NOT NULL` only after every old reader/writer is safe. Roll back the application image and preserve the backward-compatible schema; use `DROP NOT NULL` or add a valid default only as a temporary compatibility fix if the old code would otherwise fail inserts.

**Q4 — Logging architecture:** direct pod-to-central-server shipping couples application availability to the logging backend and causes credential, retry, buffering, and fan-out problems. Prefer writing structured logs to stdout/stderr and collecting them with a node-level Fluent Bit, Vector, or OTel Collector agent. Use an aggregator when filtering, enrichment, redaction, multi-sink routing, or centralized buffering is needed; it can be skipped for a small environment that has a reliable managed ingestion path.

**Q5 — Cluster Autoscaler and Karpenter:** do not let both manage the same capacity. Cluster Autoscaler is appropriate for mature fixed ASG/managed-node-group environments with predictable demand. Karpenter is better for heterogeneous, variable application workloads because it provisions right-sized EC2 capacity and consolidates underutilized nodes. Karpenter is a poor fit for very small stable clusters, rigid governance/AMI constraints, highly eviction-sensitive stateful workloads without good PDBs, or teams unable to operate NodePools and disruption budgets.

**Q6 — Moving staging to a second cloud:** change cloud-specific infrastructure, identity, and managed-service integration, but keep the application/container, Kubernetes manifests, GitOps flow, release approvals, OTel/SLO contract, immutable digest promotion, and rollback semantics consistent. Provider-specific Terraform should provision the target network, Kubernetes cluster, registry, secret store, ingress, and workload identity. Test functional and performance parity, registry parity, DNS/TLS, and DR/secret recovery before cutover.

A longer, interview-oriented version of Q1–Q6 is in [docs/technical-questions.md](docs/technical-questions.md).

## Optional technical questions (three)

**Q1 — External network access fails, but ClusterIP DNS works (not DNS):** inspect egress routing and policy, not name resolution. Common causes are missing/failed NAT routes for private subnets, restrictive NetworkPolicy/security-group egress, or missing proxy configuration. Test the pod's route, TCP connect, and NAT/flow logs separately.

**Q2 — Overlapping VPC CIDRs:** two VPCs with intersecting IP ranges cannot be routed unambiguously over peering/TGW/VPN. The cheapest durable fix is usually to allocate non-overlapping CIDRs before connecting them. If renumbering is impossible, use a narrowly scoped NAT/proxy translation boundary; it adds operational complexity and should not be the default.

**Q3 — Rollback after adding a NOT NULL column:** use expand/contract. Add the column nullable or with a safe default, deploy code that dual-writes and tolerates nulls, backfill, then enforce NOT NULL only after all old readers are gone. Roll back application code first while the additive schema remains backward compatible; do not immediately reverse a destructive migration.
