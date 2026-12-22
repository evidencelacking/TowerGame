# Installs or updates SkyTower on this PC from the folder this script sits in (Windows PowerShell 5.1).
#   powershell -ExecutionPolicy Bypass -File "$env:OneDrive\SkyTower\install.ps1"
# Safe to run again: it unpacks to a temporary folder first and swaps it in only when that worked.
# Saves and settings live in %APPDATA%\Tower Game, outside the install folder, and are never touched.
param(
    [string]$Source = $PSScriptRoot,
    [string]$Target = (Join-Path $env:LOCALAPPDATA 'Programs\SkyTower'),
    [string]$ShortcutFolder = [Environment]::GetFolderPath('Programs')
)

$ErrorActionPreference = 'Stop'

function Stop-Install([string]$Message) {
    Write-Host "Install failed: $Message" -ForegroundColor Red
    exit 1
}

$latestFile = Join-Path $Source 'latest.txt'
if (-not (Test-Path -LiteralPath $latestFile)) { Stop-Install "latest.txt not found in $Source. Has OneDrive finished syncing?" }
$zipName = (Get-Content -LiteralPath $latestFile -TotalCount 1).Trim()
$zip = Join-Path $Source $zipName
if (-not (Test-Path -LiteralPath $zip)) { Stop-Install "$zipName is not in $Source yet. Has OneDrive finished syncing?" }

$staging = "$Target.new"
$backup = "$Target.old"
foreach ($leftover in @($staging, $backup)) {
    if (Test-Path -LiteralPath $leftover) { Remove-Item -LiteralPath $leftover -Recurse -Force }
}

try {
    New-Item -ItemType Directory -Path $staging -Force | Out-Null
    Expand-Archive -LiteralPath $zip -DestinationPath $staging -Force
    if (-not (Test-Path -LiteralPath (Join-Path $staging 'SkyTower.exe'))) { throw "$zipName does not contain SkyTower.exe." }
    Set-Content -LiteralPath (Join-Path $staging 'version.txt') -Value $zipName
} catch {
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
    Stop-Install $_.Exception.Message
}

$hadOld = Test-Path -LiteralPath $Target
try {
    if ($hadOld) { Move-Item -LiteralPath $Target -Destination $backup }
    Move-Item -LiteralPath $staging -Destination $Target
} catch {
    $reason = $_.Exception.Message
    if ((-not (Test-Path -LiteralPath $Target)) -and (Test-Path -LiteralPath $backup)) { Move-Item -LiteralPath $backup -Destination $Target }
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
    Stop-Install "could not replace the old install (is the game still running?). $reason"
}
if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }

$exe = Join-Path $Target 'SkyTower.exe'
New-Item -ItemType Directory -Path $ShortcutFolder -Force | Out-Null
$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut((Join-Path $ShortcutFolder 'SkyTower.lnk'))
$link.TargetPath = $exe
$link.WorkingDirectory = $Target
$link.Description = 'SkyTower'
$link.Save()

if ($hadOld) { $verb = 'Updated' } else { $verb = 'Installed' }
Write-Host "$verb $zipName in $Target"
Write-Host "Start menu shortcut: $(Join-Path $ShortcutFolder 'SkyTower.lnk')"
