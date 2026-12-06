# Cost and performance notes

## Autoscaling

- **Karpenter vs. Cluster Autoscaler:** Karpenter provisions diverse EC2 capacity directly from pending pod constraints, generally reducing scheduling delay and allowing consolidation. Cluster Autoscaler is simpler when scaling fixed EKS managed node groups and can be a better fit for tightly controlled instance groups or environments where a second controller is undesirable. Running both on the same node groups risks competing decisions; this design keeps the managed group as steady system capacity and lets Karpenter own its own node pools.
- **Policy:** retain at least three production managed nodes across three AZs; Karpenter can burst within a 128 vCPU pool limit and consolidate after two minutes only when disruption is safe. Staging is capped at 32 vCPU and may use Spot. Add PodDisruptionBudgets and topology spread constraints for stateful/critical workloads before enabling consolidation.
- **Instance sizes:** staging baseline is two `t3.medium` managed nodes (2 vCPU/4 GiB each), with autoscaling 2–4 nodes and a 30 GiB root disk; this is intentionally small for test workloads and should be load-tested. Production baseline is three `m7i.large` nodes (2 vCPU/8 GiB each), 3–9 managed nodes, 50 GiB root disk. Karpenter production choices are `m7i.large`, `m7a.large`, `c7i.large`, and `c7a.large`, within the 128 vCPU pool cap.

## Network and edge

- **NAT:** production uses one NAT Gateway per AZ to avoid a single-AZ egress dependency; staging shares one NAT Gateway across three private subnets to reduce hourly and data-processing charges. Staging egress fails if its sole NAT fails.
- **Cloudflare vs. CloudFront:** Cloudflare gives DNS, SaaS custom hostnames, WAF, and caching in one edge platform, which matches merchant custom-domain needs. CloudFront integrates natively with AWS origins and AWS security/billing but adds separate configuration and custom-domain onboarding. Re-evaluate against measured traffic, WAF needs, and egress costs.
- **Caching:** cache versioned static assets with long `Cache-Control: public, max-age=31536000, immutable` headers and purge by content version. Never cache checkout, authenticated, personalized, or payment endpoints; use `Cache-Control: no-store` there.

## Daily budget guardrail and pause

Terraform creates AWS daily actual-spend budgets with default thresholds of $500/day in production and $150/day in staging, and sends notifications to the configured on-call email. Add SNS/EventBridge/ChatOps routing for the team. AWS billing data is delayed and is not an immediate hard spending limit. Set the GitHub repository variable `PAUSE_PROD_DEPLOYS=true` to stop the production promotion job while keeping staging validation active; reset it only after an authorized review. The `check-production-budget` CI job enforces the repository-variable guard before production promotion. If the guard or downstream health gate fails, running promotion remains blocked and no production digest is changed.

The ECR lifecycle policy expires untagged images after seven days and retains at most 100 tagged image versions. S3 versioning is enabled for recoverability; define lifecycle transitions/retention with the data owner before production rather than deleting recoverable asset history by default.
