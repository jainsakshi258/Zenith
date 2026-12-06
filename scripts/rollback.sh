#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: ./scripts/rollback.sh <staging|prod> [sha256:<64-lowercase-hex>]" >&2
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage
  exit 2
fi

environment="$1"
digest="${2:-}"

if [[ "$environment" != "staging" && "$environment" != "prod" ]]; then
  usage
  exit 2
fi

path="deploy/k8s/overlays/$environment/kustomization.yaml"
if [[ ! -f "$path" ]]; then
  echo "Manifest not found: $path" >&2
  exit 1
fi

if [[ -z "$digest" ]]; then
  digest=$(git show "HEAD^:$path" 2>/dev/null | sed -nE 's/[[:space:]]*digest:[[:space:]]*(sha256:[0-9a-f]{64})/\1/p' | head -n 1)
fi

if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
  echo "A valid last-known-good digest is required: $digest" >&2
  usage
  exit 2
fi

python3 scripts/promote.py "$environment" \
  "$(sed -nE 's/[[:space:]]*newName:[[:space:]]*(.+)/\1/p' "$path" | head -n 1)" \
  "$digest"

git add -- "$path"
git diff --cached --quiet && {
  echo "Rollback would make no change; $environment already targets $digest" >&2
  exit 0
}

git commit -m "rollback($environment): restore $digest"
git push origin HEAD:main
