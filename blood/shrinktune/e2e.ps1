# End to end checks of the built shrinktune.exe with redirected input.
# Every case keeps the original, so nothing is ever sent to the Recycle Bin.
# Run from this folder after building: powershell -File e2e.ps1
$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'shrinktune.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Build first: $exe not found." }
$root = Join-Path ([IO.Path]::GetTempPath()) ('shrinktune-e2e-' + [guid]::NewGuid().ToString('N'))
$env:SHRINKTUNE_NO_OPEN = '1'
$script:failed = 0

function New-App([string]$name) {
    $app = Join-Path $root "$name\app"; $videos = Join-Path $root "$name\videos"
    New-Item -ItemType Directory -Force $app, $videos | Out-Null
    Copy-Item -LiteralPath $exe -Destination $app
    [pscustomobject]@{ Exe = Join-Path $app 'shrinktune.exe'; Config = Join-Path $app 'config.txt'; Videos = $videos }
}
function Set-Config($a) { Set-Content -LiteralPath $a.Config -Value "PastaVideos=$($a.Videos)" -Encoding UTF8 }
function Invoke-App($a, [string[]]$lines) {
    $ErrorActionPreference = 'Continue'   # ffmpeg writes its progress to stderr
    if ($lines.Count) { $out = $lines | & $a.Exe 2>&1 } else { $out = '' | cmd /c "`"$($a.Exe)`" < NUL" 2>&1 }
    [pscustomobject]@{ Code = $LASTEXITCODE; Text = ($out | Out-String) }
}
function Assert([string]$what, [bool]$ok) {
    if ($ok) { Write-Host "ok    $what" } else { Write-Host "FAIL  $what" -ForegroundColor Red; $script:failed++ }
}
function New-Clip([string]$path, [string]$crf = '18') {
    & ffmpeg -y -v error -f lavfi -i testsrc=size=640x360:d=2 -f lavfi -i sine=d=2 -shortest -c:v libx264 -crf $crf -c:a aac $path
}

try {
    $a = New-App 'no-input'
    $r = Invoke-App $a @()
    Assert 'first run with no input writes no config' ($r.Code -eq 1 -and -not (Test-Path -LiteralPath $a.Config))

    $a = New-App 'first-run'
    $r = Invoke-App $a @('C:\does-not-exist-shrinktune', "`"$($a.Videos)\`"")
    Assert 'first run asks again, then saves the folder' ($r.Text -match 'Folder not found' -and (Test-Path -LiteralPath $a.Config))
    Assert 'empty folder has nothing to convert' ($r.Code -eq 0 -and $r.Text -match 'No new videos')

    $a = New-App 'bad-folder'
    Set-Content -LiteralPath $a.Config -Value 'PastaVideos=C:\does-not-exist-shrinktune'
    $r = Invoke-App $a @('')
    Assert 'invalid folder is reported' ($r.Code -eq 1 -and $r.Text -match 'video folder is invalid')

    $a = New-App 'no-enter'
    Set-Config $a; $v = Join-Path $a.Videos 'x.mp4'; New-Clip $v
    $hash = (Get-FileHash -LiteralPath $v).Hash
    $r = Invoke-App $a @()
    Assert 'nothing is converted without ENTER' ((Get-FileHash -LiteralPath $v).Hash -eq $hash -and @(Get-ChildItem -LiteralPath $a.Videos).Count -eq 1)

    $a = New-App 'unreadable'
    Set-Config $a; Set-Content -LiteralPath (Join-Path $a.Videos 'junk.mp4') -Value 'junk'
    $r = Invoke-App $a @('')
    Assert 'unreadable source counts as a failure' ($r.Text -match '0 converted, 0 kept, 1 failed')

    $a = New-App 'larger'
    Set-Config $a; $v = Join-Path $a.Videos 'small.mp4'; New-Clip $v '51'
    $hash = (Get-FileHash -LiteralPath $v).Hash
    $r = Invoke-App $a @('')
    Assert 'a larger result keeps the original' ($r.Text -match 'not smaller' -and (Get-FileHash -LiteralPath $v).Hash -eq $hash -and @(Get-ChildItem -LiteralPath $a.Videos).Count -eq 1)
    $r = Invoke-App $a @('')
    Assert 'and it is not tried again' ($r.Text -match 'No new videos')

    $a = New-App 'read-only'
    Set-Config $a; $v = Join-Path $a.Videos 'ro clip.mp4'; New-Clip $v
    (Get-Item -LiteralPath $v).IsReadOnly = $true
    $hash = (Get-FileHash -LiteralPath $v).Hash
    $r = Invoke-App $a @('')
    $copy = Join-Path $a.Videos 'ro clip.converted.mp4'
    Assert 'a read-only original stays, with the converted file beside it' ((Get-FileHash -LiteralPath $v).Hash -eq $hash -and (Test-Path -LiteralPath $copy))
    $r = Invoke-App $a @('')
    Assert 'the second run skips it and says why' ($r.Text -match "Skipped: 'ro clip.mp4'" -and @(Get-ChildItem -LiteralPath $a.Videos).Count -eq 2)
    Remove-Item -LiteralPath $copy
    $r = Invoke-App $a @('')
    Assert 'deleting the copy converts it again' (Test-Path -LiteralPath $copy)
    (Get-Item -LiteralPath $v).IsReadOnly = $false
}
finally {
    Remove-Item Env:\SHRINKTUNE_NO_OPEN
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failed) { Write-Host "$script:failed failed"; exit 1 }
Write-Host 'all passed'
