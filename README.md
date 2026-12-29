# ShrinkTune

ShrinkTune is a small Windows desktop app for making everyday media files easier to share:

- **Video** - shrink videos with AV1 or H.264 and three compression levels.
- **MP3** - turn videos or audio into radio-friendly MP3 files at 128 or 192 kbps.
- **Image** - save a lighter copy, or crop for a LinkedIn banner, YouTube banner or avatar.

Originals are never modified. Converted videos and images go to `Videos\ShrinkTune` (or a folder you choose); MP3s go to the `Radio` subfolder inside it.

## Download and install

Download `ShrinkTune-Setup-<version>.exe` and `SHA256SUMS.txt` from the [Releases](https://github.com/cordeiro-labs/shrink-tune/releases) page, then run the installer.

- Installs for the current user in `%LOCALAPPDATA%\Programs\ShrinkTune`; no administrator rights needed.
- Creates a Start Menu shortcut and an optional Desktop shortcut.
- Includes `ffmpeg.exe` and `ffprobe.exe`, so no separate FFmpeg install is needed.
- Uninstall from **Settings > Apps** (or **Apps & features**). Your settings and output folders are kept.
- Requires 64-bit Windows 10 or 11 and the Microsoft Edge WebView2 Runtime. Windows 11 usually has WebView2 already; the installer shows a warning with a download link if it is missing.

### Windows SmartScreen warning

ShrinkTune is currently distributed **without a code-signing certificate**. Windows may show **"Windows protected your PC"** when you open the installer. Click **More info**, check the app name and publisher, then **Run anyway**.

To verify the installer you downloaded, compare its SHA-256 with `SHA256SUMS.txt` from the same release:

```powershell
Get-FileHash .\ShrinkTune-Setup-<version>.exe -Algorithm SHA256
```

The two hashes must match.

## How to use

1. Open ShrinkTune and pick **Video**, **MP3** or **Image**.
2. Drag files onto the window (or use the picker). Each file is processed separately; the original stays untouched.
3. Check the result in the list. **Open folder** opens the output folder; **Change folder** picks another destination.
4. Use **Options** to change compression level, format, MP3 quality or whether converted originals go to the Recycle Bin.

### Video

- **Smaller (AV1)** uses NVIDIA NVENC AV1 and needs a recent NVIDIA graphics card. If conversion fails on your PC, use H.264 instead.
- **Plays anywhere (H.264)** uses libx264 and works on any supported PC.
- Compression levels: **Light**, **Medium** (default) and **Strong**.
- Before converting, ShrinkTune tests whether the result would actually be smaller. If it would not, the original is kept and nothing is written.
- Every result is verified (codec, audio when present, duration, marker and a full decode) before it is saved. Move to Recycle Bin is optional and off by default.

### MP3

- **Better - 192 kbps** (default) or **Radio safe - 128 kbps**.
- Accepts video and common audio formats; output goes to the `Radio` folder inside the output folder.
- A file already converted at the same rate is not written again.

### Image

- **Just lighter** keeps the size and makes a smaller copy.
- **LinkedIn banner** (1584x396), **YouTube banner** (2560x1440) and **Avatar** (800x800) crop and resize.
- Camera metadata such as GPS position is not copied.

## Build from source

Requirements:

- Windows 10/11 x64
- [Blood](https://blood-lang.org) 0.0.25, installed at `%LOCALAPPDATA%\Programs\Blood\bin\blood.exe` (the path used by `build-window.ps1`)
- Node.js LTS and npm for the SvelteKit page
- FFmpeg on `PATH` for the automated tests

```powershell
cd blood\shrinktune
powershell -ExecutionPolicy Bypass -File .\build-window.ps1
.\dist\ShrinkTune.exe
```

`build-window.ps1` downloads the Microsoft WebView2 loader on the first build, compiles the Blood code to `dist\ShrinkTune.exe`, installs npm dependencies if needed, and builds the SvelteKit page into `dist\ui.html`.

### Build the installer

Requires [Inno Setup 6](https://jrsoftware.org/isinfo.php) installed. From the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\blood\shrinktune\installer\build-installer.ps1
```

The script builds the window, downloads the pinned FFmpeg 9.1 essentials build (and verifies its SHA-256), and writes `blood\shrinktune\dist\ShrinkTune-Setup-<version>.exe`. If `ISCC.exe` is not found automatically, pass `-Iscc <path>`.

### Tests

```powershell
cd blood\shrinktune
& "$env:LOCALAPPDATA\Programs\Blood\bin\blood.exe" test
node e2e-window.js
node e2e-media.js
```

The end-to-end tests generate their own media files and need FFmpeg on `PATH` and a built `dist\`.

## License and third-party notices

ShrinkTune source code is released under the [MIT License](LICENSE).

The installer bundles third-party components under their own licenses:

- **FFmpeg 9.1 essentials build** (`ffmpeg.exe`, `ffprobe.exe`) - GNU General Public License v3. The installed app includes the full license, build README and notice in `licenses\`; the notice is also in `blood\shrinktune\installer\FFMPEG-NOTICE.txt`. FFmpeg source and build scripts: <https://ffmpeg.org/download.html> and <https://www.gyan.dev/ffmpeg/builds/>.
- **Anybody font** - SIL Open Font License 1.1; see `blood\shrinktune\ui\FONT-LICENSE.txt`.
- **Microsoft Edge WebView2 Loader** - redistributable as part of WebView2.

ShrinkTune runs FFmpeg as a separate program and does not link against FFmpeg libraries.

## Legacy command-line scripts

The original PowerShell scripts are still in the repository root:

- `Converter Videos.bat` with `Converter-Videos.ps1`: convert a folder of `.mp4` files from a console. Copy `config.example.txt` to `config.txt` and set `PastaVideos`; requires FFmpeg on `PATH`.
- `Preparar Pen Drive.bat`: convert videos to MP3 and prepare a FAT32 USB drive for a radio (formatting is destructive and requires administrator rights).
