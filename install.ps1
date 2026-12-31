# Installs the packed Scout for Sandbox Mode only. Run ONLY when you mean to. Touches no other mod.
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <folder>    installs dist\Scout-<newest>
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <folder> -Remove    takes it out again
#   The runner is the folder with scripts\ and mods\. Without -Runner, runner-path.txt beside this file is read.
param([string]$Runner, [switch]$Remove, [ValidateSet('playstation', 'xbox')][string]$Prompts)
#   -Prompts playstation   Cross and Circle whatever the pad is reported as (kept in scripts\.data\Scout.json)
$ErrorActionPreference = 'Stop'
if (-not $Runner) {
    $saved = Join-Path $PSScriptRoot 'runner-path.txt'   # your own runner folder, one line. Git ignores it
    if (-not (Test-Path $saved)) { throw "Say where the game's runner is: -Runner <folder>, or write it in runner-path.txt." }
    $Runner = "$(Get-Content $saved -Raw -Encoding UTF8)".Trim().Trim('"')
}
$scripts = Join-Path $Runner 'scripts'
$sandbox = Join-Path $Runner 'mods\SandboxMode\mods'   # what Sandbox Mode loads only when the sandbox is opened
# The script goes last: VISE loads it the moment it appears.
$files = @(
    @{ from = 'ScoutSandbox.asi';  to = Join-Path $sandbox 'ScoutSandbox.asi' }
    @{ from = 'Scout\icon.png';    to = Join-Path $scripts 'Scout\icon.png' }
    @{ from = 'Scout\glyphs.png';  to = Join-Path $scripts 'Scout\glyphs.png' }
    @{ from = 'lib\scout_areas.luau'; to = Join-Path $scripts 'lib\scout_areas.luau' }
    @{ from = 'ScoutBackup.luau';  to = Join-Path $scripts 'ScoutBackup.luau' }
    @{ from = 'Scout.luau';        to = Join-Path $scripts 'Scout.luau' }
)
if ($Remove) {
    foreach ($f in $files[5], $files[4], $files[3], $files[1], $files[2], $files[0]) { if (Test-Path $f.to) { Remove-Item $f.to -Confirm:$false; Write-Host "Removed: $($f.to)" } }
    $folder = Join-Path $scripts 'Scout'
    if ((Test-Path $folder) -and -not (Get-ChildItem $folder -Force)) { Remove-Item $folder -Confirm:$false }
    Write-Host "Your saved locations stay in $scripts\.data (Scout.json and ScoutBackup.json)."
    return
}
if (-not (Test-Path (Join-Path $scripts 'lib\ui_kit_draw.luau'))) { throw "$scripts is not VISE's scripts folder (no lib\ui_kit_draw.luau)." }
if (-not ((Test-Path $sandbox) -and (Test-Path (Join-Path $Runner 'mods\SandboxMode.asi')))) { throw "Sandbox Mode is not installed in $Runner\mods. Scout would never start." }
$ini = Join-Path $Runner 'mods\SandboxMode\SandboxMode.ini'
if (Test-Path $ini) {
    $part = ''
    foreach ($line in Get-Content $ini) {
        if ($line -match '^\s*\[(.+?)\]') { $part = $Matches[1] }
        elseif ($line -match '^\s*ScoutSandbox\.asi\s*=\s*(\d+)') {
            if ($part -eq 'story' -and $Matches[1] -ne '0') { throw "SandboxMode.ini loads ScoutSandbox.asi in the story. Untick it there first." }
            if ($part -eq 'sandbox' -and $Matches[1] -eq '0') { throw "SandboxMode.ini keeps ScoutSandbox.asi out of the sandbox. Tick it there first." }
        }
    }
}
$dist = Get-ChildItem (Join-Path $PSScriptRoot 'dist') -Directory -Filter 'Scout-*' | Sort-Object { [version]$_.Name.Substring(6) } | Select-Object -Last 1
if (-not $dist) { throw 'Nothing packed yet. Run build.ps1 first.' }
foreach ($f in $files) { if (-not (Test-Path (Join-Path $dist.FullName $f.from))) { throw "$($dist.Name) has no $($f.from). Run build.ps1 again." } }
# The setting goes first, so it is there when Scout starts.
if ($Prompts) {
    $settings = Join-Path $scripts '.data\Scout.json'
    if (Test-Path $settings) { Write-Host "Left as it is: $settings already exists. Set ""prompts"" there." }
    else {
        New-Item -ItemType Directory -Force (Split-Path $settings -Parent) | Out-Null
        '{"prompts":"' + $Prompts + '"}' | Out-File $settings -Encoding ascii -NoNewline
        Write-Host "Setting written: $settings"
    }
}
$backup = Join-Path $PSScriptRoot "backups\$(Get-Date -Format 'yyyyMMdd-HHmmss')"
foreach ($data in 'Scout.json', 'ScoutBackup.json') {   # the saved locations: copied, never changed here
    $from = Join-Path $scripts ".data\$data"
    if (Test-Path $from) { New-Item -ItemType Directory -Force (Join-Path $backup 'data') | Out-Null; Copy-Item $from (Join-Path $backup 'data') }
}
New-Item -ItemType Directory -Force (Join-Path $scripts 'Scout') | Out-Null
foreach ($f in $files) {
    if (Test-Path $f.to) {
        $keep = Join-Path $backup $f.from
        New-Item -ItemType Directory -Force (Split-Path $keep -Parent) | Out-Null
        Copy-Item $f.to $keep
    }
    Copy-Item (Join-Path $dist.FullName $f.from) $f.to -Force
    Write-Host "Installed: $($f.to)"
}
if (Test-Path $backup) { Write-Host "The files that were there: $backup" }
