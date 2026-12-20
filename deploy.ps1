# Copy the addon into the game's AddOns folder and check every file arrived intact.
# Usage: .\deploy.ps1   (or .\deploy.ps1 -AddOns "X:\path\to\Interface\AddOns")
# Without -AddOns it reads the path from deploy.local.txt (first line; not committed), else the default install path.
param(
    [string]$AddOns = ""
)
$ErrorActionPreference = "Stop"
if (-not $AddOns) {
    $local = Join-Path $PSScriptRoot "deploy.local.txt"
    $AddOns = if (Test-Path $local) { (Get-Content $local -TotalCount 1).Trim() }
              else { "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns" }
}
$src = Join-Path $PSScriptRoot "src\WarsongLootGoblins"
$dst = Join-Path $AddOns "WarsongLootGoblins"

if (-not (Test-Path $AddOns)) { throw "AddOns folder not found: $AddOns" }
New-Item -ItemType Directory -Force -Path $dst | Out-Null

$tocChanged = $false
$newFiles = @()
foreach ($f in Get-ChildItem $src -File) {
    $target = Join-Path $dst $f.Name
    if (-not (Test-Path $target)) { $newFiles += $f.Name }
    elseif ($f.Extension -eq ".toc" -and (Get-FileHash $f.FullName).Hash -ne (Get-FileHash $target).Hash) { $tocChanged = $true }
    Copy-Item $f.FullName $target -Force
}

$bad = @()
foreach ($f in Get-ChildItem $src -File) {
    if ((Get-FileHash $f.FullName).Hash -ne (Get-FileHash (Join-Path $dst $f.Name)).Hash) { $bad += $f.Name }
}
if ($bad.Count -gt 0) { throw "Copy mismatch: $($bad -join ', ')" }

Write-Host "Deployed $((Get-ChildItem $src -File).Count) files to $dst"
if ($newFiles.Count -gt 0 -or $tocChanged) {
    Write-Host "New files or .toc changed: RESTART the game (a /reload won't load them)." -ForegroundColor Yellow
} else {
    Write-Host "Only existing files changed: /reload in game is enough." -ForegroundColor Green
}
