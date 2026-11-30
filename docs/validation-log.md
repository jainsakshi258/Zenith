# Validation log

This log records commands actually run in the assessment workspace. It distinguishes syntax/unit checks from cloud operations that could not run. No AWS resources were applied and no GitHub Actions workflow was triggered.

## Passed checks

| Check | Result |
|---|---|
| `python -m unittest discover -s tests -v` | **PASS** — 4 tests: `/healthz` 200 JSON, unknown route 404, valid digest promotion, and invalid digest rejection. |
| `terraform fmt -recursive` followed by `terraform fmt -check -recursive` | **PASS** — all Terraform files formatted. |
| `terraform -chdir=envs/prod validate -no-color` | **PASS** — `Success! The configuration is valid.` |
| `terraform -chdir=envs/staging validate -no-color` | **PASS** — `Success! The configuration is valid.` |
| Final Terraform recheck with `terraform init -backend=false -reconfigure`, `terraform fmt -recursive`, `terraform fmt -check -recursive`, and both environment validations | **PASS** — Terraform v1.17.2 initialized the modules/providers without contacting the S3 backend, formatting passed, and both configurations returned `Success! The configuration is valid.` |
| `kubectl kustomize deploy\k8s\overlays\staging` and `...\prod` | **PASS** — both environment overlays built. |
| `kubectl kustomize deploy\argocd\platform\staging` and `...\prod` | **PASS** — both controller overlays built. |
| PyYAML parse of repository `*.yaml` and `*.yml` files | **PASS** — `PASS: parsed 24 YAML/YML files`. PyYAML was installed into a temporary directory only. |
| `go run github.com/rhysd/actionlint/cmd/actionlint@latest -color=false .github\workflows\ci.yml` | **PASS** — actionlint v1.7.12 reported no workflow or expression errors. |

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

## Actual container/scan limitations

`docker info` showed a Docker CLI, but the Linux engine was not running. The actual container build command returned exit code `1`:

```text
ERROR: failed to connect to the docker API at npipe:////./pipe/dockerDesktopLinuxEngine; check if the path is correct and if the daemon is running: open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified.
```

Consequently, no local image was built and no Trivy image scan was run. `trivy`, `aws`, `gh`, and `terraform` were initially absent from `PATH`; Terraform was downloaded temporarily for syntax validation, but Trivy/AWS/GitHub CLIs were not installed.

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

## CI assignment errors (provided by the PDF, not from a live run)

The three supplied CI messages and their dependency analysis are transcribed in [bug-fix-notes.md](bug-fix-notes.md). They are assignment-provided evidence: missing Dockerfile/build context is the root cause of Trivy's missing local image; the expired AWS session is a separate OIDC/ECR authentication failure. No real GitHub Actions job logs were available in this workspace.

The workflow also runs on pull requests without `id-token: write`. Publishing is a separate job that receives the *same scanned image* via a one-day Actions artifact; it does not rebuild. Publishing is limited to main/tag push events and verifies immutable ECR tags are either absent or already reference the scanned image before pushing/retrying.

## Remaining external deliverables

This folder began without a Git repository, configured author, GitHub CLI, remote, or authenticated GitHub session. A local history was created with Copilot as the author and the required co-author trailer; its final commit count is recorded in Git. It has no remote and has not been published. The public GitHub repository and live CI run remain unfulfilled until an owner creates/provides a remote and pushes with their own authorized GitHub credentials. Do not publish the confidential assessment PDF; it is excluded by `.gitignore`.
