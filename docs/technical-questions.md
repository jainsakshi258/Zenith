# Technical deep-dive answers

Source: `Questions.txt` from the assessment package. These answers cover all six questions and tie the reasoning to this repository's AWS/EKS, Argo CD, Cloudflare, Karpenter, and rollback implementation.

## Q1 - External hostnames fail, but ClusterIP Service DNS succeeds

The symptom strongly indicates pod egress rather than DNS. ClusterIP and `*.svc.cluster.local` traffic stays inside Kubernetes/VPC routing, while external traffic must pass pod CNI, node routing, SNAT, NAT, and cloud firewall controls.

Diagnose in this order:

```bash
# From pod-A
ip route
cat /etc/resolv.conf
getent hosts example.com
nc -vz 1.1.1.1 443
curl -v --connect-timeout 5 https://example.com
```

Interpretation:

- External IP fails: check route tables, NAT, CNI masquerading, NetworkPolicy, security groups, NACLs, and proxy/service-mesh egress.
- External IP succeeds but hostname fails: investigate DNS.
- HTTPS reaches a proxy and receives a denial: inspect `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`, proxy allowlists, and mesh `REGISTRY_ONLY` or egress-gateway rules.

For EKS private subnets, confirm:

- `0.0.0.0/0` routes to a NAT Gateway.
- The NAT Gateway has a public IP and is in a public subnet.
- The pod/node path permits outbound TCP 80/443 and required UDP/TCP DNS ports.
- Ephemeral return traffic is allowed by stateless NACLs.
- NetworkPolicy egress does not select pod-A and exclude `0.0.0.0/0`.

A pod SecurityGroup with restrictive egress can also block internet access even if cluster-internal traffic remains allowed. If the pod cannot reach an external IP but the node can, focus on CNI routing, masquerading/SNAT, pod SecurityGroups, and NetworkPolicy before changing DNS.

## Q2 - Overlapping VPC CIDRs

Overlapping CIDRs are private address blocks that intersect across VPCs or networks, for example both using `10.20.0.0/16` or one using `10.20.0.0/16` and another using `10.20.10.0/24`. A destination address becomes ambiguous, so normal VPC peering and Transit Gateway routing cannot reliably distinguish the networks.

Use a centralized allocation plan:

```text
Production: 10.20.0.0/16
Staging:    10.30.0.0/16
Shared:     10.40.0.0/16
On-prem:    10.50.0.0/16
```

Resolution preference:

1. Re-address or rebuild the smaller/easier VPC with a non-overlapping range.
2. Use AWS VPC IPAM to prevent future allocation conflicts.
3. If re-addressing is impossible, use AWS PrivateLink for narrow service-to-service access rather than a full routed mesh.
4. Use private NAT/translation or network appliances only when a legacy overlap must remain connected. This adds hourly cost, NAT/data-processing cost, state, troubleshooting, and asymmetric-routing risk.

Do not use secondary CIDRs as a substitute for avoiding overlap; they do not fix an overlap in the primary or route-space allocation.

## Q3 - Rollback after a NOT NULL migration

Do not reverse a database migration during an application rollback. Database rollback and application rollback are separate operations, and a backward-compatible schema is the safer default.

Use expand/migrate/contract:

1. **Expand:** add the column as nullable or with a safe default.
2. **Backfill:** populate existing rows in bounded batches.
3. **Migrate:** deploy code that reads/writes the new column.
4. **Contract:** enforce `NOT NULL` or remove legacy fields only after every old reader/writer is gone.

If `NOT NULL` is already live and old pods omit the column:

- Prefer a valid database default that old inserts can use.
- If no safe default exists, temporarily relax the constraint, roll back the application, then backfill and reapply it later.
- Never drop the column or revert destructive SQL during an active incident unless the data-loss and compatibility consequences have been reviewed.

Example recovery order:

```bash
kubectl argo rollouts abort merchant-app -n app-prod
kubectl argo rollouts undo merchant-app -n app-prod
./scripts/rollback.sh prod
kubectl argo rollouts status merchant-app -n app-prod
curl -fsS https://checkout.example.com/healthz
```

Verify database writes, `/healthz`, checkout smoke transactions, P95 latency, 5xx rate, and SLO burn. If old code can still operate, leave the additive schema in place. If old code writes `NULL`, add the default or temporarily relax the constraint before image rollback.

## Q4 - Direct pod log shipping

Shipping logs synchronously from every pod to a central service couples application availability to the logging backend. Failures can block threads, trigger retry storms, exhaust pod memory/disk, create credential fan-out, and lose logs during rescheduling.

Prefer:

```text
Application -> stdout/stderr -> container runtime log files -> node agent -> collector/backend
```

A Fluent Bit, Vector, or OpenTelemetry Collector agent can provide:

- Disk or memory buffering.
- Retry/backoff behavior.
- Kubernetes metadata enrichment.
- Parsing and PII redaction.
- Sampling and filtering.
- Multi-destination routing.
- Single credential and network boundary for egress.

Use an aggregator tier when multiple clusters, sinks, tenants, compliance rules, or protocol transformations are needed. It can be skipped for a small environment with low volume if a managed node-level agent already provides reliable buffering and one destination without application-level credentials.

Never make a checkout request synchronously depend on a log backend write.

## Q5 - Cluster Autoscaler and Karpenter

Cluster Autoscaler manages existing Auto Scaling Groups or managed node groups. Karpenter provisions capacity directly from pending pod requirements and can consolidate underutilized nodes.

Cluster Autoscaler is a strong fit for:

- Fixed instance types and ASG-based infrastructure.
- Predictable workloads.
- Legacy migration periods.
- Strict fixed-infrastructure governance.
- A steady system-capacity baseline.

Karpenter is a strong fit for:

- Bursty or heterogeneous workloads.
- Mixed instance types and Spot/On-Demand choices.
- Faster scale-out and bin packing.
- Safe node consolidation.

Do not let both controllers manage the same node capacity. Define clear ownership:

- Cluster Autoscaler or managed node groups: critical system components.
- Karpenter: application capacity.

Karpenter is a poor fit for very small stable clusters, rigid hardware/AMI requirements, weak EC2/IAM permissions, highly eviction-sensitive stateful workloads without PDBs, or teams unable to maintain NodePools, quotas, disruption budgets, and topology rules.

## Q6 - Migrating staging to a second cloud

Keep identical:

- Application container and OCI digest.
- Test/build/Trivy/security gates.
- Kubernetes deployment contract and health endpoints.
- Argo CD source-of-truth and rollback semantics.
- Approval, promotion, and health-gate stages.
- OTel metric names, traces, SLO definitions, and dashboards.

Change provider-specific pieces:

- Terraform modules and state backend.
- Network and managed Kubernetes resources.
- Workload identity and secret store.
- Container registry and artifact authentication.
- Ingress/load balancer resources.
- DNS/TLS, audit, and monitoring integrations.

Recommended sequence:

1. Provision the target network, cluster, registry, identity, and secrets.
2. Deploy the same immutable image.
3. Run smoke, integration, performance, security, and TLS/DNS tests.
4. Compare SLO and operational parity.
5. Cut over staging traffic gradually.
6. Retain AWS staging until the Azure staging environment passes acceptance and rollback drills.

The portability boundary should be the platform contract, not fake common APIs that hide meaningful cloud differences.
