<#
.SYNOPSIS
  Stores the Apple signing details for Edge IT Vault (iOS) as GitHub secrets of the apple-signing environment.

.DESCRIPTION
  Run once, on Jeff's PC, after creating an App Store Connect API key:

      powershell -ExecutionPolicy Bypass -File Set-AppleSecrets.ps1

  Before running it:
    1. App Store Connect > Users and Access > Integrations > App Store Connect API > Team Keys >
       Generate API Key (the + button). Name: "Edge IT Vault CI". Access: Admin.
       (Admin is needed so Xcode can register the app ids and app group and use Apple's
       cloud-managed distribution certificate.)
    2. Download the key (AuthKey_XXXXXXXXXX.p8). Apple lets you download it only once.
    3. Note the Key ID (in the list) and the Issuer ID (above the list).
    4. Team ID: developer.apple.com/account > Membership details > Team ID (10 characters).

  What it does:
    - Finds the newest AuthKey_*.p8 in your Downloads folder (or asks for the path).
    - Asks for the Team ID, Key ID and Issuer ID. Typing shows one * per character.
    - Sets EDGE_APPLE_TEAM_ID, EDGE_ASC_KEY_ID, EDGE_ASC_ISSUER_ID and EDGE_ASC_KEY_P8 on
      Edge-IT-KY/edge-vault-ios through the GitHub CLI. Values go to gh on stdin, never on the
      command line, and are not printed.

  The environment must exist first (Docs/EDGE-APP-STORE.md, "Secrets").

  Afterwards: attach the .p8 to a new item "Apple App Store Connect API key (Edge IT Vault CI)"
  in the Edge IT vault (with the Key ID and Issuer ID in the notes), then delete it from Downloads.
  Never commit it.

  Needs: the GitHub CLI (gh), signed in with access to Edge-IT-KY/edge-vault-ios.
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Edge-IT-KY/edge-vault-ios',
    [string]$EnvName = 'apple-signing',
    [string]$KeyFile
)
$ErrorActionPreference = 'Stop'

function Read-Masked([string]$Prompt) {
    # Shows one * per character so you can see how much you have typed.
    Write-Host -NoNewline "${Prompt}: "
    $sb = New-Object System.Text.StringBuilder
    while ($true) {
        $k = [Console]::ReadKey($true)
        if ($k.Key -eq 'Enter') { Write-Host ''; break }
        if ($k.Key -eq 'Backspace') {
            if ($sb.Length -gt 0) { [void]$sb.Remove($sb.Length - 1, 1); Write-Host -NoNewline "`b `b" }
            continue
        }
        if ([char]::IsControl($k.KeyChar)) { continue }
        [void]$sb.Append($k.KeyChar)
        Write-Host -NoNewline '*'
    }
    return $sb.ToString().Trim()
}

function Set-Secret([string]$Name, [string]$Value) {
    $Value | gh secret set $Name --repo $Repo --env $EnvName
    if ($LASTEXITCODE -ne 0) { throw "gh could not set $Name" }
    Write-Host "  set $Name"
}

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw "GitHub CLI not found. Install with:  winget install GitHub.cli  then run:  gh auth login"
}
gh repo view $Repo --json name | Out-Null
if ($LASTEXITCODE -ne 0) { throw "gh cannot see $Repo. Run 'gh auth login' with an account that has access." }

if (-not $KeyFile) {
    $downloads = Join-Path $env:USERPROFILE 'Downloads'
    $found = Get-ChildItem $downloads -Filter 'AuthKey_*.p8' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($found) {
        $KeyFile = $found.FullName
        Write-Host "Found key file: $KeyFile"
    } else {
        $KeyFile = Read-Host 'Path to AuthKey_XXXXXXXXXX.p8'
    }
}
if (-not (Test-Path $KeyFile)) { throw "Key file not found: $KeyFile" }
$p8 = (Get-Content -Raw $KeyFile).Trim()
if ($p8 -notmatch 'BEGIN PRIVATE KEY') { throw "$KeyFile does not look like an App Store Connect .p8 key." }
$guessId = if ((Split-Path $KeyFile -Leaf) -match 'AuthKey_([A-Z0-9]+)\.p8') { $Matches[1] } else { '' }

$team = Read-Masked 'Apple Team ID (10 characters)'
if ($team -notmatch '^[A-Z0-9]{10}$') { throw "Team ID should be 10 letters/digits." }
$keyId = Read-Masked "Key ID$(if ($guessId) { " (Enter = $guessId from the file name)" })"
if (-not $keyId) { $keyId = $guessId }
if ($keyId -notmatch '^[A-Z0-9]{8,12}$') { throw "Key ID looks wrong." }
$issuer = Read-Masked 'Issuer ID (looks like 1a2b3c4d-....)'
if ($issuer -notmatch '^[0-9a-fA-F-]{36}$') { throw "Issuer ID should be a 36-character UUID." }

Write-Host "Setting secrets on $Repo ..."
Set-Secret 'EDGE_APPLE_TEAM_ID' $team
Set-Secret 'EDGE_ASC_KEY_ID' $keyId
Set-Secret 'EDGE_ASC_ISSUER_ID' $issuer
Set-Secret 'EDGE_ASC_KEY_P8' $p8
Write-Host ''
Write-Host 'Done. Next: save the .p8 in the Edge IT vault, delete it from Downloads, and tell Claude.'
