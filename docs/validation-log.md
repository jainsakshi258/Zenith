# Validation log

This log records commands actually run in the assessment workspace. It distinguishes syntax/unit checks from cloud operations that could not run. No AWS resources were applied. The push to the private [jainsakshi258/Zenith repository](https://github.com/jainsakshi258/Zenith) triggered [Actions run #1](https://github.com/jainsakshi258/Zenith/actions/runs/47405727324), which failed before tests because `trivy-action@v0.28.0` referenced unavailable nested `setup-trivy@v0.2.1`. Commit `ac676cc` updated the Trivy action to a verified v0.36.0 SHA. [Actions runs #2](https://github.com/jainsakshi258/Zenith/actions/runs/47414344327) and [#3](https://github.com/jainsakshi258/Zenith/actions/runs/47418576698) passed build, tests, image scan, and artifact upload, then failed at the publish configuration guard because repository Actions variables `ECR_REPOSITORY`, `AWS_REGION`, and `AWS_PUBLISH_ROLE_ARN` are unset. Commit `ce78f0c` moved checkout, setup-python, and artifact actions to Node 24; run #3 completed without the Node 20 deprecation warnings. AWS OIDC/ECR publishing and deployments did not run.

## Passed checks

| Check | Result |
|---|---|
| `python -m unittest discover -s tests -v` | **PASS** — 4 tests: `/healthz` 200 JSON, unknown route 404, valid digest promotion, and invalid digest rejection. |
| `terraform fmt -recursive` followed by `terraform fmt -check -recursive` | **PASS** — all Terraform files formatted. |
| `terraform -chdir=envs/prod validate -no-color` | **PASS** — `Success! The configuration is valid.` |
| `terraform -chdir=envs/staging validate -no-color` | **PASS** — `Success! The configuration is valid.` |
| Final Terraform recheck with `terraform init -backend=false -reconfigure`, `terraform fmt -recursive`, `terraform fmt -check -recursive`, and both environment validations | **PASS** — Terraform v1.17.2 initialized the modules/providers without contacting the S3 backend, formatting passed, and both configurations returned `Success! The configuration is valid.` |
| Isolated assets-module plan | **PASS** — An AWS v5.100.0 plan of `modules/assets` with dummy credentials and `-refresh=false` returned `Plan: 8 to add, 0 to change, 0 to destroy`. The plan showed the public-access block, KMS encryption, aud/sub IRSA conditions, and bucket-scoped read policy. |
| `terraform -chdir=modules/assets test -no-color` | **PASS** — The provider-mocked assets-module test passed 1 run, 0 failures, covering public-access blocks, ownership, versioning, KMS encryption, exact IRSA subject/audience, and read-only IAM actions. |
| `kubectl kustomize deploy\k8s\overlays\staging` and `...\prod` | **PASS** — both environment overlays built. |
| `kubectl kustomize deploy\argocd\platform\staging` and `...\prod` | **PASS** — both controller overlays built. |
| `docker build --pull --no-cache --file Dockerfile --tag zenith-checkout:local .` | **PASS** — refreshed Alpine packages; the no-cache build was required because a cached `apk upgrade` layer retained outdated packages. |
| Live container `/healthz`, `/missing`, and Docker healthcheck | **PASS** — `/healthz` returned 200 JSON, `/missing` returned 404, and the final container reached Docker health state `healthy`. |
| Trivy `0.76.2` HIGH/CRITICAL scan of the refreshed image | **PASS** — exit code `0`, 0 Alpine OS findings and 0 Python package findings, without `--ignore-unfixed`. An initial scan of the stale cached image found 7 HIGH Alpine findings; rebuilding without cache removed them. |
| PyYAML parse of repository `*.yaml` and `*.yml` files | **PASS** — `PASS: parsed 24 YAML/YML files`. PyYAML was installed into a temporary directory only. |
| `go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.12 -color=false .github\workflows\ci.yml` | **PASS** — actionlint v1.7.12 reported no workflow or expression errors after updating the Trivy action pin. |

Final unit-test output:

```text
{"level": "INFO", "message": "\"GET /healthz HTTP/1.1\" 200 -", "client": "127.0.0.1"}
test_healthz_returns_200_and_json (test_app.HealthEndpointTests.test_healthz_returns_200_and_json) ... ok
{"level": "INFO", "message": "\"GET /missing HTTP/1.1\" 404 -", "client": "127.0.0.1"}
test_unknown_route_returns_404 (test_app.HealthEndpointTests.test_unknown_route_returns_404) ... ok
test_promotes_an_immutable_digest (test_promote.PromoteTests.test_promotes_an_immutable_digest) ... ok
test_rejects_invalid_digest_without_changing_manifest (test_promote.PromoteTests.test_rejects_invalid_digest_without_changing_manifest) ... ok

----------------------------------------------------------------------
Ran 4 tests in 0.711s

OK
Promoted 123456789012.dkr.ecr.us-east-1.amazonaws.com/zenith-checkout@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa to staging in <temporary test directory>
```

Terraform used for local validation: `Terraform v1.17.2`; installed providers were AWS `5.100.0`, Cloudflare `4.52.10`, and TLS `4.4.2`. The binary and PyYAML install were in temporary directories, not repository dependencies. Workflow validation used actionlint `v1.7.12`; all third-party workflow actions are pinned to full commit SHAs resolved from their published tags.

During the final provider initialization, the first Cloudflare provider download attempt ended with `wsarecv: An existing connection was forcibly closed by the remote host`. Retrying initialization succeeded; this transient registry/network error did not prevent formatting or validation. Initialization used `-backend=false`, so it did not authenticate to AWS or create a plan.

## Actual Terraform plan/backend errors

The production and staging `terraform plan` commands were run with each environment's checked-in example tfvars. Both returned exit code `1` before producing a plan because the required S3 backend was not initialized. Actual output:

```text
Error: Backend initialization required, please run "terraform init"

Reason: Initial configuration of the requested backend "s3"

The "backend" is the interface that Terraform uses to store state,
perform operations, etc. If this message is showing up, it means that the
Terraform configuration you're using is using a custom configuration for
the Terraform backend.

Changes to backend configurations require reinitialization. This allows
Terraform to set up the backend, copy existing state, etc. Please run
"terraform init" with either the "-reconfigure" or "-migrate-state" flags
to use the current configuration.
```

The production S3 backend initialization was then attempted with the example backend config. It also returned exit code `1`; actual AWS error:

```text
Error: No valid credential sources found

Please see https://developer.hashicorp.com/terraform/language/backend/s3
for more information about providing credentials.

Error: failed to refresh cached credentials, no EC2 IMDS role found,
operation error ec2imds: GetMetadata, exceeded maximum number of attempts,
3, request send failed, Get
"http://169.254.169.254/latest/meta-data/iam/security-credentials/": dial
tcp 169.254.169.254:80: connectex: A socket operation was attempted to an
unreachable network.
```

No AWS credential environment variables, `~\.aws\credentials`, `~\.aws\config`, or SSO cache were present. `CLOUDFLARE_API_TOKEN` and `TF_VAR_cloudflare_api_token` were also unset. The example backend bucket is intentionally a placeholder. Therefore no real state initialization, AWS/Cloudflare refresh, saved `*.tfplan`, rendered plan, or apply was possible. Supply a real secured state bucket and authorized short-lived AWS/Cloudflare credentials, then rerun the exact commands in [README.md](../README.md).

## Actual container build and scan

Docker Desktop was initially stopped. The first `docker info` failed with exit code `-1`, and the first build attempt returned:

```text
ERROR: failed to connect to the docker API at npipe:////./pipe/dockerDesktopLinuxEngine; check if the path is correct and if the daemon is running: open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified.
```

Docker Desktop was then started with `docker desktop start`; the Linux engine reported version `29.8.1`. The latest image was built from the repository root with `docker build --pull --no-cache --file Dockerfile --tag zenith-checkout:local .`. It completed successfully for `linux/amd64`; `--no-cache` ensured the `apk upgrade` layer fetched the current packages instead of reusing a stale layer.

The final no-cache container reached Docker health state `healthy`. Live HTTP checks and structured logs from the container run:

```text
GET /healthz -> 200 {"status":"ok"}
GET /missing -> 404

{"level": "INFO", "message": "server_started", "port": 8080}
{"level": "INFO", "message": "\"GET /healthz HTTP/1.1\" 200 -", "client": "127.0.0.1"}
{"level": "INFO", "message": "\"GET /healthz HTTP/1.1\" 200 -", "client": "172.17.0.1"}
{"level": "INFO", "message": "\"GET /missing HTTP/1.1\" 404 -", "client": "172.17.0.1"}
```

Trivy `0.76.2` scanned the exported no-cache image using the same HIGH/CRITICAL failure threshold as CI, without suppressing unfixed findings. The image was exported and scanned with:

```powershell
docker save --output "$env:TEMP\zenith-assessment-trivy\zenith-checkout-final.tar" zenith-checkout:local
docker run --rm `
 -v "$env:TEMP\zenith-assessment-trivy:/scan:ro" `
 -v "$env:TEMP\zenith-trivy-cache:/root/.cache" `
 aquasec/trivy:0.76.2 image `
 --cache-dir /root/.cache/trivy `
 --input /scan/zenith-checkout-final.tar `
 --scanners vuln --severity HIGH,CRITICAL --exit-code 1 --format table
```

Final result:

```text
Detected OS family="alpine" version="3.24.4"

Target                                                       Type       Vulnerabilities
/scan/zenith-checkout-final.tar (alpine 3.24.4)             alpine     0
usr/local/lib/python3.12/site-packages/pip-25.0.1...       python-pkg 0
```

The refreshed vulnerability database found 7 HIGH Alpine findings in the cached image. After rebuilding without cache, the scan command exited `0`; no HIGH or CRITICAL findings were reported in the refreshed image. The investigation also captured real failing scans, rather than weakening the CI gate:

- The original Debian 13.7 image had `Total: 4 (HIGH: 4, CRITICAL: 0)` with fixed packages: apt/libapt-pkg (`CVE-2026-109518`), libzstd1 (`CVE-2026-124851`), and zlib1g (`CVE-2026-85091`). Updating Debian packages removed those fixable findings, but a scan without `--ignore-unfixed` then reported `Total: 53 (HIGH: 53, CRITICAL: 0)`.
- An unpatched Alpine 3.24.4 image reported `Total: 16 (HIGH: 16, CRITICAL: 0)`, including outdated `krb5-libs`. Adding `RUN apk upgrade --no-cache` updated the OS packages; the final no-suppression scan then reported zero HIGH/CRITICAL issues.

The Dockerfile uses Alpine because this dependency-free Python demo runs correctly on musl, and the refreshed package set passes the configured gate. If native Python dependencies are added later, validate their Alpine/musl compatibility and repeat the image scan.

Terraform v1.17.2 is now installed user-scoped and was used for backend-disabled initialization, formatting, and both environment validations. Trivy was run from its official container image. The AWS and GitHub CLIs, AWS/Cloudflare credentials, and a real state backend are unavailable; no cloud plan, publish, or deployment is claimed. The only live Actions run was the failed push run described above; the corrected Trivy action pin remains local pending a push.

## Validation issues found and fixed

The first production `terraform validate` caught real provider-schema errors:

```text
Error: Unsupported argument
  on main.tf line 189, in resource "cloudflare_ruleset" "managed_waf":
  version = "latest"
An argument named "version" is not expected here.

Error: Unsupported argument
  on main.tf line 206, in resource "cloudflare_custom_hostname" "merchant_demo":
  tls_1_3 = "on"
An argument named "tls_1_3" is not expected here. Did you mean "tls13"?
```

The unsupported managed-ruleset version argument was removed and the Cloudflare setting was corrected to `tls13`. Both production and staging Terraform validation passed afterward.

## CI assignment errors and live run

The three supplied CI messages and their dependency analysis are transcribed in [bug-fix-notes.md](bug-fix-notes.md). They are assignment-provided evidence: missing Dockerfile/build context is the root cause of Trivy's missing local image; the expired AWS session is a separate OIDC/ECR authentication failure. The first live push run failed before tests with `Unable to resolve action aquasecurity/setup-trivy@v0.2.1`; this was a nested dependency of the SHA-pinned Trivy action, not a direct workflow reference. Commit `ac676cc` pins Trivy action v0.36.0, whose metadata pins setup-trivy v0.2.6. Runs #2 and #3 passed `build-test-scan`, including the Trivy gate, but failed in the publish configuration step because `ECR_REPOSITORY` is unset. The repository currently has no Actions variables; set `ECR_REPOSITORY`, `AWS_REGION`, and `AWS_PUBLISH_ROLE_ARN` only after the matching ECR repository and OIDC role exist in the intended AWS account. Commit `ce78f0c` upgraded checkout, setup-python, and upload/download artifact actions to Node 24; run #3 completed without the prior Node 20 deprecation warnings.

The workflow also runs on pull requests without `id-token: write`. Publishing is a separate job that receives the *same scanned image* via a one-day Actions artifact; it does not rebuild. Publishing is limited to main/tag push events and verifies immutable ECR tags are either absent or already reference the scanned image before pushing/retrying.

## Remaining external deliverables

The private [jainsakshi258/Zenith repository](https://github.com/jainsakshi258/Zenith) exists and local `main` is pushed through commit `ce78f0c`. The Trivy action fix and Node 24 action pins are verified by the successful build-test-scan job in Actions run #3. Full publishing and environment promotion remain blocked until the actual AWS repository, region, OIDC role, and GitHub variables are configured; the repository also currently has no `staging` or `production` environments. Those require protected-environment approvals and health URLs. No AWS resources were applied. Do not publish the confidential assessment PDF; it is excluded by `.gitignore`.
