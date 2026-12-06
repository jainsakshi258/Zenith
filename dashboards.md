# Observability stub and alert rules

## Signals and dashboard

Instrument checkout with OpenTelemetry SDK/OTLP HTTP. An OpenTelemetry Collector receives traces, metrics, and structured logs, applies bounded-cardinality/resource attributes (`service.name`, `deployment.environment`, `http.route`), then exports metrics to VictoriaMetrics and traces/errors to the chosen backends. Grafana reads VictoriaMetrics for metrics; Sentry receives application exceptions. Avoid merchant IDs, user IDs, payment data, and raw URLs as metric labels.

Dashboard panels:

1. **Availability SLO:** successful checkout requests / all checkout requests, 30-day rolling window; target at least 99.9%.
2. **Latency SLO:** P95 ingress duration for the checkout route; target at most 300 ms. Break down by environment/region, not user.
3. **Errors:** 5-minute 5xx ratio, total requests, timeout rate, and Sentry issue count.
4. **Rollout/edge:** Argo Rollout phase, ALB healthy/unhealthy targets, Cloudflare origin status, and image digest by environment.
5. **Cost:** daily estimated AWS spend and budget threshold from the AWS billing/Budget signal.

Example PromQL (replace metric names with the actual OTel receiver/exporter mapping):

```promql
# Monthly availability ratio.
1 - (
  sum(increase(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout",http_status_code=~"5.."}[30d]))
  /
  sum(increase(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout"}[30d]))
)

# Ingress P95 in seconds; alert threshold is 0.300.
histogram_quantile(
  0.95,
  sum by (le) (rate(http_server_request_duration_seconds_bucket{service_name="checkout",http_route="/checkout"}[5m]))
)
```

## Concrete monitoring assets

- Alert rules: [`monitoring/checkout-alerts.yaml`](monitoring/checkout-alerts.yaml)
- Grafana dashboard stub: [`monitoring/grafana-checkout-slo.json`](monitoring/grafana-checkout-slo.json)
- OTel Collector manifest: [`monitoring/otel-collector.yaml`](monitoring/otel-collector.yaml)

The OTel Collector manifest is a deployment template. It requires the OpenTelemetry Operator and a reachable VictoriaMetrics remote-write endpoint; neither is installed or claimed as deployed by this assessment repository.

Validate exporter metric names against the deployed OpenTelemetry instrumentation before installing these alerts. The files are examples, not a claim that VictoriaMetrics, Grafana, Sentry, or an AWS cost exporter is deployed.

## Three alert rules

```yaml
groups:
  - name: checkout-slo-and-cost
    rules:
      - alert: CheckoutAvailabilitySLOBurn
        expr: |
          (
            (
              sum(rate(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout",http_status_code=~"5.."}[5m]))
              /
              sum(rate(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout"}[5m]))
            ) / 0.001 > 14.4
          )
          and
          (
            (
              sum(rate(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout",http_status_code=~"5.."}[1h]))
              /
              sum(rate(http_server_request_duration_seconds_count{service_name="checkout",http_route="/checkout"}[1h]))
            ) / 0.001 > 14.4
          )
        for: 5m
        labels:
          severity: page
        annotations:
          summary: "Checkout is burning the 99.9% monthly availability budget faster than 14.4x over both 5m and 1h windows"
      - alert: CheckoutFiveMinuteErrorRateAboveTwoPercent
        expr: |
          (
            sum(rate(http_server_request_duration_seconds_count{service_name="checkout",http_status_code=~"5.."}[5m]))
            /
            sum(rate(http_server_request_duration_seconds_count{service_name="checkout"}[5m]))
          ) > 0.02
        for: 5m
        labels:
          severity: page
        annotations:
          summary: "Checkout 5xx rate exceeded 2% for five minutes"
      - alert: DailyCloudCostThreshold
        expr: zenith_daily_cost_usd > 500
        for: 15m
        labels:
          severity: ticket
        annotations:
          summary: "Daily estimated AWS spend exceeded the configured $500 threshold"
          description: "zenith_daily_cost_usd must be exported from AWS Budgets/Cost Explorer; billing data is delayed."
```

The two checkout rules are examples for VictoriaMetrics/Prometheus-compatible alerting; validate actual OTel metric names and absent/zero denominators before enabling pages. The cost metric needs an AWS Budget/Cost Explorer exporter or event bridge adapter; AWS billing is delayed. Independently configure Sentry's issue/volume alert for new unhandled checkout exceptions and route it to the on-call system. The three rules above are the availability SLO burn, five-minute error rate, and daily cost threshold.

Add a latency-specific operational alert in addition to the three required rules:

```yaml
- alert: CheckoutP95LatencyAbove300ms
  expr: |
    histogram_quantile(0.95,
      sum by (le) (
        rate(http_server_request_duration_seconds_bucket{service_name="checkout",http_route="/checkout"}[5m])
      )
    ) > 0.300
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Checkout P95 latency exceeded 300 ms"
```

Configure Sentry with a production release tag equal to the immutable image SHA and alert on a significant increase in unresolved errors or failure volume. Never include payment data, tokens, or PII in metrics or Sentry payloads.
