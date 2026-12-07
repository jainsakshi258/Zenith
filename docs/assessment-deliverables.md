# Assessment deliverables traceability

This matrix maps the Zenith assessment requirements to repository evidence. It distinguishes local proof from external AWS, Cloudflare, GitHub Actions, and live-cluster work.

## Required deliverables

| Requirement | Repository evidence | Local status | External blocker or next action |
|---|---|---|---|
| Public GitHub repository and 8+ commits | [GitHub repository](https://github.com/jainsakshi258/Zenith), [README.md](../README.md) | PASS — repository is public and history contains more than eight commits | None |
| Fixed assets Terraform module | [modules/assets/main.tf](../modules/assets/main.tf), [modules/assets/variables.tf](../modules/assets/variables.tf), [modules/assets/outputs.tf](../modules/assets/outputs.tf) | PASS — provider-mocked Terraform test and isolated plan pass | Real AWS plan/apply requires credentials and a provisioned backend |
| Production and staging Terraform | [envs/prod](../envs/prod), [envs/staging](../envs/staging), [modules/network](../modules/network), [modules/eks](../modules/eks) | PASS — formatting and provider initialization/validation pass | Real AWS/Cloudflare plan and apply require credentials and real variables |
| Terraform plan artifacts | [artifacts/assets-plan.txt](../artifacts/assets-plan.txt), [artifacts/env-plan-status.txt](../artifacts/env-plan-status.txt) | PASS — isolated plan evidence and environment blocker record exist | Save real `.tfplan` files privately only after backend/credentials are available |
| Bug-fix documentation | [docs/bug-fix-notes.md](bug-fix-notes.md), [docs/validation-log.md](validation-log.md) | PASS — assets defects, pipeline roots, and validation results are recorded | None |
| GitHub Actions CI/CD | [.github/workflows/ci.yml](../.github/workflows/ci.yml) | PASS — actionlint passes; unit, build, scan, and publish stages are implemented | Live AWS publish needs ECR, OIDC role, and repository variables |
| Argo CD app-of-apps | [deploy/argocd/root.yaml](../deploy/argocd/root.yaml), [deploy/argocd/apps](../deploy/argocd/apps) | PASS — manifests render locally | Live cluster registration and Argo CD installation are external |
| Argo Rollouts canary | [deploy/k8s/base/rollout.yaml](../deploy/k8s/base/rollout.yaml), [deploy/k8s/base/analysis-template.yaml](../deploy/k8s/base/analysis-template.yaml) | PASS — manifests render locally | Live `/healthz` analysis requires a cluster and service endpoint |
| Containerized demo and health | [Dockerfile](../Dockerfile), [app/main.py](../app/main.py) | PASS — 4 unit tests and live container checks pass | Docker image scan and runtime are environment-local evidence |
| README and Key Decisions | [README.md](../README.md) | PASS — architecture choices include tradeoffs and honest scope | None |
| Security baseline | [SECURITY.md](../SECURITY.md) | PASS — identity, transport, secrets, supply chain, and response controls are documented | Real CloudTrail, GuardDuty, Secrets Manager, and signing setup remain external |
| Cost and performance | [COST_NOTES.md](../COST_NOTES.md) | PASS — Karpenter, Cloudflare, caching, and budget guardrail are documented | AWS Budgets and cost metrics need real account data |
| Observability and SLOs | [dashboards.md](../dashboards.md), [monitoring/](../monitoring) | PASS — SLO definitions, alert rules, Grafana stub, and OTel manifest are present | VictoriaMetrics, Grafana, Sentry, and AWS cost export need deployment |
| On-call, backup, DR | [ON-CALL.md](ON-CALL.md) | PASS — 15-minute response, backup/PITR, DR, rollback, and postmortem are documented | Actual database backup and regional failover need provisioned infrastructure |
| Technical questions | [docs/technical-questions.md](technical-questions.md) | PASS — Q1–Q6 have repository-grounded answers | None |

## Part-level implementation notes

### Part 1

- Public S3 ACL removed.
- S3 ownership, public-access block, KMS encryption, and versioning implemented.
- IAM role reference and IRSA trust document corrected.
- IAM actions/resources are scoped to one bucket and read-only object operations.
- Provider-mocked Terraform test covers public access, ownership, encryption, versioning, IRSA, and IAM scope.

### Part 2

- Separate prod/staging modules and remote-state examples exist.
- Production and staging have distinct VPC/node sizing and Cloudflare settings.
- Staging omits production WAF and reads/uses shared ECR decisions documented by the repository.
- Postgres remains a future variable-only integration, not a provisioned mock pretending to be real.

### Part 3

- Docker build context is explicitly verified.
- Build occurs before Trivy.
- OIDC credentials are configured immediately before AWS/ECR operations.
- Immutable image tags are scanned before publication.

### Part 4

- Staging and production environments use separate approval gates.
- Staging and production promote the same ECR digest.
- Health gates block promotion failure.
- Argo CD and Argo Rollouts use sync waves and canary/abort behavior.
- PowerShell and Bash rollback scripts restore a digest and create a Git commit.

### Part 5

- 99.9% availability and 300 ms P95 targets are documented.
- Three primary alerts and a latency alert are provided.
- Monitoring assets include a Grafana JSON stub, alert YAML, and OTel Collector manifest.
- Budget pause guard is documented and enforced by CI.

### Part 6

- RPO/RTO targets are proposed and explicitly require testing.
- PITR restore, regional recovery, Terraform state, and Argo CD recovery are documented.
- First-15-minute triage, communications, rollback, and postmortem templates are present.

## Validation summary

The repository has passed executable local checks for unit tests, assets Terraform tests, Terraform formatting/validation, Kustomize rendering, workflow lint, YAML/JSON parsing, Docker build/runtime, and Trivy. AWS plan/apply, live GitHub publish/deploy, live Argo CD reconciliation, Cloudflare DNS/WAF, and database DR exercises remain external and cannot be honestly claimed until real credentials and infrastructure exist.
