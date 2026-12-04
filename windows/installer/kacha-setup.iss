#ifndef AppVersion
  #define AppVersion "0.2.0"
#endif

[Setup]
AppId={{8F9E4A6D-7A11-4E53-9B3C-2C8A5E1F4021}
AppName=Kacha
AppVersion={#AppVersion}
AppPublisher=Kacha Contributors
AppPublisherURL=https://github.com/reddaylight/kacha
DefaultDirName={autopf}\Kacha
DefaultGroupName=Kacha
DisableProgramGroupPage=yes
LicenseFile=..\..\LICENSE
OutputDir=..\..\dist\release-win
OutputBaseFilename=Kacha-{#AppVersion}-win-x64-setup
SetupIconFile=..\Kacha.App\Assets\kacha.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked
Name: "autostart"; Description: "Start Kacha automatically when Windows starts"; GroupDescription: "Startup:"

[Files]
Source: "..\publish-win-x64\Kacha.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Kacha"; Filename: "{app}\Kacha.exe"
Name: "{autodesktop}\Kacha"; Filename: "{app}\Kacha.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Kacha"; ValueData: """{app}\Kacha.exe"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\Kacha.exe"; Description: "Launch Kacha"; Flags: nowait postinstall skipifsilent
