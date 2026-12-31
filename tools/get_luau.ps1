# Downloads the official Luau 0.751 command-line tools into tools\luau, checks them, and keeps them out of Git.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$ProgressPreference = 'SilentlyContinue'
$url = 'https://github.com/luau-lang/luau/releases/download/0.751/luau-windows.zip'
$expected = '07381C4C45006CBF4E26082729163AD89A7DEA41430430C5DBB1322AB99E1752'
$to = Join-Path $PSScriptRoot 'luau'
$zip = Join-Path ([IO.Path]::GetTempPath()) "luau-0.751-$PID.zip"
try {
    Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
    if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $expected) { throw 'The download is not the expected file. Nothing was unpacked.' }
    Expand-Archive $zip $to -Force
    Write-Host "Luau 0.751 is in $to"
} finally { if (Test-Path $zip) { Remove-Item $zip } }
