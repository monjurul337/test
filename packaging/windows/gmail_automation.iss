; Gmail Automation Panel — Windows Installer (Inno Setup 6)
; Compiled in CI: ISCC.exe /DAPP_VERSION=<ver> packaging/windows/gmail_automation.iss

[Setup]
AppName=Gmail Automation Panel
AppVersion={#APP_VERSION}
AppVerName=Gmail Automation Panel {#APP_VERSION}
AppPublisher=Meta Monjurul
DefaultDirName={autopf}\GmailAutomation
DefaultGroupName=Gmail Automation Panel
OutputDir=..\..\installer
OutputBaseFilename=GmailAutomation-Setup-{#APP_VERSION}
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
SetupIconFile=..\..\app\assets\icon\windows\app_icon.ico
UninstallDisplayIcon={app}\gmail_automation.exe
UninstallDisplayName=Gmail Automation Panel
PrivilegesRequired=lowest

[Files]
Source: "..\..\app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Gmail Automation Panel"; Filename: "{app}\gmail_automation.exe"
Name: "{autodesktop}\Gmail Automation Panel"; Filename: "{app}\gmail_automation.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Run]
Filename: "{app}\gmail_automation.exe"; Description: "Launch Gmail Automation Panel"; Flags: nowait postinstall skipifsilent
