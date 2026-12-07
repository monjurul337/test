; Automation Hub — Windows Installer Script (Inno Setup 6)
#ifndef MyAppExeName
  #define MyAppExeName "AutomationHub.exe"
#endif
#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif
#ifndef MyProfile
  #define MyProfile "monjurul"
#endif
#ifndef MySourceDir
  #define MySourceDir "..\build\windows\x64\runner\Release"
#endif
#ifndef MyOutputDir
  #define MyOutputDir "..\dist"
#endif
#ifndef MyOutputBaseFilename
  #define MyOutputBaseFilename "AutomationHub-windows-x64-setup"
#endif

[Setup]
AppId={{8F4B2C91-5E7A-4D23-9B61-7A1E4C92D801}
AppName=Automation Hub
AppVersion={#MyAppVersion}
AppPublisher=Automation Hub ({#MyProfile})
DefaultDirName={autopf}\Automation Hub
DefaultGroupName=Automation Hub
AllowNoIcons=yes
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
SetupIconFile=..\assets\icon\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Automation Hub"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,Automation Hub}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Automation Hub"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,Automation Hub}"; Flags: nowait postinstall skipifsilent
