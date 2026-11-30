param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("staging", "prod")]
    [string]$Environment,

    [Parameter(Mandatory = $true)]
    [ValidatePattern("^sha256:[0-9a-f]{64}$")]
    [string]$Digest
)

$ErrorActionPreference = "Stop"
$path = "deploy/k8s/overlays/$Environment/kustomization.yaml"
$authorName = git config user.name
$authorEmail = git config user.email
if (-not $authorName -or -not $authorEmail) {
    throw "Set git config user.name and git config user.email before creating a rollback commit."
}
if (-not (Test-Path -LiteralPath $path)) {
    throw "Manifest not found: $path"
}

$content = Get-Content -LiteralPath $path -Raw
$updated = [regex]::Replace($content, '(?m)^(\s*digest:\s*)sha256:[0-9a-f]{64}$', "`$1$Digest")
if ($updated -eq $content) {
    throw "No image digest was updated in $path"
}
Set-Content -LiteralPath $path -Value $updated -NoNewline
git add -- $path
git commit -m "rollback($Environment): restore $Digest"
git push origin HEAD:main
