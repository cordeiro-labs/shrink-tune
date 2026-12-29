# Converter-Videos.ps1
# Converte os .mp4 da pasta definida em config.txt para H.264 leve.
# Testa o arquivo novo (codec, áudio, duração e decodificação completa)
# e só depois manda o original para a Lixeira. Ao final, abre a pasta dos vídeos.

$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName Microsoft.VisualBasic

$progDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$cfgFile = Join-Path $progDir 'config.txt'
$lista   = Join-Path $progDir 'processados.txt'   # só para vídeos mantidos por ficarem maiores
$logFile = Join-Path $progDir 'conversao.log'
$inv     = [Globalization.CultureInfo]::InvariantCulture
$marca   = 'CONVERTIDO_LEVE'   # gravada dentro do arquivo; vídeos com ela são pulados

function Get-Config([string]$arq) {
    $cfg = @{}
    if (-not (Test-Path -LiteralPath $arq)) { return $cfg }
    foreach ($l in (Get-Content -LiteralPath $arq -Encoding UTF8)) {
        $l = $l.Trim()
        if ($l -eq '' -or $l.StartsWith('#')) { continue }
        $i = $l.IndexOf('=')
        if ($i -lt 1) { continue }
        $cfg[$l.Substring(0, $i).Trim()] = $l.Substring($i + 1).Trim()
    }
    return $cfg
}

function Log([string]$msg) {
    $linha = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $msg
    Write-Host $linha
    Add-Content -LiteralPath $logFile -Value $linha -Encoding UTF8
}

function Get-Info([string]$arq) {
    try {
        $dur = (& ffprobe -v error -show_entries format=duration -of 'default=nw=1:nk=1' $arq 2>$null | Select-Object -First 1)
        $vid = (& ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of 'default=nw=1:nk=1' $arq 2>$null | Select-Object -First 1)
        $aud = (& ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of 'default=nw=1:nk=1' $arq 2>$null | Select-Object -First 1)
        $tag = (& ffprobe -v error -show_entries format_tags=comment -of 'default=nw=1:nk=1' $arq 2>$null | Select-Object -First 1)
        return [pscustomobject]@{ Duracao = [double]::Parse($dur, $inv); Video = $vid; Audio = $aud; Tag = $tag }
    } catch { return $null }
}

# --- Configuração ---
$cfg   = Get-Config $cfgFile
$pasta = [Environment]::ExpandEnvironmentVariables([string]$cfg['PastaVideos'])
$crf   = 23
if ($cfg['CRF'] -match '^\d+$') { $crf = [int]$cfg['CRF'] }

if (-not $pasta -or -not (Test-Path -LiteralPath $pasta -PathType Container)) {
    Write-Host "ERRO: pasta de vídeos inválida. Copie 'config.example.txt' para 'config.txt' e ajuste 'PastaVideos' em: $cfgFile" -ForegroundColor Red
    Write-Host "Valor atual: '$pasta'"
    exit 1
}

foreach ($t in 'ffmpeg', 'ffprobe') {
    if (-not (Get-Command $t -ErrorAction SilentlyContinue)) {
        Write-Host "ERRO: '$t' não foi encontrado. Instale com: winget install Gyan.FFmpeg (e reabra a janela)" -ForegroundColor Red
        exit 1
    }
}

$jaFeitos = @()
if (Test-Path -LiteralPath $lista) { $jaFeitos = @(Get-Content -LiteralPath $lista -Encoding UTF8) }

$videos = @(Get-ChildItem -LiteralPath $pasta -File -Filter *.mp4 |
    Where-Object { $_.Name -notlike '*.tmp.mp4' -and ($jaFeitos -notcontains $_.Name) })

# Pula os que já têm a marca gravada dentro do arquivo
$videos = @($videos | Where-Object {
    $i = Get-Info $_.FullName
    -not ($i -and $i.Tag -eq $marca)
})

if ($videos.Count -eq 0) {
    Write-Host 'Nenhum vídeo novo para converter.'
    Invoke-Item -LiteralPath $pasta
    exit 0
}

Write-Host ''
Write-Host "Pasta: $pasta"
Write-Host "Vídeos a converter ($($videos.Count)):"
$videos | ForEach-Object { Write-Host ('  - {0}  ({1:N0} MB)' -f $_.Name, ($_.Length / 1MB)) }
Write-Host ''
Write-Host 'Cada original só vai para a Lixeira depois que o novo for testado e aprovado.'
$null = Read-Host 'Pressione ENTER para começar (ou feche a janela para cancelar)'

$ok = 0; $mantidos = 0; $falhas = 0; $economia = 0L

foreach ($v in $videos) {
    Log "Processando: $($v.Name)"
    $origem = $v.FullName
    $tmp    = Join-Path $pasta ($v.BaseName + '.tmp.mp4')
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }

    $info = Get-Info $origem
    if (-not $info -or -not $info.Video) {
        Log '  FALHA: não consegui ler o arquivo original. Pulando.'
        $falhas++; continue
    }

    # Áudio AAC é copiado sem recodificar; outro formato vira AAC 192k; sem áudio, segue sem.
    $audioArgs = @('-an')
    if ($info.Audio) {
        if ($info.Audio -eq 'aac') { $audioArgs = @('-c:a', 'copy') }
        else { $audioArgs = @('-c:a', 'aac', '-b:a', '192k') }
    }

    & ffmpeg -y -v error -stats -i $origem -map '0:v:0' -map '0:a:0?' -c:v libx264 -preset veryfast -crf $crf -pix_fmt yuv420p @audioArgs -movflags +faststart -metadata "comment=$marca" $tmp
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tmp)) {
        Log '  FALHA na conversão. Original mantido.'
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        $falhas++; continue
    }

    # --- Testes do arquivo novo ---
    $novo = Get-Info $tmp
    $motivo = $null
    if (-not $novo)                                        { $motivo = 'não consegui abrir o arquivo novo' }
    elseif ($novo.Video -ne 'h264')                        { $motivo = 'o vídeo novo não é H.264' }
    elseif ($novo.Tag -ne $marca)                          { $motivo = 'a marca de convertido não foi gravada' }
    elseif ($info.Audio -and -not $novo.Audio)             { $motivo = 'o áudio sumiu no arquivo novo' }
    elseif ([math]::Abs($novo.Duracao - $info.Duracao) -gt 1.0) {
        $motivo = ('duração diferente (original {0:N1}s, novo {1:N1}s)' -f $info.Duracao, $novo.Duracao)
    }
    if (-not $motivo) {
        $erros = & ffmpeg -v error -xerror -i $tmp -f null - 2>&1
        if ($LASTEXITCODE -ne 0 -or $erros) { $motivo = 'erros ao decodificar o arquivo novo por inteiro' }
    }
    if ($motivo) {
        Log "  REPROVADO: $motivo. Original mantido."
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        $falhas++; continue
    }

    $tamOrig = $v.Length
    $tamNovo = (Get-Item -LiteralPath $tmp).Length
    if ($tamNovo -ge $tamOrig) {
        Log ('  O novo ficou maior ({0:N1} MB contra {1:N1} MB). Original mantido.' -f ($tamNovo / 1MB), ($tamOrig / 1MB))
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        Add-Content -LiteralPath $lista -Value $v.Name -Encoding UTF8
        $mantidos++; continue
    }

    # --- Troca: original vai para a Lixeira, novo assume o nome ---
    try {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($origem, 'OnlyErrorDialogs', 'SendToRecycleBin')
        Rename-Item -LiteralPath $tmp -NewName $v.Name
        $economia += ($tamOrig - $tamNovo); $ok++
        Log ('  OK: {0:N0} MB -> {1:N0} MB. Original na Lixeira.' -f ($tamOrig / 1MB), ($tamNovo / 1MB))
    } catch {
        Log "  FALHA ao trocar os arquivos: $($_.Exception.Message)"
        if (-not (Test-Path -LiteralPath $origem) -and (Test-Path -LiteralPath $tmp)) {
            Log "  O arquivo novo ficou como '$($v.BaseName).tmp.mp4' (original na Lixeira). Renomeie manualmente."
        }
        $falhas++
    }
}

Write-Host ''
Log ('Resumo: {0} convertidos, {1} mantidos (novo ficou maior), {2} falhas. Espaço liberado: {3:N0} MB.' -f $ok, $mantidos, $falhas, ($economia / 1MB))
Invoke-Item -LiteralPath $pasta
