# Preparar-PenDrive.ps1
# Converte os vídeos de uma pasta para MP3 128k (subpasta "radio"), formata um pen drive
# em FAT32 e copia as músicas para ele. Os vídeos originais não são alterados.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RadioUsb.ps1')

function Stop-Flow([string]$Message) {
    Write-Host ''
    Write-Host $Message -ForegroundColor Yellow
    exit 1
}

foreach ($tool in 'ffmpeg', 'ffprobe') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        Stop-Flow "'$tool' não foi encontrado. Instale com: winget install Gyan.FFmpeg (e reabra a janela)"
    }
}

# --- 1. Pasta dos vídeos ---
Write-Host '=== Pen drive para rádio ===' -ForegroundColor Cyan
$downloads = try { (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path } catch { Join-Path $env:USERPROFILE 'Downloads' }
$videosDir = [Environment]::GetFolderPath('MyVideos')

Write-Host ''
Write-Host 'Onde estão os vídeos?'
Write-Host "  1) Downloads  ($(@(Get-VideoFile $downloads).Count) vídeos)  $downloads"
Write-Host "  2) Vídeos     ($(@(Get-VideoFile $videosDir).Count) vídeos)  $videosDir"
Write-Host '  3) Digitar o caminho'
switch ((Read-Host 'Escolha 1, 2 ou 3').Trim()) {
    '1' { $folder = $downloads }
    '2' { $folder = $videosDir }
    '3' { $folder = ([string](Read-Host 'Caminho da pasta')).Trim().Trim('"') }
    default { Stop-Flow 'Opção inválida. Nada foi alterado.' }
}
if (-not $folder -or -not (Test-Path -LiteralPath $folder -PathType Container)) {
    Stop-Flow "Pasta não encontrada: '$folder'. Nada foi alterado."
}
$folder = (Resolve-Path -LiteralPath $folder).ProviderPath
$videos = @(Get-VideoFile $folder)
if (-not $videos) { Stop-Flow "Nenhum vídeo em: $folder" }

# --- 2. Conversão ---
$output = Join-Path $folder 'radio'
New-Item -ItemType Directory -Path $output -Force | Out-Null
Write-Host ''
Write-Host "Convertendo $($videos.Count) vídeo(s) para: $output"
$songs = @()
$failed = @()
$i = 0
foreach ($video in $videos) {
    $i++
    Write-Host "[$i/$($videos.Count)] $($video.Name)"
    $ErrorActionPreference = 'Continue'   # avisos do ffmpeg não podem interromper o lote
    $result = Convert-ToRadioMp3 -Video $video -OutputFolder $output
    $ErrorActionPreference = 'Stop'
    if ($result.Status -eq 'Failed') { $failed += $video.Name; Write-Host '    falhou' -ForegroundColor Red }
    else {
        $songs += Get-Item -LiteralPath $result.Path
        if ($result.Status -eq 'Existing') { Write-Host '    já convertido' }
    }
}
Write-Host ''
Write-Host "Músicas prontas: $($songs.Count). Falhas: $($failed.Count)."
$failed | ForEach-Object { Write-Host "  sem MP3: $_" -ForegroundColor Red }
if (-not $songs) { Stop-Flow 'Nenhuma música pronta. O pen drive não foi tocado.' }
$neededBytes = [uint64]($songs | Measure-Object Length -Sum).Sum

# --- 3. Escolha do pen drive ---
while ($true) {
    $all = @(Get-DriveVolume)
    $excluded = @(Get-PathDisk -Path $folder, $PSScriptRoot -Volume $all)
    $drives = @(Select-RadioCandidate -Volume $all -ExcludedDisk $excluded)
    if ($drives) { break }
    Write-Host ''
    Write-Host 'Nenhum pen drive encontrado (só aparecem pen drives USB de até 32 GB).' -ForegroundColor Yellow
    Write-Host 'O disco onde estão os vídeos ou este programa também não aparece.'
    if (([string](Read-Host 'Conecte o pen drive e digite R para procurar de novo (ou ENTER para sair)')).Trim() -ne 'R') {
        Stop-Flow "Nada foi formatado. As músicas estão em: $output"
    }
}

Write-Host ''
Write-Host 'Pen drives encontrados:'
for ($k = 0; $k -lt $drives.Count; $k++) {
    $d = $drives[$k]
    Write-Host ('  {0}) {1}:  {2}  {3}  {4:N1} GB' -f ($k + 1), $d.Letter, $d.Label, $d.DiskName, ($d.VolumeSize / 1GB))
}
$choice = 0
if (-not [int]::TryParse(([string](Read-Host 'Número do pen drive')).Trim(), [ref]$choice) -or $choice -lt 1 -or $choice -gt $drives.Count) {
    Stop-Flow 'Opção inválida. Nada foi formatado.'
}
$drive = $drives[$choice - 1]
if ($neededBytes -gt $drive.VolumeSize * 0.98) {
    Stop-Flow ('As músicas ({0:N1} GB) não cabem neste pen drive. Nada foi formatado.' -f ($neededBytes / 1GB))
}

# --- 4. Aviso e confirmação ---
$items = @(Get-ChildItem -LiteralPath "$($drive.Letter):\" -ErrorAction SilentlyContinue)
Write-Host ''
Write-Host '!!!  ATENÇÃO: VAI APAGAR TUDO, SEM VOLTA  !!!' -ForegroundColor White -BackgroundColor Red
Write-Host "Unidade : $($drive.Letter):" -ForegroundColor Yellow
Write-Host "Nome    : $($drive.Label)"
Write-Host "Aparelho: $($drive.DiskName)"
Write-Host ('Tamanho : {0:N1} GB, usados {1:N1} GB' -f ($drive.VolumeSize / 1GB), (($drive.VolumeSize - $drive.FreeSpace) / 1GB))
Write-Host "Arquivos e pastas na raiz: $($items.Count)"
$items | Select-Object -First 10 | ForEach-Object { Write-Host "  - $($_.Name)" }
if ($items.Count -gt 10) { Write-Host '  - ...' }
Write-Host ''
Write-Host 'Formato : FAT32, com o tamanho de alocação padrão do Windows'
Write-Host ''
Write-Host 'Confira no Explorador de Arquivos se esta é mesmo a letra do seu pen drive.' -ForegroundColor Yellow
$typed = Read-Host "Para FORMATAR, digite a letra da unidade ($($drive.Letter)). Qualquer outra coisa cancela"
if (-not (Test-Confirmation -Typed $typed -Letter $drive.Letter)) {
    Stop-Flow "Cancelado. Nada foi formatado. As músicas estão em: $output"
}

# --- 5. Formatação (pede administrador) ---
$identity = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((Get-DriveIdentity $drive)))
$helper = Join-Path $PSScriptRoot 'Formatar-PenDrive.ps1'
Write-Host 'O Windows vai pedir permissão de administrador para formatar.'
try {
    $process = Start-Process powershell.exe -Verb RunAs -Wait -PassThru `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$helper`" -Identity $identity"
} catch {
    Stop-Flow 'Permissão negada. Nada foi formatado.'
}
if ($process.ExitCode -ne 0) { Stop-Flow 'A formatação não foi concluída. Nada foi copiado.' }

# --- 6. Cópia e conferência ---
$volume = Get-Volume -DriveLetter $drive.Letter
if ($volume.FileSystem -ne 'FAT32') { Stop-Flow 'O pen drive não ficou em FAT32. Nada foi copiado.' }
Write-Host "Formatado: FAT32, alocação $($volume.AllocationUnitSize) bytes."
$root = "$($drive.Letter):\"
$i = 0
foreach ($song in $songs) {
    $i++
    Write-Host "Copiando [$i/$($songs.Count)] $($song.Name)"
    Copy-Item -LiteralPath $song.FullName -Destination $root
}
$wrong = @($songs | Where-Object {
    $copy = Join-Path $root $_.Name
    -not (Test-Path -LiteralPath $copy) -or (Get-Item -LiteralPath $copy).Length -ne $_.Length
})
if ($wrong) { Stop-Flow "$($wrong.Count) música(s) não foram copiadas corretamente." }

Write-Host ''
Write-Host "Pronto: $($songs.Count) música(s) no pen drive $($drive.Letter):. Use 'Ejetar' antes de retirar." -ForegroundColor Green
