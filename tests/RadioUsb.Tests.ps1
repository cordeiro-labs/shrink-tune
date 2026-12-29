. (Join-Path (Split-Path -Parent $PSScriptRoot) 'RadioUsb.ps1')

function New-FakeVolume([hashtable]$Change = @{}) {
    $v = @{ Letter = 'F'; DriveType = 'Removable'; VolumeSize = 14GB; DiskSize = 14GB; BusType = 'USB'
            IsSystem = $false; IsBoot = $false; DiskNumber = 4; DiskId = 'A'; Offset = 1MB; VolumeId = 'v1' }
    foreach ($k in $Change.Keys) { $v[$k] = $Change[$k] }
    [pscustomobject]$v
}

Describe 'Select-RadioCandidate' {
    It 'accepts a small removable USB drive' {
        @(Select-RadioCandidate -Volume (New-FakeVolume)).Count | Should Be 1
    }
    $rejected = @{
        'USB SSD over 32 GB' = @{ DiskSize = 931GB; VolumeSize = 931GB; DriveType = 'Fixed' }
        'removable over 32 GB' = @{ DiskSize = 64GB; VolumeSize = 64GB }
        'small fixed USB disk' = @{ DriveType = 'Fixed' }
        'SD or internal bus' = @{ BusType = 'NVMe' }
        'system disk' = @{ IsSystem = $true }
        'boot disk' = @{ IsBoot = $true }
        'empty reader' = @{ DiskSize = 0; VolumeSize = 0 }
    }
    foreach ($case in $rejected.Keys) {
        It "rejects: $case" {
            @(Select-RadioCandidate -Volume (New-FakeVolume $rejected[$case])).Count | Should Be 0
        }
    }
    It 'never offers the disk that holds the source folder' {
        $all = @((New-FakeVolume))
        $excluded = @(Get-PathDisk -Path 'f:\videos' -Volume $all)
        @(Select-RadioCandidate -Volume $all -ExcludedDisk $excluded).Count | Should Be 0
    }
}

Describe 'Confirmation and identity' {
    It 'needs the drive letter' {
        Test-Confirmation -Typed 'f' -Letter 'F' | Should Be $true
        Test-Confirmation -Typed 'F:' -Letter 'F' | Should Be $true
        Test-Confirmation -Typed '' -Letter 'F' | Should Be $false
        Test-Confirmation -Typed 'E' -Letter 'F' | Should Be $false
        Test-Confirmation -Typed 'sim' -Letter 'F' | Should Be $false
    }
    It 'changes when another drive takes the same letter' {
        (Get-DriveIdentity (New-FakeVolume)) | Should Not Be (Get-DriveIdentity (New-FakeVolume @{ DiskId = 'B' }))
    }
}

Describe 'ConvertTo-RadioName' {
    It 'removes accents and symbols' {
        ConvertTo-RadioName ('Jo{0}o #1 [ao_vivo]' -f [char]0x00E3) | Should Be 'Joao 1 ao vivo'
    }
    It 'limits length and never returns empty' {
        (ConvertTo-RadioName ('a' * 90)).Length | Should Be 50
        ConvertTo-RadioName '###' | Should Be 'musica'
    }
}

Describe 'Convert-ToRadioMp3' {
    $src = Join-Path $TestDrive 'src [x]'
    $out = Join-Path $src 'radio'
    New-Item -ItemType Directory -Path $out -Force | Out-Null
    foreach ($n in 'song!.mp4', 'song?.mkv') {
        $n = $n -replace '\?', '#'
        & ffmpeg -loglevel error -y -f lavfi -i testsrc=d=3 -f lavfi -i sine=d=3 -shortest (Join-Path $src $n)
    }
    & ffmpeg -loglevel error -y -f lavfi -i testsrc=d=1 (Join-Path $src 'mute.mp4')
    $videos = @(Get-VideoFile $src)
    $first = @($videos | ForEach-Object { Convert-ToRadioMp3 -Video $_ -OutputFolder $out 2>$null })

    It 'converts, keeps both colliding names and reports the silent video' {
        @($first | Where-Object Status -eq 'Converted').Count | Should Be 2
        @($first | Where-Object Status -eq 'Failed').Count | Should Be 1
        @(Get-ChildItem -LiteralPath $out -Filter *.mp3).Count | Should Be 2
    }
    It 'writes 128k MP3 and keeps the videos' {
        $mp3 = @(Get-ChildItem -LiteralPath $out -Filter *.mp3)[0]
        & ffprobe -v error -show_entries stream=bit_rate -of 'default=nw=1:nk=1' $mp3.FullName | Should Be '128000'
        @(Get-VideoFile $src).Count | Should Be 3
    }
    It 'does not convert again on a second run' {
        $second = @($videos | ForEach-Object { Convert-ToRadioMp3 -Video $_ -OutputFolder $out 2>$null })
        @($second | Where-Object Status -eq 'Existing').Count | Should Be 2
        @(Get-ChildItem -LiteralPath $out).Count | Should Be 2
    }
}
