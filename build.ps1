# Checks, tests and packs Scout into dist\. Never touches the game.
#   powershell -ExecutionPolicy Bypass -File build.ps1 -Vise <VISE 0.9.10 folder>
#   -Luau <folder> has luau.exe and luau-compile.exe (default tools\luau: run tools\get_luau.ps1 once)
param([string]$Vise = $env:SCOUT_VISE, [string]$Luau)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not $Vise) { $Vise = Join-Path $root '..\vise' }
if (-not $Luau) { $Luau = Join-Path $root 'tools\luau' }
if (-not (Test-Path (Join-Path $Vise 'tools\vise-manage.py'))) { throw "No VISE in $Vise. Give its folder with -Vise." }
if (-not (Test-Path (Join-Path $Luau 'luau.exe'))) { throw "No luau.exe in $Luau. Run tools\get_luau.ps1 or give its folder with -Luau." }
$env:SCOUT_VISE = (Resolve-Path $Vise).Path
function Assert-Step($name) { if ($LASTEXITCODE -ne 0) { throw "$name failed. Nothing was packed." }; Write-Host "OK  $name" }

foreach ($f in 'Scout.luau', 'ScoutBackup.luau', 'lib\scout_areas.luau') {
    & (Join-Path $Luau 'luau-compile.exe') --binary (Join-Path $root "scripts\$f") | Out-Null
    Assert-Step "compiles: $f"
}
# Checked beside VISE's own library, as in the game: "require" looks in one lib folder for both.
$check = Join-Path $root 'build\check'
if (Test-Path $check) { Remove-Item $check -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force $check | Out-Null
$lib = @('lib', 'scripts\lib') | ForEach-Object { Join-Path $Vise $_ } | Where-Object { Test-Path (Join-Path $_ 'ui_kit_draw.luau') } | Select-Object -First 1
if (-not $lib) { throw "No VISE library in $Vise." }
Copy-Item $lib (Join-Path $check 'lib') -Recurse
Copy-Item (Join-Path $root 'scripts\*') $check -Recurse -Force
& python -I (Join-Path $Vise 'tools\vise-manage.py') validate --repo $Vise $check
Assert-Step "VISE's own check (native names only, not their arguments)"
& python (Join-Path $root 'tests\run_tests.py') (Join-Path $Luau 'luau.exe')
Assert-Step 'simulated tests and native arguments'
& python (Join-Path $root 'tests\test_regressions.py') (Join-Path $Luau 'luau.exe')
Assert-Step 'every earlier fault is seen by its test'
& python (Join-Path $root 'tests\test_install.py')
Assert-Step 'installer, on a made-up runner'

$marker = Join-Path $root 'build\ScoutSandbox.asi'
& python (Join-Path $root 'tools\make_marker.py') $marker
Assert-Step 'sandbox marker made'
& python (Join-Path $root 'tests\test_marker.py') $marker
Assert-Step 'sandbox marker, loaded by Windows outside the game'

$version = [regex]::Match((Get-Content (Join-Path $root 'scripts\Scout.luau') -Raw), 'VERSION = "([\d.]+)"').Groups[1].Value
$dist = Join-Path $root "dist\Scout-$version"
if (Test-Path $dist) { Remove-Item $dist -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force (Join-Path $dist 'Scout'), (Join-Path $dist 'lib') | Out-Null
Copy-Item (Join-Path $root 'scripts\Scout.luau'), (Join-Path $root 'scripts\ScoutBackup.luau') $dist
Copy-Item (Join-Path $root 'scripts\lib\scout_areas.luau') (Join-Path $dist 'lib')
Copy-Item $marker $dist
Copy-Item (Join-Path $root 'scripts\Scout\*.png') (Join-Path $dist 'Scout')
$sums = Get-ChildItem $dist -Recurse -File | ForEach-Object { "$((Get-FileHash $_.FullName).Hash.ToLower())  $($_.FullName.Substring($dist.Length + 1))" }
$sums | Out-File (Join-Path $dist 'SHA256SUMS.txt') -Encoding ascii
Write-Host "Packed: $dist"
