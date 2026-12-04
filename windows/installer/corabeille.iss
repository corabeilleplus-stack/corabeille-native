; Installateur Windows de CORABEILLE (Inno Setup 6). Compilé par GitHub Actions :
;   iscc /DAppVersion=0.2.0 /DSourceDir=..\..\build\windows\x64\runner\Release windows\installer\corabeille.iss
; Installation pour l'utilisateur courant (pas de droits administrateur demandés).
; AppId fixe : ne jamais le changer, sinon les mises à jour s'installeraient à côté.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6F1F5313-B957-4D83-A6C2-31750DB2AFB8}
AppName=CORABEILLE
AppVersion={#AppVersion}
AppVerName=CORABEILLE {#AppVersion}
AppPublisher=CORABEILLE
AppPublisherURL=https://corabeille.com
AppSupportURL=https://corabeille.com/contact
AppUpdatesURL=https://corabeille.com/application
DefaultDirName={localappdata}\Programs\CORABEILLE
DefaultGroupName=CORABEILLE
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=CORABEILLE-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\corabeille.exe
UninstallDisplayName=CORABEILLE
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\CORABEILLE"; Filename: "{app}\corabeille.exe"
Name: "{autodesktop}\CORABEILLE"; Filename: "{app}\corabeille.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\corabeille.exe"; Description: "{cm:LaunchProgram,CORABEILLE}"; Flags: nowait postinstall skipifsilent
