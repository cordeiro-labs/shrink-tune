# Builds the per-user ShrinkTune installer. Needs Inno Setup 6 (ISCC.exe) and network
# access the first time to download the FFmpeg essentials build.
param(
    [string]$Version = '',
    [string]$Iscc = $env:ISCC,
    [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$root = Split-Path $here -Parent
$vendor = Join-Path $root 'vendor\ffmpeg'
$ffmpegUrl = 'https://www.gyan.dev/ffmpeg/builds/packages/ffmpeg-9.1-essentials_build.zip'
$ffmpegSha256 = 'b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd'
$ffmpegPrefix = 'ffmpeg-9.1-essentials_build/'

if (-not $Version) {
    $package = Get-Content (Join-Path $root 'package.blood') -Raw
    if ($package -match 'version:\s*"([^"]+)"') { $Version = $Matches[1] } else { throw 'version not found in package.blood' }
}

if (-not $SkipBuild) {
    & (Join-Path $root 'build-window.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'window build failed' }
}
foreach ($name in 'ShrinkTune.exe', 'ui.html', 'WebView2Loader.dll') {
    if (-not (Test-Path (Join-Path $root "dist\$name"))) { throw "missing dist\$name; run without -SkipBuild" }
}

if (-not (Test-Path (Join-Path $vendor 'ffmpeg.exe'))) {
    New-Item -ItemType Directory -Force $vendor | Out-Null
    $zip = Join-Path $root 'vendor\ffmpeg-9.1-essentials_build.zip'
    if (-not (Test-Path $zip)) {
        Write-Host "Downloading FFmpeg essentials build..."
        Invoke-WebRequest -UseBasicParsing -Uri $ffmpegUrl -OutFile $zip
    }
    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
    if ($hash -ne $ffmpegSha256) { throw "FFmpeg zip SHA256 mismatch: $hash" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $map = @{
            'bin/ffmpeg.exe' = 'ffmpeg.exe'
            'bin/ffprobe.exe' = 'ffprobe.exe'
            'LICENSE' = 'FFMPEG-LICENSE.txt'
            'README.txt' = 'FFMPEG-README.txt'
        }
        foreach ($entry in $archive.Entries) {
            $tail = $entry.FullName.Substring($ffmpegPrefix.Length)
            if ($entry.FullName.StartsWith($ffmpegPrefix) -and $map.ContainsKey($tail)) {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $vendor $map[$tail]), $true)
            }
        }
    } finally { $archive.Dispose() }
}
foreach ($name in 'ffmpeg.exe', 'ffprobe.exe', 'FFMPEG-LICENSE.txt', 'FFMPEG-README.txt') {
    if (-not (Test-Path (Join-Path $vendor $name))) { throw "missing vendor\ffmpeg\$name" }
}

if (-not $Iscc) {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
    )
    $Iscc = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}
if (-not $Iscc -or -not (Test-Path $Iscc)) { throw 'ISCC.exe not found; install Inno Setup 6 or pass -Iscc <path>' }

& $Iscc "/DAppVersion=$Version" (Join-Path $here 'ShrinkTune.iss')
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compile failed' }
"built $(Join-Path $root "dist\ShrinkTune-Setup-$Version.exe")"
