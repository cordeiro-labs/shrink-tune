# Formatar-PenDrive.ps1
# Roda como administrador, chamado pelo Preparar-PenDrive.ps1. Formata um único volume em FAT32,
# só se ele ainda for um pen drive permitido e o mesmo que o usuário confirmou.
param(
    [Parameter(Mandatory = $true)][string]$Identity   # base64 de Get-DriveIdentity
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RadioUsb.ps1')

try {
    $expected = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Identity))
    $drive = @(Select-RadioCandidate -Volume @(Get-DriveVolume)) |
        Where-Object { (Get-DriveIdentity $_) -ceq $expected } | Select-Object -First 1
    if (-not $drive) { throw 'O pen drive mudou ou foi retirado. Nada foi formatado.' }

    Write-Host "Formatando $($drive.Letter): em FAT32. Não retire o pen drive." -ForegroundColor Yellow
    Format-Volume -DriveLetter $drive.Letter -FileSystem FAT32 -NewFileSystemLabel 'RADIO' -Force -Confirm:$false | Out-Null
    exit 0
} catch {
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host 'ENTER para fechar'
    exit 1
}
