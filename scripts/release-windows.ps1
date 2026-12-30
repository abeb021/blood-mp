#Requires -Version 5.1
<#
.SYNOPSIS
    Build a Windows x86_64 release zip for blood-mp.
.DESCRIPTION
    Creates dist\blood-mp-<version>-windows-x86_64.zip containing blood-mp.exe,
    libmpv-2.dll (copied beside the executable), license and documentation.
#>
[CmdletBinding()]
param(
    [string]$Binary = "",
    [string]$Version = "",
    [string]$LibMpv = "",
    [string]$OutDir = "dist"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Binary)) { $Binary = Join-Path $root "build\blood-mp.exe" }
if ([string]::IsNullOrWhiteSpace($LibMpv)) { $LibMpv = Join-Path $root "libmpv-2.dll" }

if ([string]::IsNullOrWhiteSpace($Version)) {
    $manifest = Get-Content -LiteralPath (Join-Path $root "package.blood") -Raw
    if ($manifest -match 'version:\s*"([^"]+)"') {
        $Version = $Matches[1]
    } else {
        throw "could not read version from package.blood"
    }
}
$Version = $Version.TrimStart("v")
if ($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$') {
    throw "invalid version: $Version"
}

$Binary = [System.IO.Path]::GetFullPath($Binary)
$LibMpv = [System.IO.Path]::GetFullPath($LibMpv)
if (-not (Test-Path -LiteralPath $Binary -PathType Leaf)) { throw "binary not found: $Binary" }
if (-not (Test-Path -LiteralPath $LibMpv -PathType Leaf)) { throw "libmpv DLL not found: $LibMpv" }

$outPath = [System.IO.Path]::GetFullPath($OutDir)
New-Item -ItemType Directory -Force -Path $outPath | Out-Null

$workdir = Join-Path ([System.IO.Path]::GetTempPath()) ("blood-mp-release-win-" + [Guid]::NewGuid().ToString("N"))
$pkgdirName = "blood-mp-$Version"
$pkgdir = Join-Path $workdir $pkgdirName
$zipName = "blood-mp-$Version-windows-x86_64.zip"
$zipPath = Join-Path $outPath $zipName

New-Item -ItemType Directory -Force -Path $pkgdir | Out-Null
try {
    Copy-Item -LiteralPath $Binary -Destination (Join-Path $pkgdir "blood-mp.exe")
    Copy-Item -LiteralPath $LibMpv -Destination (Join-Path $pkgdir "libmpv-2.dll")
    foreach ($doc in @("LICENSE", "README.md", "CHANGELOG.md")) {
        Copy-Item -LiteralPath (Join-Path $root $doc) -Destination (Join-Path $pkgdir $doc)
    }
    $readme = @"
blood-mp $Version for Windows x86_64 (Windows 10 or newer)

Extract this folder and run blood-mp.exe. libmpv-2.dll is included beside it.

From a terminal:
  .\blood-mp.exe film.mkv

Config directory: %APPDATA%\blood-mp
Resume positions: %LOCALAPPDATA%\blood-mp\resume.tsv
"@
    Set-Content -LiteralPath (Join-Path $pkgdir "README-windows.txt") -Value $readme -Encoding ASCII
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($workdir, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $true)
} finally {
    if (Test-Path -LiteralPath $workdir) { Remove-Item -LiteralPath $workdir -Recurse -Force }
}

Write-Host "release-windows: wrote $zipPath"
