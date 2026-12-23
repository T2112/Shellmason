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
; Names of mscordaccore_*.dll and mscordbi_*.dll in the publish folder. build.ps1 writes this before ISCC.
Source: "RuntimeKeep.txt"; Flags: dontcopy
Source: "Protect-UpgradeBackup.ps1"; Flags: dontcopy
; Relative path and SHA-256 of every file copied into {app}. build.ps1 writes this before ISCC.
; The same file is also copied into the publish folder, so a finished install has it on disk.
Source: "InstallManifest.txt"; Flags: dontcopy
Source: "Test-InstallManifest.ps1"; Flags: dontcopy
Source: "Remove-FilesNotInBackup.ps1"; Flags: dontcopy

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
; The checkbox is on the finish page only when this run closed the program, and it starts checked.
; skipifsilent: an in-app update passes /RELAUNCH and is started from DeinitializeSetup instead.
Filename: "{app}\Shellmason.exe"; Description: "Launch Shellmason"; Flags: nowait postinstall skipifsilent runasoriginaluser; Check: ShouldOfferLaunch

[Code]
const
  RunCheckNotRunning = 0;
  RunCheckRunning = 1;
  RunCheckFailed = 2;
  CloseStillRunning =
    'PsGuiBuilder.exe or Shellmason.exe is still running from the install folder. ' +
    'Close it, then run this setup again. Setup did not change the installed files.';
  CloseCheckFailed =
    'Could not check whether PsGuiBuilder.exe or Shellmason.exe is running from the install folder. ' +
    'Setup stopped so the installed files are left as they are.';

var
  InstallCompleted: Boolean;
  InstallStarted: Boolean;
  ClosedRunningApps: Boolean;
  BackupCreated: Boolean;
  RestoreFailed: Boolean;
  OriginalUserTempRead: Boolean;
  OriginalUserTempPath: String;
  OriginalUserAppDataRead: Boolean;
  OriginalUserAppDataPath: String;
  SetupLogPath: String;
  SetupLogReady: Boolean;
  VerificationFailed: Boolean;
  ManifestCheckFailed: Boolean;
  CleanupFailed: Boolean;
  RestoreDone: Boolean;

function PowershellExe: String;
begin
  Result := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
end;

function QuoteArg(const Value: String): String;
begin
  Result := '"' + Value + '"';
end;

function PsQuote(const Value: String): String;
var
  Index: Integer;
begin
  Result := '''';
  for Index := 1 to Length(Value) do
  begin
    if Value[Index] = '''' then
      Result := Result + ''''''
    else
      Result := Result + Value[Index];
  end;
  Result := Result + '''';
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

function RecoverStaleBackup: Boolean; forward;
function FinishPrepare: String; forward;
procedure WriteSetupLog(const Line: String); forward;
function OriginalUserAppData: String; forward;
function OriginalUserTemp: String; forward;
function BackupRoot: String; forward;
procedure FinishInterruptedInstall; forward;
function RestoredProgramExe: String; forward;
function OriginalUserHandoffFile(const Kind: String): String; forward;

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
  if not RecoverStaleBackup then
  begin
    if ManifestCheckFailed then
      Result := 'Shellmason could not run the install check. Reinstall Shellmason from the setup file by hand. Setup did not change the installed files.'
    else if CleanupFailed then
      Result := 'The previous program files were put back, but setup could not remove every file from the failed install. The backup is still at ' + BackupRoot + '. Setup stopped so the installed files are left as they are.'
    else
      Result := 'Could not restore the program files from the previous upgrade. Setup stopped so the installed files are left as they are.';
    exit;
  end;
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
  begin
    Result := FinishPrepare;
    exit;
  end;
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
  Result := FinishPrepare;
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
  // [Run] postinstall is processed after ssPostInstall, when Finish is clicked
  // or when a silent install ends. The check has already set the flags by then,
  // so Launch is not offered and the new program is not started.
  Result := ClosedRunningApps and (not VerificationFailed) and (not ManifestCheckFailed);
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID <> wpFinished then
    exit;
  if not (VerificationFailed or ManifestCheckFailed) then
    exit;
  try
    if ManifestCheckFailed then
      WizardForm.FinishedLabel.Caption :=
        'Shellmason could not run the install check. Reinstall from the setup file by hand.'
    else
      WizardForm.FinishedLabel.Caption :=
        'The new files did not match. The previous version will be put back.';
    WizardForm.YesRadio.Checked := False;
    WizardForm.NoRadio.Checked := True;
  except
  end;
end;

procedure DeleteOldProgramFiles;
begin
  // Only after ssPostInstall. Inno does not restore files it overwrote if a later
  // copy fails, so the previous tree is put back from the upgrade backup instead.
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

function KeepListHas(const RelativeName: String): Boolean;
var
  Loaded: AnsiString;
  Text: String;
begin
  Result := False;
  if not LoadStringFromFile(ExpandConstant('{tmp}\RuntimeKeep.txt'), Loaded) then
    exit;
  Text := LowerCase(#10 + String(Loaded) + #10);
  Result := (Pos(#10 + LowerCase(RelativeName) + #10, Text) > 0) or
    (Pos(#10 + LowerCase(RelativeName) + #13, Text) > 0);
end;

procedure DeleteRuntimeNotInKeep(const Dir, Mask: String);
var
  Found: TFindRec;
  Path: String;
begin
  { Do not list or delete through a junction. FindFirst on the folder itself
    reports the reparse point before any child is visited. }
  if FindFirst(Dir, Found) then
  begin
    if (Found.Attributes and 1024) <> 0 then
    begin
      FindClose(Found);
      Log('Left a reparse point in place: ' + Dir);
      exit;
    end;
    FindClose(Found);
  end;
  if FindFirst(Dir + '\' + Mask, Found) then
  begin
    try
      repeat
        if (Found.Name <> '.') and (Found.Name <> '..') and
          ((Found.Attributes and 1024) = 0) and (not KeepListHas(Found.Name)) then
        begin
          Path := Dir + '\' + Found.Name;
          if DeleteFile(Path) then
            Log('Removed a runtime file this version does not ship: ' + Path)
          else
            Log('Could not remove a runtime file this version does not ship: ' + Path);
        end;
      until not FindNext(Found);
    finally
      FindClose(Found);
    end;
  end;
  if not FindFirst(Dir + '\*', Found) then
    exit;
  try
    repeat
      if (Found.Name <> '.') and (Found.Name <> '..') and
        ((Found.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0) and
        ((Found.Attributes and 1024) = 0) then
        DeleteRuntimeNotInKeep(Dir + '\' + Found.Name, Mask);
    until not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

procedure RemoveRuntimeNotInPublish;
begin
  try
    ExtractTemporaryFile('RuntimeKeep.txt');
  except
    Log('Runtime keep list was not found. Old runtime debug files were left in place.');
    exit;
  end;
  DeleteRuntimeNotInKeep(ExpandConstant('{app}'), 'mscordaccore_*.dll');
  DeleteRuntimeNotInKeep(ExpandConstant('{app}'), 'mscordbi_*.dll');
end;

function BackupRoot: String;
begin
  // A sibling of the install folder under Program Files. A standard user cannot create it.
  Result := ExpandConstant('{autopf}\Shellmason.upgrade-backup');
end;

function BackupFiles: String;
begin
  Result := BackupRoot + '\files';
end;

function BackupMarker: String;
begin
  Result := BackupRoot + '\BACKUP.COMPLETE';
end;

function RobocopyCopy(const Source, Dest, Mode: String): Boolean;
var
  Code: Integer;
  Params: String;
begin
  { /B reads a file that is open for reading, which the upgrade backup has to copy.
    /MIR makes the backup an exact copy. Restore uses /E so a locked extra file
    stays for the cleanup, which then fails instead of robocopy failing first. }
  Params := QuoteArg(Source) + ' ' + QuoteArg(Dest) + ' ' + Mode + ' /COPY:DAT /XJ /B /R:1 /W:1 /NFL /NDL /NJH /NJS /NP';
  if not Exec(ExpandConstant('{sys}\robocopy.exe'), Params, '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    Log('Could not start robocopy.');
    Result := False;
    exit;
  end;
  { Robocopy uses 0 through 7 for a successful copy. }
  Result := Code < 8;
  if not Result then
    Log('robocopy failed with exit code ' + IntToStr(Code) + '.');
end;

function RobocopyMirror(const Source, Dest: String): Boolean;
begin
  Result := RobocopyCopy(Source, Dest, '/MIR');
end;

function FolderBytes(const Path: String): Int64;
var
  Found: TFindRec;
begin
  Result := 0;
  if not FindFirst(Path + '\*', Found) then
    exit;
  try
    repeat
      if (Found.Name <> '.') and (Found.Name <> '..') then
      begin
        if (Found.Attributes and $10) <> 0 then
          Result := Result + FolderBytes(Path + '\' + Found.Name)
        else
          Result := Result + Int64(Found.SizeHigh) shl 32 + Found.SizeLow;
      end;
    until not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

function SameVolume(const Left, Right: String): Boolean;
begin
  Result := CompareText(ExtractFileDrive(Left), ExtractFileDrive(Right)) = 0;
end;

function EnoughDiskForBackup(const Source, DestParent: String): Boolean;
var
  Need, FreeBytes, TotalBytes: Int64;
begin
  { The backup and the new copy both need room. Same volume pays for both. }
  Need := (FolderBytes(Source) * 2) + 67108864;
  if not GetSpaceOnDisk64(DestParent, FreeBytes, TotalBytes) then
  begin
    Log('Could not read free disk space. The upgrade backup was not created.');
    Result := False;
    exit;
  end;
  if not SameVolume(Source, DestParent) then
  begin
    Result := FreeBytes >= (FolderBytes(Source) + 67108864);
    if Result and (not GetSpaceOnDisk64(Source, FreeBytes, TotalBytes)) then
      Result := False
    else if Result then
      Result := FreeBytes >= (FolderBytes(Source) + 67108864);
  end
  else
    Result := FreeBytes >= Need;
  if not Result then
    Log('Not enough free disk space to back up the installed program and write the new files.');
end;

function RunBackupGuard(const Mode: String): Boolean;
var
  Code: Integer;
  Params, ErrorFile: String;
  Text: AnsiString;
begin
  try
    ExtractTemporaryFile('Protect-UpgradeBackup.ps1');
  except
    Log('Could not extract the upgrade-backup check.');
    Result := False;
    exit;
  end;
  ErrorFile := ExpandConstant('{tmp}\backup-guard-error.txt');
  if FileExists(ErrorFile) then
    DeleteFile(ErrorFile);
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArg(ExpandConstant('{tmp}\Protect-UpgradeBackup.ps1')) +
    ' -Mode ' + Mode + ' -Path ' + QuoteArg(BackupRoot) +
    ' -ErrorLog ' + QuoteArg(ErrorFile);
  if not Exec(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    Log('Could not start the upgrade-backup check.');
    Result := False;
    exit;
  end;
  Result := Code = 0;
  if not Result then
  begin
    if LoadStringFromFile(ErrorFile, Text) then
      Log('Upgrade backup check ' + Mode + ' failed: ' + Trim(String(Text)))
    else
      Log('Upgrade backup check ' + Mode + ' failed with exit code ' + IntToStr(Code) + '.');
  end;
end;

function RestoreBackup: Boolean;
begin
  Result := False;
  if not FileExists(BackupMarker) then
  begin
    Log('Upgrade backup is incomplete. It was not restored.');
    exit;
  end;
  if not RunBackupGuard('Check') then
  begin
    Log('Could not restore the previous program files. The upgrade backup is not an admin-only folder, or it contains a reparse point. The installed copy may not run.');
    exit;
  end;
  if not ForceDirectories(ExpandConstant('{app}')) then
    exit;
  Log('Restoring the previous program files.');
  Result := RobocopyCopy(BackupFiles, ExpandConstant('{app}'), '/E');
  if not Result then
    Log('Could not restore the previous program files. The installed copy may not run. The upgrade backup was left in place.');
end;

function RemoveFilesNotInBackup: Boolean;
var
  Params: String;
  Code: Integer;
begin
  Result := False;
  try
    ExtractTemporaryFile('Remove-FilesNotInBackup.ps1');
  except
    WriteSetupLog('Could not extract the restored-file cleanup.');
    exit;
  end;
  try
    ExtractTemporaryFile('InstallManifest.txt');
  except
    WriteSetupLog('Could not extract the install manifest for the restored-file cleanup.');
    exit;
  end;
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArg(ExpandConstant('{tmp}\Remove-FilesNotInBackup.ps1')) +
    ' -AppDir ' + QuoteArg(ExpandConstant('{app}')) +
    ' -BackupFiles ' + QuoteArg(BackupFiles) +
    ' -ManifestPath ' + QuoteArg(ExpandConstant('{tmp}\InstallManifest.txt'));
  if not Exec(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    WriteSetupLog('Could not start the restored-file cleanup.');
    exit;
  end;
  if Code <> 0 then
  begin
    WriteSetupLog('The restored-file cleanup exited with code ' + IntToStr(Code) + '.');
    exit;
  end;
  WriteSetupLog('Removed files from the failed install that the restored version did not ship.');
  Result := True;
end;

function InstalledDisplayVersion: String;
var
  Value: String;
begin
  Result := '';
  if RegQueryStringValue(HKLM,
    'Software\Microsoft\Windows\CurrentVersion\Uninstall\{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}_is1',
    'DisplayVersion', Value) then
    Result := Trim(Value);
end;

function BackupRecordedVersion: String;
var
  Text: AnsiString;
begin
  Result := '';
  if LoadStringFromFile(BackupMarker, Text) then
    Result := Trim(String(Text));
end;

procedure DiscardBackup;
begin
  { Remove refuses a reparse point instead of following it. }
  if not DirExists(BackupRoot) then
    exit;
  if not RunBackupGuard('Remove') then
    Log('Could not remove the upgrade backup at ' + BackupRoot + '.');
end;

procedure NoteLegacyProgramDataBackup;
var
  Legacy: String;
begin
  Legacy := ExpandConstant('{commonappdata}\Shellmason\upgrade-backup');
  if DirExists(Legacy) then
    Log('Ignoring an older upgrade backup in ProgramData. It is not restored.');
end;

procedure LogTextLines(const Text: String);
var
  Rest, Line: String;
  BreakAt: Integer;
begin
  Rest := Text;
  while Rest <> '' do
  begin
    BreakAt := Pos(#10, Rest);
    if BreakAt = 0 then
    begin
      Line := Rest;
      Rest := '';
    end
    else
    begin
      Line := Copy(Rest, 1, BreakAt - 1);
      Rest := Copy(Rest, BreakAt + 1, MaxInt);
    end;
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Line := Copy(Line, 1, Length(Line) - 1);
    if Line <> '' then
      Log(Line);
  end;
end;

function ManifestMatches(const ManifestPath: String): Boolean;
var
  ResultPath, Params: String;
  Code: Integer;
  Text: AnsiString;
begin
  Result := False;
  try
    ExtractTemporaryFile('Test-InstallManifest.ps1');
  except
    Log('Could not extract the install-manifest check.');
    exit;
  end;
  ResultPath := ExpandConstant('{tmp}\install-manifest-mismatch.txt');
  if FileExists(ResultPath) then
    DeleteFile(ResultPath);
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArg(ExpandConstant('{tmp}\Test-InstallManifest.ps1')) +
    ' -AppDir ' + QuoteArg(ExpandConstant('{app}')) +
    ' -ManifestPath ' + QuoteArg(ManifestPath) +
    ' -ResultPath ' + QuoteArg(ResultPath);
  if not Exec(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    ManifestCheckFailed := True;
    Log('Shellmason could not run the install check. PowerShell could not start Test-InstallManifest.ps1. The installed copy may not run. Reinstall Shellmason from the setup file by hand.');
    exit;
  end;
  if Code = 0 then
  begin
    Log('Installed files match the manifest.');
    Result := True;
    exit;
  end;
  if LoadStringFromFile(ResultPath, Text) and (Pos('check error:', String(Text)) > 0) then
  begin
    ManifestCheckFailed := True;
    LogTextLines(String(Text));
    Log('Shellmason could not run the install check. PowerShell could not finish Test-InstallManifest.ps1. The installed copy may not run. Reinstall Shellmason from the setup file by hand.');
    exit;
  end;
  Log('Installed files do not match the manifest.');
  if LoadStringFromFile(ResultPath, Text) then
    LogTextLines(String(Text))
  else
    Log('The install-manifest check failed with exit code ' + IntToStr(Code) + '.');
end;

function ShippedManifestMatches: Boolean;
begin
  try
    ExtractTemporaryFile('InstallManifest.txt');
  except
    Log('Could not extract the install manifest.');
    Result := False;
    exit;
  end;
  Result := ManifestMatches(ExpandConstant('{tmp}\InstallManifest.txt'));
end;

function InstalledManifestMatches: Boolean;
var
  ManifestPath: String;
begin
  ManifestPath := ExpandConstant('{app}\InstallManifest.txt');
  if not FileExists(ManifestPath) then
  begin
    Result := False;
    exit;
  end;
  Result := ManifestMatches(ManifestPath);
end;

function RecoverStaleBackup: Boolean;
begin
  Result := True;
  NoteLegacyProgramDataBackup;
  if not DirExists(BackupRoot) then
    exit;
  if not FileExists(BackupMarker) then
  begin
    Log('Removing an incomplete upgrade backup from a previous run.');
    DiscardBackup;
    exit;
  end;
  if InstalledManifestMatches then
  begin
    { Extra files can remain after a cleanup that failed. Retry that cleanup
      before the leftover backup is removed. }
    Log('The installed files match the manifest. Retrying cleanup of the leftover upgrade backup.');
    if not RemoveFilesNotInBackup then
    begin
      { PrepareToInstall failure exits with 7, and Inno ignores
        GetCustomSetupExitCode unless setup otherwise finishes with 0.
        Keep the backup, remember the failure, and let setup finish so the
        exit code can be 5. }
      CleanupFailed := True;
      WriteSetupLog('The restored-file cleanup failed. The backup was left at ' + BackupRoot + '.');
      exit;
    end;
    DiscardBackup;
    exit;
  end;
  if ManifestCheckFailed then
  begin
    Log('The install check did not run, so the leftover backup was left in place.');
    Result := False;
    exit;
  end;
  Log('A previous upgrade stopped after backing up the program. Restoring that backup before this run continues.');
  Result := RestoreBackup;
  if Result then
  begin
    if not RemoveFilesNotInBackup then
    begin
      CleanupFailed := True;
      WriteSetupLog('The restored-file cleanup failed. The backup was left at ' + BackupRoot + '.');
    end
    else
      DiscardBackup;
  end
  else
    Log('Could not restore the upgrade backup from a previous run.');
end;

function CreateBackup: Boolean;
var
  AppDir: String;
begin
  Result := True;
  AppDir := ExpandConstant('{app}');
  if not DirExists(AppDir) then
    exit;
  if (not FileExists(AppDir + '\PsGuiBuilder.exe')) and (not FileExists(AppDir + '\Shellmason.exe')) then
    exit;
  if not EnoughDiskForBackup(AppDir, ExpandConstant('{autopf}')) then
  begin
    Result := False;
    exit;
  end;
  if CleanupFailed then
  begin
    Log('Leaving the upgrade backup because the restored-file cleanup failed.');
    BackupCreated := True;
    exit;
  end;
  if BackupCreated then
    DiscardBackup;
  if not ForceDirectories(BackupRoot) then
  begin
    Log('Could not create the upgrade backup folder.');
    Result := False;
    exit;
  end;
  if not RunBackupGuard('Lock') then
  begin
    Log('Could not restrict the upgrade backup to Administrators and SYSTEM.');
    Result := False;
    exit;
  end;
  if not ForceDirectories(BackupFiles) then
  begin
    Log('Could not create the upgrade backup folder.');
    Result := False;
    exit;
  end;
  Log('Backing up the installed program before replacing its files.');
  if not RobocopyMirror(AppDir, BackupFiles) then
  begin
    DiscardBackup;
    Result := False;
    exit;
  end;
  if not SaveStringToFile(BackupMarker, InstalledDisplayVersion + #13#10, False) then
  begin
    Log('Could not mark the upgrade backup complete.');
    DiscardBackup;
    Result := False;
    exit;
  end;
  if not RunBackupGuard('Lock') then
  begin
    Log('Could not give the upgrade backup to Administrators.');
    DiscardBackup;
    Result := False;
    exit;
  end;
  if not RunBackupGuard('Check') then
  begin
    Log('The upgrade backup was not admin-only after it was written.');
    DiscardBackup;
    Result := False;
    exit;
  end;
  BackupCreated := True;
end;

function FinishPrepare: String;
begin
  if CreateBackup then
    Result := ''
  else
    Result := 'Could not back up the installed program. Setup stopped so the installed files are left as they are.';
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
    InstallStarted := True;
  if CurStep = ssPostInstall then
  begin
    // A mismatch is finished in DeinitializeSetup. Aborting here is after commit:
    // Inno would still show Finish and exit 0, and ExitProcess would leave its temp folder.
    if not ShippedManifestMatches then
    begin
      if not ManifestCheckFailed then
      begin
        VerificationFailed := True;
        WriteSetupLog('The new files did not match the manifest, so the previous program will be put back. The installed files are left as that previous version.');
        { Inno reads GetCustomSetupExitCode before DeinitializeSetup. Restore and
          cleanup have to finish here so a failed cleanup can still exit with 5. }
        FinishInterruptedInstall;
      end;
    end
    else
    begin
      if BackupCreated and (not CleanupFailed) then
        DiscardBackup;
      InstallCompleted := True;
      DeleteOldProgramFiles;
      RemoveRuntimeNotInPublish;
      ForEachTaskbarPin(
        ExpandConstant('{app}\PsGuiBuilder.exe'),
        ExpandConstant('{app}\Shellmason.exe'),
        False);
      SeedUserCommandTree();
    end;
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

function CmdHas(const Param: String): Boolean;
var
  Index: Integer;
begin
  Result := False;
  for Index := 1 to ParamCount do
    if CompareText(ParamStr(Index), Param) = 0 then
    begin
      Result := True;
      exit;
    end;
end;

function IsGuidN(const Value: String): Boolean;
var
  Index: Integer;
  Ch: Char;
begin
  Result := Length(Value) = 32;
  if not Result then
    exit;
  for Index := 1 to 32 do
  begin
    Ch := Value[Index];
    if not (((Ch >= '0') and (Ch <= '9')) or ((Ch >= 'a') and (Ch <= 'f')) or ((Ch >= 'A') and (Ch <= 'F'))) then
    begin
      Result := False;
      exit;
    end;
  end;
end;

function WithoutBom(const Value: String): String;
begin
  Result := Trim(Value);
  if (Result <> '') and (Result[1] = #$FEFF) then
    Result := Trim(Copy(Result, 2, MaxInt));
end;

function SameDir(const Left, Right: String): Boolean;
begin
  Result := (Left <> '') and (Right <> '') and
    (CompareText(AddBackslash(Left), AddBackslash(Right)) = 0);
end;

function OriginalUserAppData: String;
var
  OutFile, Params: String;
  Code: Integer;
  Text: AnsiString;
begin
  if OriginalUserAppDataRead then
  begin
    Result := OriginalUserAppDataPath;
    exit;
  end;
  OriginalUserAppDataRead := True;
  OriginalUserAppDataPath := '';
  // The setup temp folder is writable only by the elevated setup. The original user
  // writes the path under the public folder, which that user can write and setup can read.
  OutFile := OriginalUserHandoffFile('appdata');
  if FileExists(OutFile) then
    DeleteFile(OutFile);
  Params := '-NoProfile -NonInteractive -Command ' +
    QuoteArg('$u = New-Object System.Text.UTF8Encoding $false; [IO.File]::WriteAllText(' +
      PsQuote(OutFile) + ', [Environment]::GetFolderPath(''ApplicationData''), $u)');
  if ExecAsOriginalUser(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, Code) and
    (Code = 0) and LoadStringFromFile(OutFile, Text) then
  begin
    if (Length(Text) >= 3) and (Text[1] = #$EF) and (Text[2] = #$BB) and (Text[3] = #$BF) then
      Text := Copy(Text, 4, MaxInt);
    OriginalUserAppDataPath := WithoutBom(String(Text));
  end;
  if FileExists(OutFile) then
    DeleteFile(OutFile);
  if OriginalUserAppDataPath <> '' then
    Log('Original user AppData is ' + OriginalUserAppDataPath + '.')
  else
    Log('Could not read the original user AppData. The setup log will use that user''s temp folder.');
  Result := OriginalUserAppDataPath;
end;

function OriginalUserHandoffFile(const Kind: String): String;
var
  PublicDir: String;
begin
  PublicDir := GetEnv('PUBLIC');
  if PublicDir = '' then
    PublicDir := ExpandConstant('{commonappdata}');
  Result := AddBackslash(PublicDir) + 'shellmason-' +
    ExtractFileName(RemoveBackslash(ExpandConstant('{tmp}'))) + '-' + Kind + '.txt';
end;

procedure WriteSetupLog(const Line: String);
begin
  Log(Line);
  if (not SetupLogReady) or (SetupLogPath = '') then
    exit;
  if not SaveStringToFile(SetupLogPath, Line + #13#10, True) then
    Log('Could not append to the setup log at ' + SetupLogPath + '.');
end;

procedure EnsureSetupLog;
var
  Folder, Stamp, Fallback: String;
begin
  if SetupLogReady then
    exit;
  Stamp := GetDateTimeString('yyyymmdd-hhnnss', '-', '-');
  Folder := '';
  if OriginalUserAppData <> '' then
    Folder := AddBackslash(OriginalUserAppData) + 'Shellmason\logs';
  if (Folder <> '') and ForceDirectories(Folder) then
  begin
    SetupLogPath := Folder + '\setup-' + Stamp + '-' +
      ExtractFileName(RemoveBackslash(ExpandConstant('{tmp}'))) + '.log';
    if SaveStringToFile(SetupLogPath, 'Shellmason setup log' + #13#10, False) then
    begin
      SetupLogReady := True;
      WriteSetupLog('Setup started. This log is ' + SetupLogPath + '.');
      exit;
    end;
  end;
  Fallback := AddBackslash(OriginalUserTemp) + 'Shellmason-logs';
  if ForceDirectories(Fallback) then
  begin
    SetupLogPath := Fallback + '\setup-' + Stamp + '-' +
      ExtractFileName(RemoveBackslash(ExpandConstant('{tmp}'))) + '.log';
    if SaveStringToFile(SetupLogPath, 'Shellmason setup log' + #13#10, False) then
    begin
      SetupLogReady := True;
      WriteSetupLog('Setup started. The AppData log folder could not be written. This log is ' + SetupLogPath + '.');
      exit;
    end;
  end;
  SetupLogPath := '';
  Log('Could not write a setup log.');
end;

function InitializeSetup: Boolean;
begin
  Result := True;
  EnsureSetupLog;
end;

function UpdateCheckSuppressed: Boolean;
var
  Value: String;
begin
  Value := Trim(GetEnv('SHELLMASON_NO_UPDATE_CHECK'));
  Result := (CompareText(Value, '1') = 0) or (CompareText(Value, 'true') = 0) or (CompareText(Value, 'yes') = 0);
end;

function OriginalUserTemp: String;
var
  OutFile, Params: String;
  Code: Integer;
  Text: AnsiString;
begin
  if OriginalUserTempRead then
  begin
    Result := OriginalUserTempPath;
    exit;
  end;
  OriginalUserTempRead := True;
  OriginalUserTempPath := '';
  OutFile := OriginalUserHandoffFile('temp');
  if FileExists(OutFile) then
    DeleteFile(OutFile);
  // The updater calls Path.GetTempPath in the user who started it, then quits.
  // An elevated setup's own TEMP can be a different account. The setup temp folder
  // is admin-only, so the original user writes this path under the public folder.
  Params := '-NoProfile -NonInteractive -Command ' +
    QuoteArg('$u = New-Object System.Text.UTF8Encoding $false; [IO.File]::WriteAllText(' +
      PsQuote(OutFile) + ', [IO.Path]::GetTempPath(), $u)');
  if ExecAsOriginalUser(PowershellExe, Params, '', SW_HIDE, ewWaitUntilTerminated, Code) and
    (Code = 0) and LoadStringFromFile(OutFile, Text) then
  begin
    if (Length(Text) >= 3) and (Text[1] = #$EF) and (Text[2] = #$BB) and (Text[3] = #$BF) then
      Text := Copy(Text, 4, MaxInt);
    OriginalUserTempPath := WithoutBom(String(Text));
  end;
  if FileExists(OutFile) then
    DeleteFile(OutFile);
  if OriginalUserTempPath <> '' then
    Log('Original user temp is ' + OriginalUserTempPath + '.')
  else
  begin
    OriginalUserTempPath := GetEnv('TEMP');
    if OriginalUserTempPath = '' then
      OriginalUserTempPath := ExpandConstant('{localappdata}\Temp');
    Log('Could not read the original user temp. Using ' + OriginalUserTempPath + '.');
  end;
  Result := OriginalUserTempPath;
end;

function SetupCameFromUpdateDownload: Boolean;
var
  Folder, Name, Prefix, Parent: String;
begin
  { 0.3.0, 0.4.0, and 0.5.0 download to the user's temp\Shellmason-update-<guid>
    and quit before PrepareToInstall, so ClosedRunningApps stays false. }
  Result := False;
  Folder := ExtractFileDir(ExpandConstant('{srcexe}'));
  Name := ExtractFileName(Folder);
  Prefix := 'Shellmason-update-';
  if CompareText(Copy(Name, 1, Length(Prefix)), Prefix) <> 0 then
    exit;
  if not IsGuidN(Copy(Name, Length(Prefix) + 1, 32)) then
    exit;
  if Length(Name) <> Length(Prefix) + 32 then
    exit;
  Parent := ExtractFileDir(Folder);
  Result := SameDir(Parent, OriginalUserTemp);
end;

function RelaunchRequested: Boolean;
begin
  { 0.5.1 and later pass /RELAUNCH. Older updaters pass /CLOSEAPPLICATIONS only,
    and the program has already exited by the time this runs. }
  Result := CmdHas('/RELAUNCH') or
    (WizardSilent and CmdHas('/CLOSEAPPLICATIONS') and SetupCameFromUpdateDownload);
end;

function CheckRunningApps: Integer;
var
  AppDir, ListPath: String;
  Code: Integer;
begin
  // A failed check is not "not running". Callers decide whether that may start a window.
  Result := RunCheckFailed;
  AppDir := ExpandConstant('{app}');
  ListPath := ExpandConstant('{tmp}\shellmason-running.txt');
  try
    ExtractTemporaryFile('Close-InstalledShellmason.ps1');
  except
    Log('Could not extract the running-program check. The result is unknown.');
    exit;
  end;
  if (not ListRunningApps(AppDir, ListPath, Code)) or (Code <> 0) then
  begin
    Log('Could not check whether the program is still running. The result is unknown.');
    exit;
  end;
  if ListHasRunningApps(ListPath) then
    Result := RunCheckRunning
  else
    Result := RunCheckNotRunning;
end;

procedure RepairOneShortcut(const LnkPath: String);
var
  Shell, Link: Variant;
  Target, Name, Wanted: String;
begin
  try
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(LnkPath);
    Target := Link.TargetPath;
    Name := ExtractFileName(Target);
    if (CompareText(Name, 'Shellmason.exe') <> 0) and (CompareText(Name, 'PsGuiBuilder.exe') <> 0) then
      exit;
    if CompareText(ExtractFileDir(Target), ExpandConstant('{app}')) <> 0 then
      exit;
    Wanted := RestoredProgramExe;
    if (Wanted = '') or (not FileExists(Wanted)) then
    begin
      DeleteFile(LnkPath);
      Log('Removed a shortcut whose program is gone: ' + LnkPath);
      exit;
    end;
    if CompareText(Target, Wanted) = 0 then
      exit;
    Link.TargetPath := Wanted;
    Link.WorkingDirectory := ExpandConstant('{app}');
    Link.IconLocation := Wanted;
    Link.Save;
    Log('Pointed a shortcut at the restored program: ' + LnkPath);
  except
    Log('Could not repair shortcut ' + LnkPath);
  end;
end;

procedure RepairShortcutsIn(const Dir: String);
var
  Found: TFindRec;
begin
  if not DirExists(Dir) then
    exit;
  if not FindFirst(Dir + '\*.lnk', Found) then
    exit;
  try
    repeat
      RepairOneShortcut(Dir + '\' + Found.Name);
    until not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

procedure RepairRestoredShortcuts;
begin
  RepairShortcutsIn(ExpandConstant('{group}'));
  RepairShortcutsIn(ExpandConstant('{autodesktop}'));
  RepairShortcutsIn(ExpandConstant('{userdesktop}'));
end;

procedure RestoreDisplayVersion;
var
  Version: String;
begin
  Version := BackupRecordedVersion;
  if Version = '' then
  begin
    Log('The backup did not record a version, so Programs and Features was left unchanged.');
    exit;
  end;
  if RegWriteStringValue(HKLM,
    'Software\Microsoft\Windows\CurrentVersion\Uninstall\{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}_is1',
    'DisplayVersion', Version) then
    Log('Set the installed version back to ' + Version + '.')
  else
    Log('Could not set the installed version back to ' + Version + '.');
end;

procedure ShowNotice(const Message: String);
var
  Text: String;
begin
  EnsureSetupLog;
  Text := Message;
  if SetupLogPath <> '' then
    Text := Text + ' The setup log is ' + SetupLogPath + '.'
  else
    Text := Text + ' The setup log could not be written.';
  WriteSetupLog(Text);
  if WizardSilent then
  begin
    WriteSetupLog('Silent setup did not show a notice window.');
    exit;
  end;
  MsgBox(Text, mbError, MB_OK);
end;

procedure RelaunchExistingApp;
var
  Exe, Params, LogPath: String;
  Code: Integer;
begin
  // A finished install is opened from the Start menu.
  if InstallCompleted then
    exit;
  // A half-restored tree is not started. Say so where the user can see it.
  if RestoreFailed then
  begin
    Log('The previous program was not started because the installed files could not be restored.');
    ShowNotice('Shellmason could not put the previous program files back. The installed copy may not run. The backup is still at ' + BackupRoot + '.');
    exit;
  end;
  // The in-app update quits before UAC, so the first list often sees nothing.
  // A silent stop still reopens that program, unless the same list now shows it
  // is still running (that would be a second window).
  // A wizard reopens only after this run closed one.
  if WizardSilent then
  begin
    if not RelaunchRequested then
      exit;
    { A failed check still relaunches. Only a confirmed running program blocks it. }
    if CheckRunningApps = RunCheckRunning then
      exit;
  end
  else if not ClosedRunningApps then
    exit;
  Exe := RestoredProgramExe;
  if (Exe = '') or (not FileExists(Exe)) then
    exit;
  LogPath := SetupLogPath;
  if LogPath = '' then
  begin
    try
      LogPath := ExpandConstant('{log}');
    except
      LogPath := '';
    end;
  end;
  if LogPath <> '' then
    Params := '--update-aborted ' + QuoteArg(LogPath)
  else
    Params := '--update-aborted';
  if UpdateCheckSuppressed then
    Params := Params + ' --no-update-check';
  ExecAsOriginalUser(Exe, Params, '', SW_SHOWNORMAL, ewNoWait, Code);
end;

procedure LaunchAfterSilentSuccess;
var
  Code: Integer;
begin
  if not RelaunchRequested then
    exit;
  { A failed or positive running check must not open a second window. }
  if CheckRunningApps <> RunCheckNotRunning then
    exit;
  if not FileExists(ExpandConstant('{app}\Shellmason.exe')) then
    exit;
  if UpdateCheckSuppressed then
    ExecAsOriginalUser(ExpandConstant('{app}\Shellmason.exe'), '--no-update-check', '', SW_SHOWNORMAL, ewNoWait, Code)
  else
    ExecAsOriginalUser(ExpandConstant('{app}\Shellmason.exe'), '', '', SW_SHOWNORMAL, ewNoWait, Code);
end;

function RestoredProgramExe: String;
var
  Version: String;
begin
  Result := '';
  Version := BackupRecordedVersion;
  { 0.3.0, 0.4.0, and 0.5.0 start PsGuiBuilder.exe. A leftover Shellmason.exe
    from the failed install must not win over that restored program. }
  if (Version = '0.3.0') or (Version = '0.4.0') or (Version = '0.5.0') then
  begin
    if FileExists(ExpandConstant('{app}\PsGuiBuilder.exe')) then
    begin
      Result := ExpandConstant('{app}\PsGuiBuilder.exe');
      exit;
    end;
  end;
  if FileExists(ExpandConstant('{app}\Shellmason.exe')) then
    Result := ExpandConstant('{app}\Shellmason.exe')
  else if FileExists(ExpandConstant('{app}\PsGuiBuilder.exe')) then
    Result := ExpandConstant('{app}\PsGuiBuilder.exe');
end;

procedure FinishInterruptedInstall;
begin
  if RestoreDone then
    exit;
  if (not InstallStarted) or InstallCompleted or (not BackupCreated) then
    exit;
  RestoreDone := True;
  if ManifestCheckFailed then
  begin
    WriteSetupLog('The install check did not run, so the new files were left as they are. The backup was left in place.');
    exit;
  end;
  WriteSetupLog('Installation did not finish. Restoring the previous program files.');
  if RestoreBackup then
  begin
    if not RemoveFilesNotInBackup then
    begin
      CleanupFailed := True;
      WriteSetupLog('The restored-file cleanup failed. The backup was left at ' + BackupRoot + '.');
    end;
    if VerificationFailed then
    begin
      WriteSetupLog('The new files did not match the manifest, so the previous program was put back. The installed files are left as that previous version.');
      RepairRestoredShortcuts;
      RestoreDisplayVersion;
    end;
    if not CleanupFailed then
      DiscardBackup;
  end
  else
    RestoreFailed := True;
end;

procedure DeinitializeSetup;
begin
  EnsureSetupLog;
  FinishInterruptedInstall;
  if BackupCreated and InstallCompleted and (not CleanupFailed) then
    DiscardBackup;
  if ManifestCheckFailed then
  begin
    ShowNotice('Shellmason could not run the install check. PowerShell could not run Test-InstallManifest.ps1. The installed copy may not run. Reinstall Shellmason from the setup file by hand. The backup is still at ' + BackupRoot + '.');
    exit;
  end;
  if InstallCompleted then
  begin
    if CleanupFailed then
      ShowNotice('The previous program files were put back, but setup could not remove every file from the failed install. The backup is still at ' + BackupRoot + '.')
    else if WizardSilent and RelaunchRequested and (not VerificationFailed) then
      LaunchAfterSilentSuccess;
    exit;
  end;
  if CleanupFailed and (not RestoreFailed) then
    ShowNotice('The previous program files were put back, but setup could not remove every file from the failed install. The backup is still at ' + BackupRoot + '.')
  else if VerificationFailed and (not RestoreFailed) then
    ShowNotice('The new files did not match the manifest, so the previous program was put back. The installed files are left as that previous version.');
  RelaunchExistingApp;
end;

function GetCustomSetupExitCode: Integer;
begin
  if VerificationFailed or ManifestCheckFailed or CleanupFailed then
    Result := 5
  else
    Result := 0;
end;
