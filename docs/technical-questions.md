# Technical deep-dive answers

## Q1 - External hostnames fail, but ClusterIP Service DNS succeeds

The failure is most likely pod egress rather than DNS. ClusterIP and `*.svc.cluster.local` traffic stays inside Kubernetes/VPC routing, while external traffic must use a working route and network controls.

Check from the affected pod:

```bash
ip route
nc -vz 1.1.1.1 443
getent hosts example.com
curl -v --connect-timeout 5 https://example.com
```

Investigate private-subnet routes to NAT, NAT/SNAT health, worker node security groups, NetworkPolicies, NACLs, CNI masquerading, and HTTP proxy settings.

- External IP fails: routing, NAT, firewall, or egress policy issue.
- External IP succeeds but hostname fails: DNS issue.
- HTTPS reaches an external proxy and returns a denial: proxy allowlist or service-mesh egress policy issue.

## Q2 - Overlapping VPC CIDRs

Overlapping CIDR ranges are address blocks that intersect across VPCs or networks, for example `10.20.0.0/16` in two VPCs. VPC peering and Transit Gateway routing become ambiguous or cannot be created correctly.

The preferred long-term fix is re-addressing or provisioning a non-overlapping range. For existing production networks where re-addressing is impractical, use narrowly scoped PrivateLink, private NAT/translation, or application-level connectivity rather than introducing broad NAT routing as a permanent mesh solution.

A simple target allocation is:

```text
Production: 10.20.0.0/16
Staging:    10.30.0.0/16
Shared:     10.40.0.0/16
On-prem:    10.50.0.0/16
```

## Q3 - Rollback after a NOT NULL migration

Do not reverse a database migration during an application rollback. Use expand/migrate/contract:

1. Expand: add the column as nullable or add a safe default.
2. Backfill: update existing rows in bounded batches.
3. Migrate: deploy code that reads/writes the new column.
4. Contract: enforce `NOT NULL` only after old readers/writers are gone.

If `NOT NULL` was already applied and the old application inserts omit the column:

- Prefer a valid temporary default.
- If no safe default exists, temporarily relax the constraint until the old code can be replaced.
- Roll back the GitOps digest and Argo Rollout.
- Verify writes, `/healthz`, SLOs, and critical transactions.
- Never drop a column unless data loss and rollback impact have been reviewed.

## Q4 - Direct pod log shipping

Direct pod-to-log-server shipping couples application availability to the logging backend. It can cause connection fan-out, credential sprawl, blocking, retry storms, backpressure, and lost logs during pod rescheduling.

Prefer applications that write structured JSON to stdout/stderr, with a node-level Fluent Bit, Vector, or OpenTelemetry Collector agent. The agent provides buffering, retries, Kubernetes metadata, filtering, redaction, batching, and multi-sink routing.

An aggregator can be skipped for a small, single-cluster environment with low volume and a managed node-level logging integration that already provides reliable buffering and retries.

## Q5 - Cluster Autoscaler and Karpenter

Cluster Autoscaler works with predefined node groups or Auto Scaling Groups. Karpenter provisions and consolidates EC2 capacity directly from pending pod requirements.

Use both only with explicit ownership boundaries:

- Cluster Autoscaler: fixed baseline managed node group for platform/system workloads.
- Karpenter: application workload scale-out and right-sized instance selection.

Karpenter is not ideal for a very small predictable cluster, rigid fixed-instance governance, weak EC2/IAM permissions, highly eviction-sensitive stateful workloads, or teams that cannot maintain PDBs, NodePools, disruption budgets, and quotas.

## Q6 - Migrating staging to a second cloud

Keep the application binary, container standard, Kubernetes deployment contract, health endpoints, test suite, Trivy gate, GitOps source of truth, immutable digest promotion, approval gates, observability conventions, and rollback semantics identical.

Provider-specific changes are:

- Terraform provider resources and state backend.
- VNet/VPC networking and ingress implementation.
- Workload identity and secret stores.
- Container registry authentication and artifact distribution.
- Cloud monitoring and audit integration.
- DNS/TLS and edge integration.

Provision in parallel, deploy the same immutable artifact, compare functional/performance/security behavior, then switch staging traffic only after the second environment passes acceptance and DR/secret recovery checks.
