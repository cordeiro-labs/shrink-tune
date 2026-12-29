; Per-user installer for ShrinkTune. Build with installer\build-installer.ps1.
#ifndef AppVersion
#define AppVersion "0.1.0"
#endif

[Setup]
AppId={{8E2F4A1C-6B7D-4C91-9A3E-5F2D7C4B8A10}
AppName=ShrinkTune
AppVersion={#AppVersion}
AppVerName=ShrinkTune {#AppVersion}
AppComments=Shrink videos, make MP3s for a radio and crop pictures.
VersionInfoVersion={#AppVersion}.0
DefaultDirName={localappdata}\Programs\ShrinkTune
DefaultGroupName=ShrinkTune
DisableProgramGroupPage=yes
DisableWelcomePage=no
AllowNoIcons=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\dist
OutputBaseFilename=ShrinkTune-Setup-{#AppVersion}
SetupIconFile=..\ui\ShrinkTune.ico
UninstallDisplayIcon={app}\ShrinkTune.exe
UninstallDisplayName=ShrinkTune
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\dist\ShrinkTune.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\ui.html"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\WebView2Loader.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\ui\ShrinkTune.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\vendor\ffmpeg\ffmpeg.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\vendor\ffmpeg\ffprobe.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\vendor\ffmpeg\FFMPEG-LICENSE.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\vendor\ffmpeg\FFMPEG-README.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "FFMPEG-NOTICE.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\ui\FONT-LICENSE.txt"; DestDir: "{app}\licenses"; DestName: "Anybody-OFL.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\ShrinkTune"; Filename: "{app}\ShrinkTune.exe"; IconFilename: "{app}\ShrinkTune.ico"
Name: "{autodesktop}\ShrinkTune"; Filename: "{app}\ShrinkTune.exe"; IconFilename: "{app}\ShrinkTune.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\ShrinkTune.exe"; Description: "{cm:LaunchProgram,ShrinkTune}"; Flags: nowait postinstall skipifsilent

[Code]
function HasWebView2(): Boolean;
var
  Version: String;
begin
  Result :=
    RegQueryStringValue(HKLM, 'SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Version) or
    RegQueryStringValue(HKLM, 'SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Version) or
    RegQueryStringValue(HKCU, 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Version);
end;

function InitializeSetup(): Boolean;
begin
  Result := True;
  if (not WizardSilent) and (not HasWebView2()) then
    MsgBox('ShrinkTune needs the Microsoft Edge WebView2 Runtime. Windows 11 usually includes it. If the app does not open, install it from https://developer.microsoft.com/microsoft-edge/webview2/', mbInformation, MB_OK);
end;
