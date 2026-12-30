<#
.SYNOPSIS
  Makes the signing key for Edge IT Vault for Safari and stores it as the GitHub secret EDGE_MAC_SIGNING_KEY
  of the apple-signing environment.

.DESCRIPTION
  Run once, on Jeff's PC:

      powershell -ExecutionPolicy Bypass -File Set-MacSigningKey.ps1

  The key is a new RSA 2048 private key made in memory. It goes to gh on stdin: it is never printed, written to a
  file or put on a command line. The "Safari app (Mac App Store)" workflow reuses the Apple certificates that belong
  to this key, so run this only once. GitHub cannot show a secret again; if the key has to be replaced, run with
  -Replace and free one Mac app and one Mac installer certificate slot first (needs Jeff's OK), because the next run
  makes two new certificates.

  Needs: Node.js and the GitHub CLI (gh), signed in with access to Edge-IT-KY/edge-vault-ios.
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Edge-IT-KY/edge-vault-ios',
    [string]$EnvName = 'apple-signing',
    [switch]$Replace
)
$ErrorActionPreference = 'Stop'
$name = 'EDGE_MAC_SIGNING_KEY'

foreach ($tool in 'gh', 'node') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool not found." }
}
# Look in both places: an older copy may still be a repository secret, and its certificates are in use.
$have = @(gh secret list --repo $Repo)
if ($LASTEXITCODE -ne 0) { throw "gh cannot list secrets on $Repo. Run 'gh auth login' with an account that has access." }
$have += @(gh secret list --repo $Repo --env $EnvName)
if ($LASTEXITCODE -ne 0) { throw "gh cannot list secrets of the $EnvName environment on $Repo. Create it first." }
if (($have | Where-Object { $_ -match "^$name\s" }) -and -not $Replace) {
    throw "$name is already set on $Repo. Nothing changed. Use -Replace only if the key must be replaced."
}

$js = "process.stdout.write(require('crypto').generateKeyPairSync('rsa',{modulusLength:2048}).privateKey.export({type:'pkcs8',format:'pem'}))"
$pem = (node -e $js) -join "`n"
if ($LASTEXITCODE -ne 0 -or $pem -notmatch 'BEGIN PRIVATE KEY') { throw 'Could not make the key.' }
$pem | gh secret set $name --repo $Repo --env $EnvName
if ($LASTEXITCODE -ne 0) { throw "gh could not set $name" }
$pem = $null
Write-Host "Done: $name is set on $Repo."
