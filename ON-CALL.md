# Checkout on-call runbook

## Scope and recovery objectives

Postgres is not provisioned in this assessment. When it is introduced as Amazon RDS or Aurora, it becomes a Tier-1 checkout dependency. The proposed recovery objectives are:

- **RPO:** no more than five minutes of data loss.
- **RTO:** no more than 60 minutes for database/application cutover.
- **Regional DR exercise:** at least every six months.
- **Database restore exercise:** quarterly.
- **Terraform and Argo CD recovery exercise:** quarterly.

These targets are proposed operational goals; validate them through restore and failover exercises before using them as production SLAs.

## First 15 minutes

1. **0–2 min — acknowledge:** open the alert, note start time/severity, identify environment and affected merchant/route, and start an incident channel. Do not paste customer secrets or payment data.
2. **2–5 min — scope:** check Grafana availability/error/latency panels, Sentry exceptions, Cloudflare WAF/origin health, ALB target health, and Argo Rollouts/Argo CD sync status. Compare prod and staging to isolate edge, cluster, and application layers.
3. **5–8 min — contain:** if an active bad rollout or high error rate is correlated, pause promotion with `PAUSE_PROD_DEPLOYS=true`. Avoid changing both application and infrastructure at once.
4. **8–12 min — recover:** if the previous digest is known good, roll back the GitOps target using the command below. Verify `/healthz`, then the real checkout synthetic transaction and P95/error rate; a 200 health response alone does not prove checkout correctness.
5. **12–15 min — communicate:** assign incident commander, operator, and scribe; share customer impact, mitigation, and next update time. Escalate unresolved payment/data integrity concerns immediately.

## One-command image rollback

```powershell
pwsh ./scripts/rollback.ps1 -Environment prod -Digest sha256:PUT_64_LOWERCASE_HEX_DIGEST_HERE
```

Bash/Git Bash equivalent:

```bash
./scripts/rollback.sh prod sha256:PUT_64_LOWERCASE_HEX_DIGEST_HERE
```

Omit the digest only when the parent Git revision contains the last known-good overlay and you intentionally want to restore that previous digest:

```bash
./scripts/rollback.sh prod
```

Use the last known-good digest from the deployment history/ECR, not a tag. The script commits and pushes the Kustomize change; Argo CD reconciles it. Confirm the rollback commit, Rollout status, ingress health, and service-level signals. If rollback is blocked by a database migration, use the expand/contract procedure and do not reverse an incompatible schema blindly.

## Communication template

```text
Incident: <short title> | Severity: <SEV>
Started: <UTC timestamp> | Environment/region: <scope>
Customer impact: <known facts; no sensitive data>
Current status: <investigating / mitigated / monitoring>
Mitigation and owner: <action + name>
Next update: <UTC timestamp>
```

## Severity classification

| Severity | Definition | Acknowledge target |
|---|---|---:|
| SEV1 | Checkout unavailable, major data-integrity risk, or broad regional impact | 5 minutes |
| SEV2 | Significant degradation, elevated errors, or SLO burn | 15 minutes |
| SEV3 | Limited impact or non-customer-facing degradation | 1 business hour |
| SEV4 | Minor issue with no customer impact | Next business day |

## Recovery dependencies and DR

- Multi-AZ private subnets and production NAT gateways reduce single-AZ dependencies. Confirm EKS managed capacity and ALB targets exist in each AZ.
- Cloudflare DNS/edge is the front door. A true origin failover needs a second healthy origin and tested health-based routing; the Terraform in this assessment creates a single-origin record and does not provision a DR region.
- S3 asset versioning supports object recovery; define replication and retention based on RPO/RTO and data classification.
- Terraform state is remote, encrypted, versioned, and locked with S3 native locking. Restrict break-glass state access and test restore from a copied state version; never edit state manually during an active incident without an approved recovery plan.
- Argo CD's Git repository is the desired-state source. Protect main, retain deployment commits, and ensure the Git host and remote state have documented recovery owners.

### Cloudflare origin failover

Configure primary and secondary origins with health checks against application readiness, not only a TCP port:

1. Primary origin: AWS Region A ALB or ingress endpoint.
2. Secondary origin: warm AWS Region B ALB or a controlled maintenance origin.
3. Switch only after database readiness, application smoke tests, and DR certificate validation succeed.
4. Use lower DNS TTL and health-based origin pools where the Cloudflare plan supports them.
5. `/healthz` alone is insufficient for failover if it does not prove database and critical dependency readiness.

### Regional recovery sequence

1. Restore or provision IAM, network, DNS, and EKS infrastructure through Terraform.
2. Restore database state from PITR or a cross-region replica/backup.
3. Restore KMS keys, Secrets Manager data, ECR image availability, and OIDC provider trust.
4. Install Argo CD in the DR cluster and configure repository credentials.
5. Register the DR cluster destination and apply the app-of-apps root.
6. Reconcile platform dependencies before application Rollouts.
7. Validate image digests, `/healthz`, readiness, database connectivity, and synthetic checkout traffic.
8. Switch Cloudflare origin traffic and monitor SLO burn.
9. Fail back only after root-region infrastructure and state are stable.

### Terraform and Argo CD state recovery

- Recover Terraform state from a versioned, encrypted S3 object or a tested cross-region copy; do not run `terraform destroy` during recovery.
- Run `terraform state list`, reconcile the recovered state with real resources, and review `terraform plan` before apply.
- Recover Argo CD desired state from Git, not from the controller's internal database: restore the app-of-apps root, ApplicationSets, namespaces, IRSA ServiceAccounts, and platform dependencies.

## Disaster recovery exercises

| Exercise | Frequency | Required evidence |
|---|---|---|
| PostgreSQL PITR restore | Quarterly | Measured restore time, validated rows/schema, RPO/RTO record |
| Terraform state recovery | Quarterly | Restored state version, reconciled plan, state list |
| Argo CD bootstrap | Quarterly | DR cluster reconcile from Git and healthy applications |
| Application rollback | Monthly | Previous digest restored and synthetic transaction passed |
| Regional failover | Every six months | Traffic switched through Cloudflare, database ready, `/healthz` healthy |

Do not mark a recovery control complete until it has been exercised and the measured result is reviewed by the platform team.

## Post-incident review

```text
Incident:
Customer impact / duration:
Detection source and time:
Timeline (UTC):
Root cause and contributing factors:
What went well / what was hard:
Recovery and verification:
Corrective actions (owner, due date, measurable completion):
Follow-up SLO/budget/security changes:
```

## Database backup proposal (not provisioned)

If Postgres is introduced, use managed RDS or Aurora PostgreSQL with Multi-AZ deployment and continuous point-in-time recovery.

| Control | Production | Staging |
|---|---|---|
| Automated snapshots | Daily | Daily |
| PITR / transaction logs | Continuous | Continuous |
| Automated backup retention | 35 days | 7 days |
| Pre-release snapshot | Required for destructive or incompatible migrations | Recommended |
| Long-term snapshot | Monthly, retained 12 months or per policy | Optional |
| Cross-region backup copy | Required for regional DR | Optional |
| Encryption | Customer-managed KMS key where required | KMS or AWS-managed key by policy |

### PITR restore procedure

1. Record the incident timestamp and choose the last known-good recovery point.
2. Restore PITR to a **new** RDS instance or Aurora cluster; do not overwrite the production endpoint in place.
3. Place application writes in a pause or maintenance state when continuing writes would corrupt recovery validation.
4. Validate schema, critical row counts, referential integrity, and recent transaction boundaries.
5. Run application smoke tests and verify `/healthz` against the restored endpoint.
6. Update the database endpoint through AWS Secrets Manager and Secrets Manager-dependent workload restart or rollout.
7. Re-enable traffic gradually and monitor write consistency, latency, error rate, and SLO burn.
8. Retain the impaired instance and forensic snapshot until the incident is closed and data-integrity sign-off is complete.

Example RDS PITR command:

```bash
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier checkout-postgres \
  --target-db-instance-identifier checkout-postgres-recovery \
  --restore-time "2026-12-06T10:30:00Z" \
  --db-subnet-group-name checkout-postgres-private \
  --vpc-security-group-ids sg-xxxxxxxx \
  --no-publicly-accessible
```

Do not run application traffic against the restored instance until schema and transaction validation is complete.
