# Changelog

Versions follow the `VERSION` file. A `v*` tag on that version publishes the GitHub Release. Each version section is what shipped in that version. Unreleased / maintenance is not a release.

## Unreleased / maintenance

- Actions artifact storage was over the account quota, so artifact uploads were refused. Workflow artifacts are kept for 7 days. The installer upload sets `retention-days: 7`. `.github/workflows/cleanup-artifacts.yml` runs every Monday and can be run by hand. It deletes workflow-run artifacts older than the chosen number of days (default 7). It does not delete releases, tags, caches, workflow runs, or logs.

## 0.5.3

- If setup stops while copying files, it puts the previous program files back from a backup made before the copy, then deletes that backup. A backup left by a crash is restored at the start of the next run. An incomplete backup is discarded. The previous program is started again, not as administrator, when an in-app update stops and that program is not still running. If the running-program check fails, a silent in-app update still reopens the previous program, and a finished silent update does not open a second window.
- A silent install opens Shellmason when it was started with `/RELAUNCH`, or when setup itself is in the updating user's temp folder, `%TEMP%\Shellmason-update-<id>`, and was started with `/CLOSEAPPLICATIONS`. That temp folder is read from the registry of the user who started the update, using that user's SID, without expanding the value in the elevated setup process. `%USERPROFILE%` and the other user folders are expanded from that user's profile path, not any folder named Temp. Shellmason 0.3.0, 0.4.0, and 0.5.0 download there, pass `/CLOSEAPPLICATIONS`, and quit before setup looks for them. Shellmason 0.5.1 and later pass `/RELAUNCH`. A silent install from any other folder stays silent. If the program is still running, setup does not open a second window. If the previous files cannot be put back, the previous program is not started. An interactive install shows a window that names the setup log and `%ProgramFiles%\Shellmason.upgrade-backup`. A silent install, including `/VERYSILENT /SUPPRESSMSGBOXES`, writes that notice to the log and does not show a window.
- Setup writes the log to `%ProgramData%\Shellmason\logs\setup-<timestamp>-<id>.log`, even when `/LOG` was not passed. Elevated setup creates that folder, gives Administrators and SYSTEM full control, and gives Users read access. Setup stops if the folder is a reparse point or is owned by an account other than Administrators, SYSTEM, or TrustedInstaller. An interactive run then shows a window that names that folder and the reason, and setup exits with code 1. A run with `/VERYSILENT` or `/SUPPRESSMSGBOXES` does not show that window. The rollback notice names that full path. Setup does not write the log under a path a standard user supplied.
- The Launch Shellmason box on the finish page is shown only when this run closed the program, and it starts checked. It is not shown when the program was already closed.
- The upgrade backup is `%ProgramFiles%\Shellmason.upgrade-backup`. A standard user cannot create that folder. Setup does not use it if Users or Authenticated Users can create files in Program Files, or if Everyone can, or if that folder's owner is not TrustedInstaller, SYSTEM, or Administrators. The backup is removed only after every installed file matches the manifest shipped with setup. If a file is missing or different, setup writes each difference to the setup log, puts the previous files back, removes files from the failed install that are listed in the new manifest and are not in the backup, points the shortcuts at the restored program, sets the installed version back, and exits with code 5, the same code as a copy that was aborted. A file you added under the install folder is left in place. Setup does not follow a junction during that cleanup. The backup is deleted only after the cleanup succeeds. If the cleanup fails after the files were copied, the backup stays, the notice names `%ProgramFiles%\Shellmason.upgrade-backup`, and setup exits with code 5. That cleanup runs before setup chooses its exit code. If cleanup of a leftover backup fails at the start of the next run, setup stops before changing the install folder, keeps the backup, says the installed files are left as they are, and exits with code 7. A backup left for the next run gets the same cleanup again, including when the installed files already match the manifest. After a restore, setup starts the program that matches the restored version. The program is opened again under the same rules as any other stopped update, and the setup log line matches the notice. An interactive install shows that notice once. A silent install does not show it. The finish page says the previous version will be put back, because that happens when setup exits. Launch is not offered after a failed check. The uninstaller in the program folder is part of the restored files. A setup that stops after the files are copied but before the backup is removed leaves that backup. The next run puts it back unless the installed files already match the manifest. If PowerShell cannot run the install check, setup says so, leaves the backup, and exits with code 5. Reinstall Shellmason from the setup file by hand. If the backup folder cannot be removed, that is written to the setup log. Setup does not restore a backup left in `%ProgramData%\Shellmason\upgrade-backup`. Shortcuts and the uninstall registry entry are not in the backup.
- Old `mscordaccore_*.dll` and `mscordbi_*.dll` files are removed after a successful upgrade, including files in subfolders, when their names are not in the list taken from this version's publish folder.
- `--no-update-check`, or `SHELLMASON_NO_UPDATE_CHECK` set to `1`, `true`, or `yes`, skips the update check. Upgrade tests start from an installed 0.5.3 and use that switch so the restored copy does not install a published release.
- The release file stays `Shellmason-Setup-<version>.exe` with a `.sha256` beside it.

## 0.5.2

- A failed upgrade no longer deletes `PsGuiBuilder.exe` before the new files are committed. If that copy fails, the previous version is still on disk and setup starts it again, not as administrator. `PsGuiBuilder.exe` is removed only after the new files are in place.
- A silent update from inside the app ends with one `Shellmason.exe` window. That updater still uses its silent flags and does not pass a directory.
- When you run setup yourself and it had to close the program, the finish page offers Launch Shellmason, and that box starts checked.
- After a successful upgrade, `mscordaccore_*.dll` and `mscordbi_*.dll` files that the new install did not replace are removed. `unins000.dat` stays, because it is the uninstall database.
- A taskbar shortcut in the current user's pinned folder that opens `PsGuiBuilder.exe` is pointed at `Shellmason.exe`. Uninstall removes a pin in that folder that opens the installed program. A pin Windows stored somewhere else, or any other shortcut you made, still has to be pinned again to `Shellmason.exe`.
- The release file stays `Shellmason-Setup-<version>.exe` with a `.sha256` beside it.

## 0.5.1

- Projects, folders, assembly names, and C# namespaces are Shellmason. The elevated helper is `Shellmason.ElevatedHost.exe`, started from `elevated-host`. A command lookup sets `SHELLMASON_COMMAND` only for that probe.
- Shellmason 0.3.0 and 0.4.0 can install this update from inside the app. They already look for `Shellmason-Setup-<version>.exe`.
- The installer id is unchanged, so an upgrade updates the existing uninstall entry and does not add a second one. It stays in the folder already in use. A 0.3.0 copy at `C:\Program Files\PsGuiBuilder` stays there. That folder name is cosmetic. The program file in it is `Shellmason.exe`. A copy already in `C:\Program Files\Shellmason` stays there. A new install uses `C:\Program Files\Shellmason`. The directory page is not shown when a previous install is found, so the wizard cannot create a second copy. The in-app updater does not pass a directory, so a silent update uses that same folder.
- A taskbar pin, or a shortcut you created yourself, that still points at `PsGuiBuilder.exe` has to be pinned again to `Shellmason.exe`. The Start menu and desktop shortcuts created by setup are updated.
- If `PsGuiBuilder.exe`, `Shellmason.exe`, or the elevated host is running from the install folder, setup asks to close it. A silent update closes it. An empty process path is treated as still running. If it is still running, setup stops and does not change the installed files. If a silent update stops, the reason is written to `%APPDATA%\Shellmason\setup.log`. If that folder cannot be created, the log is `%TEMP%\Shellmason-setup.log`. A silent update that stops starts the previous program again, unless that program is still running, and it does not run that program as administrator. An update you run yourself starts the previous program again only when this run closed it. Shellmason 0.5.1 and later also show the reason in the window. Shellmason 0.3.0 and 0.4.0 reopen with no notice. 0.3.0 and this version do not create a named mutex, so setup finds those processes by their path. Restart Manager does not close a file that setup only deletes.
- In that folder it deletes `PsGuiBuilder.exe`, `PsGuiBuilder.dll`, `PsGuiBuilder.deps.json`, `PsGuiBuilder.runtimeconfig.json`, `PsGuiBuilder.Core.dll`, `PsGuiBuilder.PowerShell.dll`, and `PsGuiBuilder.ElevatedHost.exe` with its dll, deps, and runtimeconfig, including `PsGuiBuilder.Core.dll` under `elevated-host`. The Start menu and desktop shortcuts point at `Shellmason.exe` there. `PsGuiBuilder.installed` is still the marker beside the executable. JSON in `%APPDATA%\PsGuiBuilder` is still copied when the Shellmason copy is missing. `PSGUIBUILDER_SHELL` is still read when `SHELLMASON_SHELL` is not set. The release file stays `Shellmason-Setup-<version>.exe` with a `.sha256` beside it.

## 0.5.0

- In-app updates fail closed. If the SHA-256 checksum is missing, cannot be fetched, cannot be parsed, or does not match the downloaded installer, Shellmason deletes the download, does not start it, writes the reason to `%APPDATA%\Shellmason\update.log`, and shows that the update was blocked because it could not be verified, with a link to the releases page. The checksum is the `.sha256` file on the same GitHub release. The download stays open from that check until the installer is started, and the checksum is checked again immediately before start.
- The installers are not code-signed. The checksum proves the download is intact, not who made it.
- Users on v0.4.0 or earlier still have the old updater, so the checksum protection starts working only after they install 0.5.0. They get 0.5.0 through the old updater or a manual install.
- The core library, the elevated helper, and the in-process PowerShell host describe themselves as Shellmason.
- The example registry key in the command tree is `HKCU:\Software\Shellmason`.
- A long command that is written to a temporary script is named `Shellmason-<guid>.ps1`.
- `SHELLMASON_SHELL` chooses the PowerShell 7 executable. `PSGUIBUILDER_SHELL` is still read when `SHELLMASON_SHELL` is not set. A command that asks for Windows PowerShell 5.1 ignores both.

## 0.4.0

- The GitHub repository is [T2112/Shellmason](https://github.com/T2112/Shellmason). The README, docs, badges, issue templates, project metadata, and the in-app update check use that name.
- The installed program file is `Shellmason.exe`. An upgrade keeps the installer id and the folder already in use, removes `PsGuiBuilder.exe`, and points the Shellmason shortcuts at `Shellmason.exe`. Open Shellmason from the Start menu after updating.
- The release file stays `Shellmason-Setup-<version>.exe`, with a `.sha256` beside it. Shellmason 0.3.0 looks for that file name, so an installed 0.3.0 copy can download and run this update.
- Settings stay in `%APPDATA%\Shellmason`. JSON files already in `%APPDATA%\PsGuiBuilder` are still copied when the Shellmason copy is missing. The old folder is left in place.
- The elevated helper is still `PsGuiBuilder.ElevatedHost.exe`. `PSGUIBUILDER_SHELL` is unchanged.

## 0.3.0

- The product is named Shellmason. The installer file is `Shellmason-Setup-<version>.exe`, the Start menu shortcut is Shellmason, and the program file is still `PsGuiBuilder.exe`. The installer id is unchanged, so an upgrade keeps the folder it was already installed in.
- The first launch copies JSON files from `%APPDATA%\PsGuiBuilder` into `%APPDATA%\Shellmason` when the Shellmason copy is missing, and leaves the old folder in place.
- Favorites / Common stays the curated `command-tree.json`. Installed commands lists modules and commands from `Get-Module -ListAvailable` and `Get-Command`, grouped by module or noun, with search and module, noun, and verb filters. The catalog is cached per shell, PowerShell 7 or Windows PowerShell 5.1.
- Choosing an installed command builds the sentence from its parameter sets, types, mandatory flags, `ValidateSet` choices, switches, arrays, and the `Get-Help` synopsis. An optional pipeline step can be appended.
- If a command needs a module that is not installed, Shellmason says what it will install and waits for Yes. Gallery modules use `Install-Module -Scope CurrentUser`. RSAT modules use `Add-WindowsCapability`. Hyper-V uses `Enable-WindowsOptionalFeature`.
- On launch, and from Help > Check for updates, the app reads the latest GitHub release with no token. A newer release can download `Shellmason-Setup-<version>.exe`, check its size and checksum, and run it. Later asks again next time. Skip this version stays quiet until a newer release.
- The default command tree has 19 categories and 115 commands.
- A manual run from `main`, or a `v*` tag, publishes a normal GitHub Release, not a draft and not a prerelease.

## 0.2.0

- The window, the program, and the installer use an app icon.
- The default command tree has 15 categories and 86 commands.
- Load new default commands adds commands that are in the new default and missing from the AppData copy. It leaves entries you already have, including edits, as they are.

## 0.1.0

- A .NET 8 WPF app loads `command-tree.json`, cascades searchable choices into a sentence form, previews a quoted PowerShell command, and runs it through an elevated helper.
- Parameter types include switch, bool, int, number, secure string, and array. Blank optional flags are omitted. Search is fuzzy.
- Runs default to PowerShell 7, with a per-command Windows PowerShell 5.1 option and a clear fallback when `pwsh` is missing.
- A command can require a service sign-in without storing the password. The credential dialog starts empty on every run, the password is discarded when the run ends, and other windows wait until that dialog closes.
- The Inno Setup installer is a self-contained win-x64 publish with the elevated helper. It shows the LICENSE, installs to Program Files, and leaves the per-user command tree in `%APPDATA%` alone on upgrade.
- The published app copies the elevated helper from its win-x64 output. Windows CI reads PowerShell pipe output with the encoding the process used.
