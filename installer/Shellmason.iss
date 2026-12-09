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
Source: "Close-InstalledShellmason.ps1"; Flags: dontcopy

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\Shellmason.exe"; IconFilename: "{app}\Shellmason.exe"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\Shellmason.exe"; IconFilename: "{app}\Shellmason.exe"; Tasks: desktopicon

; Old program files are not deleted here. [InstallDelete] runs before the new files are
; committed, and Inno does not restore those deletions if a later copy fails.
; DeleteOldProgramFiles runs only after ssPostInstall.
[InstallDelete]
Type: files; Name: "{autoprograms}\PowerShell GUI Command Builder\*.lnk"
Type: files; Name: "{autodesktop}\PowerShell GUI Command Builder.lnk"
Type: dirifempty; Name: "{autoprograms}\PowerShell GUI Command Builder"

[Run]
; Shown on the finish page when this run closed the program. Checked by default.
; skipifsilent: a silent update is started from DeinitializeSetup instead, once.
Filename: "{app}\Shellmason.exe"; Description: "Launch Shellmason"; Flags: nowait postinstall skipifsilent runasoriginaluser; Check: ShouldOfferLaunch

[Code]
const
  MaxOldRuntime = 32;
  CloseStillRunning =
    'PsGuiBuilder.exe or Shellmason.exe is still running from the install folder. ' +
    'Close it, then run this setup again. Setup did not change the installed files.';
  CloseCheckFailed =
    'Could not check whether PsGuiBuilder.exe or Shellmason.exe is running from the install folder. ' +
    'Setup stopped so the installed files are left as they are.';

var
  InstallCompleted: Boolean;
  ClosedRunningApps: Boolean;
  OldRuntimeCount: Integer;
  OldRuntimeName: array[1..MaxOldRuntime] of String;
  OldRuntimeLow: array[1..MaxOldRuntime] of DWORD;
  OldRuntimeHigh: array[1..MaxOldRuntime] of DWORD;
  OldRuntimeSize: array[1..MaxOldRuntime] of DWORD;

function PowershellExe: String;
begin
  Result := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
end;

function QuoteArg(const Value: String): String;
begin
  Result := '"' + Value + '"';
end;

function RunInstalledAppScript(const AppDir, Mode, ListPath: String; var ResultCode: Integer): Boolean;
var
  Params: String;
begin
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArg(ExpandConstant('{tmp}\Close-InstalledShellmason.ps1')) +
    ' -AppDir ' + QuoteArg(AppDir) +
    ' -Mode ' + Mode +
    ' -ListPath ' + QuoteArg(ListPath);
  Result := Exec(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function ListHasRunningApps(const ListPath: String): Boolean;
var
  Text: AnsiString;
begin
  Result := LoadStringFromFile(ListPath, Text) and (Trim(String(Text)) <> '');
end;

function ListRunningApps(const AppDir, ListPath: String; var Code: Integer): Boolean;
begin
  if FileExists(ListPath) then
    DeleteFile(ListPath);
  Result := RunInstalledAppScript(AppDir, 'List', ListPath, Code);
end;

// 0.3.0 and this version do not create a named mutex, so AppMutex cannot see a running copy.
// Restart Manager does not close a file that is only in [InstallDelete]. This runs first and
// closes PsGuiBuilder.exe, Shellmason.exe, and the elevated host when that process was started
// from the install folder. A wizard asks. /VERYSILENT (WizardSilent) closes them.
// If one is still running, setup stops. A silent update starts the previous program again
// unless it is still running. A wizard starts it again only after this run closed one.
// Either start uses the original user, not the elevated setup.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  AppDir, ListPath: String;
  Code, Answer: Integer;
begin
  Result := '';
  NeedsRestart := False;
  AppDir := ExpandConstant('{app}');
  ListPath := ExpandConstant('{tmp}\shellmason-running.txt');
  try
    ExtractTemporaryFile('Close-InstalledShellmason.ps1');
  except
    Result := CloseCheckFailed;
    exit;
  end;
  if (not ListRunningApps(AppDir, ListPath, Code)) or (Code <> 0) then
  begin
    Result := CloseCheckFailed;
    exit;
  end;
  if not ListHasRunningApps(ListPath) then
    exit;
  if not WizardSilent then
  begin
    Answer := MsgBox(
      'Shellmason (or its older PsGuiBuilder version or its admin helper) is running from ' + AppDir + '.' + #13#10 +
      'Close it so the upgrade can replace the installed files?',
      mbConfirmation, MB_YESNO);
    if Answer <> IDYES then
    begin
      Result := CloseStillRunning;
      exit;
    end;
  end;
  if (not RunInstalledAppScript(AppDir, 'Close', ListPath, Code)) or (Code <> 0) then
  begin
    Result := CloseStillRunning;
    exit;
  end;
  if (not ListRunningApps(AppDir, ListPath, Code)) or (Code <> 0) then
  begin
    Result := CloseStillRunning;
    exit;
  end;
  if ListHasRunningApps(ListPath) then
  begin
    Result := CloseStillRunning;
    exit;
  end;
  // The follow-up list is empty, so this run closed the program that was running.
  ClosedRunningApps := True;
end;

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

function ShouldOfferLaunch: Boolean;
begin
  Result := ClosedRunningApps;
end;

procedure DeleteOldProgramFiles;
begin
  // Only after the new files are committed. A failed copy rolls back those files
  // and still leaves PsGuiBuilder.exe here to run.
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.exe'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.dll'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.deps.json'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.runtimeconfig.json'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.Core.dll'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.PowerShell.dll'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.ElevatedHost.exe'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.ElevatedHost.dll'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.ElevatedHost.deps.json'));
  DeleteFile(ExpandConstant('{app}\PsGuiBuilder.ElevatedHost.runtimeconfig.json'));
  DeleteFile(ExpandConstant('{app}\elevated-host\PsGuiBuilder.ElevatedHost.exe'));
  DeleteFile(ExpandConstant('{app}\elevated-host\PsGuiBuilder.ElevatedHost.dll'));
  DeleteFile(ExpandConstant('{app}\elevated-host\PsGuiBuilder.ElevatedHost.deps.json'));
  DeleteFile(ExpandConstant('{app}\elevated-host\PsGuiBuilder.ElevatedHost.runtimeconfig.json'));
  DeleteFile(ExpandConstant('{app}\elevated-host\PsGuiBuilder.Core.dll'));
end;

procedure RememberRuntimeFile(const FileName: String; const WriteTime: TFileTime; SizeLow: DWORD);
begin
  if OldRuntimeCount >= MaxOldRuntime then
    exit;
  OldRuntimeCount := OldRuntimeCount + 1;
  OldRuntimeName[OldRuntimeCount] := FileName;
  OldRuntimeLow[OldRuntimeCount] := WriteTime.dwLowDateTime;
  OldRuntimeHigh[OldRuntimeCount] := WriteTime.dwHighDateTime;
  OldRuntimeSize[OldRuntimeCount] := SizeLow;
end;

procedure SnapshotRuntimeMask(const Mask: String);
var
  Found: TFindRec;
begin
  if not FindFirst(Mask, Found) then
    exit;
  try
    repeat
      RememberRuntimeFile(Found.Name, Found.LastWriteTime, Found.SizeLow);
    until not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

procedure SnapshotOldRuntime;
begin
  OldRuntimeCount := 0;
  SnapshotRuntimeMask(ExpandConstant('{app}\mscordaccore_*.dll'));
  SnapshotRuntimeMask(ExpandConstant('{app}\mscordbi_*.dll'));
end;

procedure RemoveUnreplacedRuntime;
var
  Index: Integer;
  Path: String;
  Found: TFindRec;
begin
  for Index := 1 to OldRuntimeCount do
  begin
    Path := ExpandConstant('{app}\') + OldRuntimeName[Index];
    if not FindFirst(Path, Found) then
      continue;
    try
      if (Found.SizeLow = OldRuntimeSize[Index]) and
         (Found.LastWriteTime.dwLowDateTime = OldRuntimeLow[Index]) and
         (Found.LastWriteTime.dwHighDateTime = OldRuntimeHigh[Index]) then
        DeleteFile(Path);
    finally
      FindClose(Found);
    end;
  end;
end;

function TaskbarPinDir: String;
begin
  Result := ExpandConstant('{userappdata}\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar');
end;

procedure RetargetTaskbarPin(const LnkPath, OldExe, NewExe: String);
var
  Shell, Link: Variant;
  Target: String;
begin
  try
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(LnkPath);
    Target := Link.TargetPath;
    if CompareText(Target, OldExe) = 0 then
    begin
      Link.TargetPath := NewExe;
      Link.WorkingDirectory := ExtractFileDir(NewExe);
      Link.IconLocation := NewExe;
      Link.Save;
    end;
  except
  end;
end;

procedure RemoveTaskbarPin(const LnkPath, ExeA, ExeB: String);
var
  Shell, Link: Variant;
  Target: String;
begin
  try
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(LnkPath);
    Target := Link.TargetPath;
    if (CompareText(Target, ExeA) = 0) or (CompareText(Target, ExeB) = 0) then
      DeleteFile(LnkPath);
  except
  end;
end;

procedure ForEachTaskbarPin(const OldExe, NewExe: String; Remove: Boolean);
var
  Found: TFindRec;
  Dir, Path: String;
begin
  Dir := TaskbarPinDir;
  if not FindFirst(Dir + '\*.lnk', Found) then
    exit;
  try
    repeat
      Path := Dir + '\' + Found.Name;
      if Remove then
        RemoveTaskbarPin(Path, OldExe, NewExe)
      else
        RetargetTaskbarPin(Path, OldExe, NewExe);
    until not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssInstall then
    SnapshotOldRuntime;
  if CurStep = ssPostInstall then
  begin
    InstallCompleted := True;
    DeleteOldProgramFiles;
    RemoveUnreplacedRuntime;
    ForEachTaskbarPin(
      ExpandConstant('{app}\PsGuiBuilder.exe'),
      ExpandConstant('{app}\Shellmason.exe'),
      False);
    SeedUserCommandTree();
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    ForEachTaskbarPin(
      ExpandConstant('{app}\PsGuiBuilder.exe'),
      ExpandConstant('{app}\Shellmason.exe'),
      True);
end;

function AppStillRunning: Boolean;
var
  AppDir, ListPath: String;
  Code: Integer;
begin
  // Same list as PrepareToInstall. A failed check is not proof the program is open.
  Result := False;
  AppDir := ExpandConstant('{app}');
  ListPath := ExpandConstant('{tmp}\shellmason-running.txt');
  try
    ExtractTemporaryFile('Close-InstalledShellmason.ps1');
  except
    exit;
  end;
  if (not ListRunningApps(AppDir, ListPath, Code)) or (Code <> 0) then
    exit;
  Result := ListHasRunningApps(ListPath);
end;

procedure RelaunchExistingApp;
var
  Exe, Params, LogPath: String;
  Code: Integer;
begin
  // A finished install is opened from the Start menu.
  if InstallCompleted then
    exit;
  // The in-app update quits before UAC, so the first list often sees nothing and
  // ClosedRunningApps stays false. A silent stop still reopens that program, unless
  // the same list now shows it is still running (that would be a second window).
  // A wizard reopens only after this run closed one.
  if WizardSilent then
  begin
    if AppStillRunning then
      exit;
  end
  else if not ClosedRunningApps then
    exit;
  Exe := ExpandConstant('{app}\Shellmason.exe');
  if not FileExists(Exe) then
    Exe := ExpandConstant('{app}\PsGuiBuilder.exe');
  if not FileExists(Exe) then
    exit;
  LogPath := '';
  try
    LogPath := ExpandConstant('{log}');
  except
    LogPath := '';
  end;
  if LogPath <> '' then
    Params := '--update-aborted ' + QuoteArg(LogPath)
  else
    Params := '--update-aborted';
  ExecAsOriginalUser(Exe, Params, '', SW_SHOWNORMAL, ewNoWait, Code);
end;

procedure LaunchAfterSilentSuccess;
var
  Code: Integer;
begin
  if AppStillRunning then
    exit;
  if not FileExists(ExpandConstant('{app}\Shellmason.exe')) then
    exit;
  ExecAsOriginalUser(ExpandConstant('{app}\Shellmason.exe'), '', '', SW_SHOWNORMAL, ewNoWait, Code);
end;

procedure DeinitializeSetup;
begin
  if InstallCompleted then
  begin
    if WizardSilent then
      LaunchAfterSilentSuccess;
    exit;
  end;
  RelaunchExistingApp;
end;
