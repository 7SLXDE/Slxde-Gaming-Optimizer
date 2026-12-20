#define MyAppName "Orbit Tune"
#define MyAppPublisher "Orbit Tune"
#define MyAppExeName "OrbitTune.exe"
#define MyAppURL "https://orbittune.com"

#ifndef MyAppVersion
  #define MyAppVersion "0.23.3.81"
#endif

#ifndef PublishDir
  #define PublishDir "..\artifacts\publish"
#endif

#ifndef OutputDir
  #define OutputDir "..\artifacts\installer"
#endif

[Setup]
AppId={{50FB4698-D439-45FA-97A9-C4552E72A83F}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\Orbit Tune
DefaultGroupName=Orbit Tune
DisableProgramGroupPage=yes
OutputDir={#OutputDir}
OutputBaseFilename=Orbit-Tune-Setup
SetupIconFile=..\Gui\SlxdeOptimizer.App\Assets\Brand\orbit_tune.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no
SetupLogging=yes
VersionInfoVersion={#MyAppVersion}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=Orbit Tune Windows Installer
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: checkedonce

[InstallDelete]
Type: filesandordirs; Name: "{app}\Tools\AMD"

[Files]
Source: "{#PublishDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Orbit Tune"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\Orbit Tune"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch Orbit Tune"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent runascurrentuser

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "OrbitTuneBattery"; Flags: dontcreatekey uninsdeletevalue

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM OrbitTune.Battery.exe"; Flags: runhidden; RunOnceId: "StopTaskbarBattery"

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\Orbit Tune\Battery"
Type: filesandordirs; Name: "{app}\Logs"
Type: filesandordirs; Name: "{app}\Runtime"
