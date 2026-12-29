# Builds the desktop window into dist\. Downloads Microsoft's WebView2 loader once.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$vendor = "$here\vendor"; $dist = "$here\dist"
$version = '1.0.4443.33'
if (-not (Test-Path "$vendor\WebView2Loader.dll.lib")) {
    New-Item -ItemType Directory -Force $vendor | Out-Null
    $zip = "$vendor\webview2.zip"
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg" -OutFile $zip -UseBasicParsing
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    foreach ($name in 'WebView2Loader.dll', 'WebView2Loader.dll.lib') {
        $entry = $archive.Entries | Where-Object FullName -eq "build/native/x64/$name"
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, "$vendor\$name", $true)
    }
    $archive.Dispose()
}
New-Item -ItemType Directory -Force $dist | Out-Null
Push-Location $here
try {
    & "$env:LOCALAPPDATA\Programs\Blood\bin\blood.exe" build shrinktune.window.main -o dist\ShrinkTune.exe
    if ($LASTEXITCODE -ne 0) { throw 'build failed' }
# Mark the window as a GUI program so no console opens. The package's linker flags
# would also apply to the console converter, so the PE header field is set here.
$exe = Join-Path $PSScriptRoot 'dist\ShrinkTune.exe'
$bytes = [IO.File]::ReadAllBytes($exe)
$subsystem = [BitConverter]::ToInt32($bytes, 0x3C) + 0x5C
if ($bytes[$subsystem] -ne 3) { throw 'unexpected PE subsystem' }
$bytes[$subsystem] = 2
[IO.File]::WriteAllBytes($exe, $bytes)
} finally { Pop-Location }
Copy-Item "$vendor\WebView2Loader.dll", "$here\ui\ShrinkTune.ico" $dist -Force
# The page is a SvelteKit app built into one file.
Push-Location "$here\web"
try {
    if (-not (Test-Path node_modules)) { npm ci --no-audit --no-fund; if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' } }
    npm run build | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'page build failed' }
} finally { Pop-Location }
Copy-Item "$here\web\build\index.html" "$dist\ui.html" -Force
"built $dist"
