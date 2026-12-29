# RadioUsb.ps1
# Funções usadas por Preparar-PenDrive.ps1 e Formatar-PenDrive.ps1. Não faz nada sozinho.

$script:MaxDriveBytes = 32GB
$script:VideoExtensions = '.mp4', '.mkv', '.avi', '.mov', '.wmv', '.webm', '.flv', '.m4v'

# Lê os volumes com letra do PC, com os dados do disco de cada um. Só leitura.
function Get-DriveVolume {
    foreach ($disk in @(Get-Disk -ErrorAction SilentlyContinue)) {
        foreach ($part in @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue)) {
            if (-not [char]::IsLetter([char]$part.DriveLetter)) { continue }
            $vol = Get-Volume -DriveLetter $part.DriveLetter -ErrorAction SilentlyContinue
            if (-not $vol) { continue }
            [pscustomobject]@{
                Letter     = ([string]$part.DriveLetter).ToUpper()
                Label      = [string]$vol.FileSystemLabel
                FileSystem = [string]$vol.FileSystem
                DriveType  = [string]$vol.DriveType
                VolumeSize = [uint64]$vol.Size
                FreeSpace  = [uint64]$vol.SizeRemaining
                VolumeId   = [string]$vol.UniqueId
                Offset     = [uint64]$part.Offset
                DiskNumber = [int]$disk.Number
                DiskName   = [string]$disk.FriendlyName
                DiskId     = [string]$disk.UniqueId
                DiskSize   = [uint64]$disk.Size
                BusType    = [string]$disk.BusType
                IsSystem   = [bool]$disk.IsSystem
                IsBoot     = [bool]$disk.IsBoot
            }
        }
    }
}

# Só pen drive: USB, removível, até 32 GB, fora do sistema e fora dos discos excluídos.
function Select-RadioCandidate {
    param([object[]]$Volume, [int[]]$ExcludedDisk = @())
    $Volume | Where-Object {
        $_ -and
        $_.BusType -eq 'USB' -and
        $_.DriveType -eq 'Removable' -and
        -not $_.IsSystem -and -not $_.IsBoot -and
        $_.DiskSize -gt 0 -and $_.DiskSize -le $script:MaxDriveBytes -and
        $_.VolumeSize -gt 0 -and
        $ExcludedDisk -notcontains $_.DiskNumber
    }
}

# Número dos discos onde estão os caminhos dados (para nunca formatar a origem).
function Get-PathDisk {
    param([string[]]$Path, [object[]]$Volume)
    foreach ($p in $Path) {
        if ($p -match '^([A-Za-z]):') {
            $letter = $Matches[1].ToUpper()
            $Volume | Where-Object { $_.Letter -eq $letter } | ForEach-Object { $_.DiskNumber }
        }
    }
}

# Dados que precisam continuar iguais entre a confirmação e a formatação.
function Get-DriveIdentity {
    param($Volume)
    '{0}|{1}|{2}|{3}|{4}' -f $Volume.Letter, $Volume.DiskId, $Volume.DiskSize, $Volume.Offset, $Volume.VolumeId
}

function Test-Confirmation {
    param([string]$Typed, [string]$Letter)
    if (-not $Typed -or -not $Letter) { return $false }
    $Typed.Trim().TrimEnd(':').ToUpper() -ceq $Letter.ToUpper()
}

# Nome curto, sem acento nem símbolo, que rádio antigo consegue ler.
function ConvertTo-RadioName {
    param([string]$Name)
    $n = $Name.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    $n = $n -replace '_', ' ' -replace '[^A-Za-z0-9 &(),\-]', ''
    $n = ($n -replace '\s+', ' ').Trim()
    if ($n.Length -gt 50) { $n = $n.Substring(0, 50).Trim() }
    if (-not $n) { $n = 'musica' }
    $n
}

function Get-SourceTag {
    param([string]$FileName)
    $sha = [Security.Cryptography.SHA1]::Create()
    $hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($FileName.ToLowerInvariant()))
    'radio:' + (($hash | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Get-VideoFile {
    param([string]$Folder)
    Get-ChildItem -LiteralPath $Folder -File -ErrorAction SilentlyContinue |
        Where-Object { $script:VideoExtensions -contains $_.Extension -and $_.Name -notlike '*.tmp.mp4' } |
        Sort-Object Name
}

function Get-MediaDuration {
    param([string]$Path)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    foreach ($entry in 'stream=duration', 'format=duration') {
        $text = & ffprobe -v error -select_streams a:0 -show_entries $entry -of 'default=nw=1:nk=1' $Path 2>$null | Select-Object -First 1
        $value = 0.0
        if ([double]::TryParse([string]$text, [Globalization.NumberStyles]::Float, $inv, [ref]$value) -and $value -gt 0) { return $value }
    }
    return 0.0
}

function Get-CommentTag {
    param([string]$Path)
    [string](& ffprobe -v error -show_entries format_tags=comment -of 'default=nw=1:nk=1' $Path 2>$null | Select-Object -First 1)
}

# Converte um vídeo para MP3 128k na pasta de saída. Nunca altera o vídeo nem sobrescreve arquivo.
function Convert-ToRadioMp3 {
    param([IO.FileInfo]$Video, [string]$OutputFolder)
    $tag = Get-SourceTag $Video.Name
    $base = ConvertTo-RadioName $Video.BaseName
    $sourceSeconds = Get-MediaDuration $Video.FullName
    $name = $base
    $n = 1
    while ($true) {
        $target = Join-Path $OutputFolder "$name.mp3"
        if (-not (Test-Path -LiteralPath $target)) { break }
        $existingTag = Get-CommentTag $target
        $sameSource = $existingTag -eq $tag
        # MP3 feito antes, sem a marca: aceita se tiver o mesmo nome e a mesma duração
        if (-not $sameSource -and $existingTag -notlike 'radio:*') {
            $sameSource = [math]::Abs((Get-MediaDuration $target) - $sourceSeconds) -le 2
        }
        if ($sameSource) { return [pscustomobject]@{ Status = 'Existing'; Path = $target } }
        $n++
        $name = "$base ($n)"
    }

    $temp = Join-Path $OutputFolder "$name.tmp.mp3"
    & ffmpeg -hide_banner -loglevel error -nostdin -y -i $Video.FullName -map a:0 -c:a libmp3lame -b:a 128k -ar 44100 -id3v2_version 3 -metadata "comment=$tag" $temp
    $ok = $LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $temp)
    if ($ok) {
        $seconds = Get-MediaDuration $temp
        $ok = $seconds -gt 0 -and $seconds -ge ($sourceSeconds - 2)
    }
    if (-not $ok) {
        # Só o temporário criado agora é removido
        Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue
        return [pscustomobject]@{ Status = 'Failed'; Path = $null }
    }
    Move-Item -LiteralPath $temp -Destination $target
    [pscustomobject]@{ Status = 'Converted'; Path = $target }
}
