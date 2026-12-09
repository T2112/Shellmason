; Personal project by Thomas Schueler.
; Developed on personal time using personal equipment.
; Not related to any employment.

#ifndef AppVersion
  #error AppVersion must be passed as /DAppVersion=x.y.z from the VERSION file.
#endif
#ifndef PublishDir
  #error PublishDir must be the self-contained win-x64 publish folder.
#endif
#ifndef RepoRoot
  #error RepoRoot must be the repository root, so the installer can show OWNERSHIP.md and LICENSE.
#endif

#define AppName "Shellmason"
#define Publisher "Thomas Schueler"
#define Copyright "Copyright (c) 2026 Thomas Schueler. Personal project, developed on personal time using personal equipment. Not related to any employment."

[Setup]
; Same AppId since 0.2.0, so this setup updates that uninstall entry instead of adding another.
AppId={{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#Publisher}
AppCopyright={#Copyright}
; A new install uses {autopf}\Shellmason. An upgrade keeps the directory already recorded
; for this AppId. 0.2.0 used {autopf}\PsGuiBuilder, and 0.3.0 kept that directory, so an
; upgrade from C:\Program Files\PsGuiBuilder stays there. {app} is that directory, so
; [InstallDelete] and the shortcuts run there. auto hides the directory page when a
; previous install exists, so the wizard cannot create a second copy.
DefaultDirName={autopf}\Shellmason
UsePreviousAppDir=yes
DisableDirPage=auto
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
InfoBeforeFile={#RepoRoot}\OWNERSHIP.md
LicenseFile={#RepoRoot}\LICENSE
SetupIconFile={#RepoRoot}\src\Shellmason\Assets\Shellmason.ico
OutputDir={#RepoRoot}\artifacts
; Shellmason 0.3.0 looks for Shellmason-Setup-<version>.exe. Keep this file name.
OutputBaseFilename=Shellmason-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\Shellmason.exe
VersionInfoCompany={#Publisher}
VersionInfoCopyright={#Copyright}
VersionInfoDescription=Shellmason. Personal side project by Thomas Schueler. Not related to any employment.
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppVersion}
VersionInfoVersion={#AppVersion}.0
MinVersion=10.0
; CloseApplications closes programs that have the installed files open, so those files can be replaced.
; RestartApplications=no means setup does not start them again. Setup is elevated, and the
; previous program file may have been PsGuiBuilder.exe. Open Shellmason from the Start menu.
CloseApplications=yes
RestartApplications=no

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked

[Files]
Source: "{#PublishDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.pdb"

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\Shellmason.exe"; IconFilename: "{app}\Shellmason.exe"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\Shellmason.exe"; IconFilename: "{app}\Shellmason.exe"; Tasks: desktopicon

[InstallDelete]
Type: files; Name: "{autoprograms}\PowerShell GUI Command Builder\*.lnk"
Type: files; Name: "{autodesktop}\PowerShell GUI Command Builder.lnk"
Type: dirifempty; Name: "{autoprograms}\PowerShell GUI Command Builder"
; Previous program file, then the PsGuiBuilder.* assemblies shipped in 0.5.0.
; PsGuiBuilder.installed is not listed. Installed copies still look for that marker.
Type: files; Name: "{app}\PsGuiBuilder.exe"
Type: files; Name: "{app}\PsGuiBuilder.dll"
Type: files; Name: "{app}\PsGuiBuilder.deps.json"
Type: files; Name: "{app}\PsGuiBuilder.runtimeconfig.json"
Type: files; Name: "{app}\PsGuiBuilder.Core.dll"
Type: files; Name: "{app}\PsGuiBuilder.PowerShell.dll"
Type: files; Name: "{app}\PsGuiBuilder.ElevatedHost.exe"
Type: files; Name: "{app}\PsGuiBuilder.ElevatedHost.dll"
Type: files; Name: "{app}\PsGuiBuilder.ElevatedHost.deps.json"
Type: files; Name: "{app}\PsGuiBuilder.ElevatedHost.runtimeconfig.json"
Type: files; Name: "{app}\elevated-host\PsGuiBuilder.ElevatedHost.exe"
Type: files; Name: "{app}\elevated-host\PsGuiBuilder.ElevatedHost.dll"
Type: files; Name: "{app}\elevated-host\PsGuiBuilder.ElevatedHost.deps.json"
Type: files; Name: "{app}\elevated-host\PsGuiBuilder.ElevatedHost.runtimeconfig.json"
Type: files; Name: "{app}\elevated-host\PsGuiBuilder.Core.dll"

[Code]
procedure SeedUserCommandTree();
var
  UserFile, LegacyFile, DefaultFile, LinkPath: String;
  Shell, Link: Variant;
begin
  UserFile := ExpandConstant('{userappdata}\Shellmason\command-tree.json');
  LegacyFile := ExpandConstant('{userappdata}\PsGuiBuilder\command-tree.json');
  DefaultFile := ExpandConstant('{app}\command-tree.json');
  if not FileExists(UserFile) then
  begin
    ForceDirectories(ExpandConstant('{userappdata}\Shellmason'));
    if FileExists(LegacyFile) then
      FileCopy(LegacyFile, UserFile, False)
    else if FileExists(DefaultFile) then
      FileCopy(DefaultFile, UserFile, False);
  end;

  if FileExists(UserFile) then
  begin
    LinkPath := ExpandConstant('{group}\Edit command tree.lnk');
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(LinkPath);
    Link.TargetPath := UserFile;
    Link.Description := 'Edit the per-user command tree. Upgrades do not replace this file.';
    Link.Save;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    SeedUserCommandTree();
end;
