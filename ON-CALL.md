# Checkout on-call runbook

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

## Recovery dependencies and DR

- Multi-AZ private subnets and production NAT gateways reduce single-AZ dependencies. Confirm EKS managed capacity and ALB targets exist in each AZ.
- Cloudflare DNS/edge is the front door. A true origin failover needs a second healthy origin and tested health-based routing; the Terraform in this assessment creates a single-origin record and does not provision a DR region.
- S3 asset versioning supports object recovery; define replication and retention based on RPO/RTO and data classification.
- Terraform state is remote, encrypted, versioned, and locked with S3 native locking. Restrict break-glass state access and test restore from a copied state version; never edit state manually during an active incident without an approved recovery plan.
- Argo CD's Git repository is the desired-state source. Protect main, retain deployment commits, and ensure the Git host and remote state have documented recovery owners.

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

If Postgres is introduced, use managed Multi-AZ PostgreSQL with continuous point-in-time recovery, encrypted automated backups every day, 35-day retention, and quarterly encrypted snapshots retained for 12 months subject to policy. Target RPO is five minutes and RTO is one hour pending business approval. Restore by selecting a point-in-time into an isolated subnet/security group, validating schema and row counts, running application smoke tests, then switching the secret/connection endpoint under an approved change. Conduct quarterly restore drills and record measured RPO/RTO; do not claim a backup is valid until a restore is verified.
