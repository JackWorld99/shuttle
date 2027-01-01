; Shuttle Windows installer (Inno Setup 6)
; Copied from LocalSend's compile_windows_exe-inno.iss and modified. Differences from upstream:
; - Name, exe and AppId are Shuttle's own. With the same AppId as the official LocalSend, the two would
;   overwrite and uninstall each other.
; - The MSIX helper sections are removed: on uninstall, upstream runs
;   Get-AppxPackage LocalSend.App | Remove-AppxPackage, which would remove the official LocalSend's component.
;   Our exe is unsigned, so it could not install the MSIX helper anyway (the portable zip leaves it out too).
; - Per-user install only: no administrator rights and no "install for all users" question. Default location:
;   %LOCALAPPDATA%\Programs\Shuttle.
; - The UI follows the Windows display language: Simplified Chinese on Chinese Windows, English everywhere else
;   (no language dialog).
; - If Shuttle is running before install / uninstall, setup asks to quit it from the tray first.
; - On uninstall, asks whether to delete the settings too (default: no), and removes the autostart entry and the
;   "Send to" shortcut that Shuttle itself created.
; - Auto-update: after downloading and verifying a new installer, Shuttle starts it like this:
;     Shuttle-Setup-x.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SHUTTLEUPDATE=1 [/STAGE=1] [/PORTABLE=1] [/HIDDEN=1]
;                         /DIR=<program folder> /LOG=<log file>
;   In update mode the new version is first unpacked completely into <program folder>\_update\new, which takes 10 to
;   20 seconds and touches nothing that is in use. Then every file is swapped for its new one by renaming, which takes
;   a fraction of a second and works even if Shuttle is running; if one file can't be swapped, all of them go back.
;   (VS Code updates itself the same way.) Before this, files were replaced one by one while they were unpacked, and
;   Shuttle being opened in the middle of it left half of the new version and half of the old one (2027-01-01).
;   Setup then opens Shuttle: the new version, or the old one if it didn't work out. With /HIDDEN=1 it opens in the tray.
;   /STAGE=1 (builds after 2335): Shuttle stays open while the new version is unpacked, see WaitForShuttleToQuit.
;   Older builds quit right after starting setup, so setup shows a small window of its own meanwhile, see ShowNotice.
;   /PORTABLE=1 = portable copy: installs into its own folder without an uninstaller, Start menu or desktop
;   shortcuts (like the portable zip).
;
; Settings file: a settings.json next to Shuttle.exe is used if present (portable mode), otherwise
; %APPDATA%\Shuttle\settings.json (see app/lib/provider/persistence_provider.dart). The installer contains no
; settings.json and leaves an existing one alone on upgrade (installing over an older version).
;
; Build (for CI see .github/workflows/shareme_windows.yml):
;   iscc "/DPayloadDir=<Release folder of flutter build windows, with the VC runtime DLLs added>" "/DResultDir=<output folder>"
;        "/DMyAppVersion=<version from support/scripts/shuttle_version.sh>" support\scripts\shuttle_windows-inno.iss
; The exe is unsigned, so there is no SignTool.

#ifndef PayloadDir
  #define PayloadDir "..\..\app\build\windows\x64\runner\Release"
#endif
#ifndef ResultDir
  #define ResultDir "..\..\app\build\installer"
#endif
#ifndef MyAppVersion
  #define MyAppVersion "1.18.2"
#endif

#define MyAppName "Shuttle"
#define MyAppExeName "Shuttle.exe"

; The program's files as a list, one line for each. Used twice: for the uninstaller and for the code that swaps them
; (ListFor says which of the two).
#define FileLine(str Name) \
  (ListFor == "uninstall" ? "Type: files; Name: ""{app}\" + Name + """" : "  Files.Add('" + Name + "');") + NewLine
#define FolderLine(str Name) \
  ListFor == "uninstall" ? "Type: dirifempty; Name: ""{app}\" + Name + """" + NewLine : ""
#define FoundLines(str Folder, int Handle, int Found) \
  Found \
    ? (Local[0] = FindGetFileName(Handle), \
       (Local[0] == "." || Local[0] == ".." \
         ? "" \
         : (DirExists(PayloadDir + "\" + Folder + Local[0]) \
           ? FolderLine(Folder + Local[0]) + FolderLines(Folder + Local[0] + "\", "*") \
           : FileLine(Folder + Local[0])))) \
      + FoundLines(Folder, Handle, FindNext(Handle)) \
    : ""
#define FolderLines(str Folder, str Mask) \
  Local[0] = FindFirst(PayloadDir + "\" + Folder + Mask, faAnyFile), \
  FoundLines(Folder, Local[0], Local[0])
#define ProgramLines() \
  FileLine(MyAppExeName) + FolderLines("", "*.dll") + FolderLine("data") + FolderLines("data\", "*")

[Setup]
; Shuttle's own AppId. Do not change it: upgrades rely on it to recognize an existing install, and a different
; AppId would install a second copy.
AppId={{7840FBA4-023A-4668-BCE2-D17981C43955}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppName}
DefaultDirName={autopf}\{#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir={#ResultDir}
OutputBaseFilename=Shuttle-Setup-{#MyAppVersion}
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
; Portable update (/PORTABLE=1): no uninstaller and no entry in "Installed apps" (the portable-mode use of
; Uninstallable described in the Inno Setup documentation)
Uninstallable=not IsPortable
CreateUninstallRegKey=not IsPortable
Compression=lzma
SolidCompression=yes
WizardStyle=modern
; Two at once would work on the same files
SetupMutex=ShuttleSetup
; An update doesn't touch files in use (see above), and without one Shuttle has been asked to quit before. Looking for
; programs that use the files took 5 seconds
CloseApplications=no
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible
; Pick the language from the Windows display language instead of asking (English, the first entry, is the fallback)
ShowLanguageDialog=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "..\build\windows\inno\ChineseSimplified.isl"

[CustomMessages]
english.ShuttleRunning=Shuttle is running.%n%nFind the Shuttle icon in the tray at the bottom right of the screen, right-click it and choose Exit, then click Retry.
english.DeleteSettings=Also delete Shuttle's settings?%n%nThey hold this computer's device identity and pairings. If you delete them and install again, your phone has to scan the QR code to pair again.%n%nIf you're not sure, choose No.
chinesesimplified.ShuttleRunning=Shuttle 正在运行。%n%n请在屏幕右下角的托盘里找到 Shuttle 图标，右键选「退出」，然后点「重试」。
chinesesimplified.DeleteSettings=要不要同时删除 Shuttle 的设置？%n%n设置里有这台电脑的设备身份和配对记录。删了以后再安装，手机要重新扫码配对。%n%n不确定就选「否」。

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; For ShowNotice. Comes first, so that getting at it doesn't mean unpacking everything else before it
Source: "..\..\app\windows\runner\resources\app_icon.ico"; Flags: dontcopy
Source: "{#PayloadDir}\{#MyAppExeName}"; DestDir: "{code:FilesFolder}"; Flags: ignoreversion
Source: "{#PayloadDir}\*.dll"; DestDir: "{code:FilesFolder}"; Flags: ignoreversion
Source: "{#PayloadDir}\data\*"; DestDir: "{code:FilesFolder}\data"; Flags: ignoreversion recursesubdirs createallsubdirs
; NOTE: Don't use "Flags: ignoreversion" on any shared system files

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Check: not IsPortable
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon; Check: not IsPortable

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; The uninstaller itself only knows files that were put in place without an update. These lines add what came with one.
#define ListFor "uninstall"
#emit ProgramLines()
Type: filesandordirs; Name: "{app}\_update"
; "Send to" shortcut created when the context menu option is turned on in the app's settings
; (app/lib/util/native/context_menu_helper.dart)
Type: files; Name: "{userappdata}\Microsoft\Windows\SendTo\{#MyAppName}.lnk"

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#StringChange(SetupSetting("AppId"), "{{", "{")}_is1';

var
  { Update mode: this setup, and not another one, is working on the program's folder }
  UpdateBegun: Boolean;
  { Update mode: the new version is in place }
  UpdateInstalled: Boolean;
  { Update mode: Shuttle was in the tray and goes back there }
  BackToTray: Boolean;
  { Update mode: the version in "Installed apps" before this update }
  VersionBefore: String;
  Notice: TSetupForm;
  NoticeBar: TPanel;
  NoticeBarWidth: Integer;

function ShowWindow(Wnd: HWND; Command: Integer): BOOL; external 'ShowWindow@user32.dll stdcall setuponly';
function CreateFile(Name: String; Access, Share: DWORD; Security: Longint; Disposition, Flags: DWORD; Template: Longint): Longint;
  external 'CreateFileW@kernel32.dll stdcall setuponly';
function CloseHandle(Handle: Longint): BOOL; external 'CloseHandle@kernel32.dll stdcall setuponly';
function FindWindow(ClassName, Title: String): HWND; external 'FindWindowW@user32.dll stdcall setuponly';
function GetWindowLong(Wnd: HWND; Index: Integer): Longint; external 'GetWindowLongW@user32.dll stdcall setuponly';
function SetWindowPos(Wnd, After: HWND; X, Y, Width, Height: Integer; Flags: UINT): BOOL;
  external 'SetWindowPos@user32.dll stdcall setuponly';
function LoadIconWithScaleDown(Instance: Longint; Name: String; Width, Height: Integer; var Icon: THandle): Integer;
  external 'LoadIconWithScaleDown@comctl32.dll stdcall setuponly delayload';
function DrawIconEx(DC: THandle; X, Y: Integer; Icon: THandle; Width, Height: Integer; Step: UINT; Brush: THandle; Flags: UINT): BOOL;
  external 'DrawIconEx@user32.dll stdcall setuponly';
function DwmSetWindowAttribute(Wnd: HWND; Attribute: DWORD; var Value: Integer; Size: DWORD): Integer;
  external 'DwmSetWindowAttribute@dwmapi.dll stdcall setuponly';

function IsUpdate(): Boolean;
begin
  Result := ExpandConstant('{param:SHUTTLEUPDATE|0}') = '1';
end;

function IsPortable(): Boolean;
begin
  Result := ExpandConstant('{param:PORTABLE|0}') = '1';
end;

{ Update mode: Shuttle stays open while the new version is unpacked (see WaitForShuttleToQuit) }
function ShuttleStaysOpen(): Boolean;
begin
  Result := ExpandConstant('{param:STAGE|0}') = '1';
end;

{ Update mode: the program's folder, and the one in it where the new version is unpacked. It has to be inside: a file can
  only be moved by renaming it within one drive. }
function ProgramFolder(): String;
begin
  Result := AddBackslash(ExpandConstant('{param:DIR|}'));
end;

function UpdateFolder(): String;
begin
  Result := ProgramFolder() + '_update\';
end;

{ Where [Files] puts the program: in place, or when updating next to the version that is in use }
function FilesFolder(Param: String): String;
begin
  if IsUpdate() then
    Result := UpdateFolder() + 'new'
  else
    Result := ExpandConstant('{app}');
end;

{ Uses WMI to look for any process named Shuttle.exe (portable copies count too: two running copies would
  compete for the port and share one device identity).
  If the query fails, assume it is not running; Inno itself prompts later if files are in use. }
function IsShuttleRunning(): Boolean;
var
  Locator, Service, Procs: Variant;
begin
  Result := False;
  try
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('.', 'root\CIMV2');
    Procs := Service.ExecQuery('SELECT ProcessId FROM Win32_Process WHERE Name = ''{#MyAppExeName}''');
    Result := Procs.Count > 0;
  except
    Result := False;
  end;
end;

{ Never force-close Shuttle on the user's behalf here: it may be in the middle of something.
  In a silent install (/SUPPRESSMSGBOXES) the dialog takes its default answer "Cancel", so setup exits instead
  of hanging. }
function WaitUntilShuttleClosed(): Boolean;
begin
  Result := True;
  while IsShuttleRunning() do
  begin
    if SuppressibleMsgBox(CustomMessage('ShuttleRunning'), mbError, MB_RETRYCANCEL, IDCANCEL) = IDCANCEL then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

{ Whether the program in this exe is running. Opening the exe of a running program for writing fails with error 32 (in use).
  Finding out this way takes no time; asking Windows for its list of programs (see EndShuttle) takes up to a second. }
function IsRunning(ExePath: String): Boolean;
var
  Exe: Longint;
begin
  Exe := CreateFile(ExePath, $40000000, 7, 0, 3, 0, 0);
  Result := (Exe = -1) and (DLLGetLastError() = 32);
  if Exe <> -1 then
    CloseHandle(Exe);
end;

{ Update mode: whether the Shuttle being updated is running, also if its exe has already been swapped for the new one. Only
  that one counts: another copy on the same PC has nothing to do with it. }
function IsTargetRunning(): Boolean;
begin
  Result := IsRunning(ProgramFolder() + '{#MyAppExeName}') or IsRunning(UpdateFolder() + 'old\{#MyAppExeName}');
end;

function WaitWhileTargetRuns(Seconds: Integer): Boolean;
var
  I: Integer;
begin
  for I := 1 to Seconds * 20 do
  begin
    if not IsTargetRunning() then
      Break;
    Sleep(50);
  end;
  Result := not IsTargetRunning();
end;

{ Shuttle's own language and appearance, if they were changed in its settings: the first two letters of the value, or ''. }
function ShuttleSetting(Name: String): String;
var
  Settings: AnsiString;
  Start: Integer;
begin
  Result := '';
  if not LoadStringFromFile(ProgramFolder() + 'settings.json', Settings) then
    if not LoadStringFromFile(ExpandConstant('{userappdata}\{#MyAppName}\settings.json'), Settings) then
      Exit;
  Start := Pos('"flutter.' + Name + '":"', String(Settings));
  if Start > 0 then
    Result := Copy(String(Settings), Start + Length(Name) + 12, 2);
end;

{ Pixels at 100 % to pixels on this screen. (ScaleX and ScaleY go by the font, which stretches things.) }
function Px(Pixels: Integer): Integer;
begin
  Result := Pixels * WizardForm.Font.PixelsPerInch div 96;
end;

{ Update mode: a small window while Shuttle is closed. Builds up to 2335 quit right after starting setup, and then nothing
  was on the screen for 10 to 20 seconds, so people opened Shuttle again in the middle of the update. Later ones are only
  closed for a moment. }
procedure ShowNotice(Full: Boolean);
var
  Icon: TBitmapImage;
  IconHandle: THandle;
  Text: TLabel;
  Track: TPanel;
  Dark, Chinese: Boolean;
  LightApps: Cardinal;
  Corners: Integer;
begin
  try
    Chinese := ActiveLanguage() = 'chinesesimplified';
    if ShuttleSetting('ls_locale') <> '' then
      Chinese := ShuttleSetting('ls_locale') = 'zh';
    LightApps := 1;
    RegQueryDWordValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'AppsUseLightTheme', LightApps);
    Dark := LightApps = 0;
    if ShuttleSetting('ls_theme') = 'da' then
      Dark := True;
    if ShuttleSetting('ls_theme') = 'li' then
      Dark := False;

    Notice := CreateCustomForm(Px(300), Px(92), True, True);
    Notice.Caption := '{#MyAppName}';
    Notice.BorderStyle := bsNone;
    { Without its frame the inside has become as large as the outside was }
    Notice.Width := Px(300);
    Notice.Height := Px(92);
    { The colors of app/lib/config/shareme_theme.dart, written as blue, green, red }
    if Dark then
      Notice.Color := $191B1E
    else
      Notice.Color := $F0F7FB;

    ExtractTemporaryFile('app_icon.ico');
    Icon := TBitmapImage.Create(Notice);
    Icon.Parent := Notice;
    Icon.Width := Px(44);
    Icon.Height := Px(44);
    Icon.Top := (Notice.ClientHeight - Icon.Height) div 2;
    Icon.Left := Icon.Top;
    Icon.Bitmap.Width := Icon.Width;
    Icon.Bitmap.Height := Icon.Height;
    Icon.Bitmap.Canvas.Brush.Color := Notice.Color;
    Icon.Bitmap.Canvas.Pen.Color := Notice.Color;
    Icon.Bitmap.Canvas.Rectangle(0, 0, Icon.Width, Icon.Height);
    if LoadIconWithScaleDown(0, ExpandConstant('{tmp}\app_icon.ico'), Icon.Width, Icon.Height, IconHandle) = 0 then
      DrawIconEx(Icon.Bitmap.Canvas.Handle, 0, 0, IconHandle, Icon.Width, Icon.Height, 0, 0, 3);

    Text := TLabel.Create(Notice);
    Text.Parent := Notice;
    Text.Font.Size := 11;
    if Chinese then
    begin
      Text.Font.Name := 'Microsoft YaHei UI';
      Text.Font.Style := [fsBold];
      Text.Caption := '正在更新 Shuttle';
    end
    else
    begin
      Text.Font.Name := 'Segoe UI Semibold';
      Text.Caption := 'Updating Shuttle';
    end;
    if Dark then
      Text.Font.Color := $EBEFF3
    else
      Text.Font.Color := $1A1716;
    Text.Left := Icon.Left + Icon.Width + Px(16);

    Track := TPanel.Create(Notice);
    Track.Parent := Notice;
    Track.BevelOuter := bvNone;
    Track.ParentBackground := False;
    Track.Left := Text.Left;
    Track.Height := Px(3);
    Track.Width := Notice.ClientWidth - Track.Left - Icon.Left;
    if Dark then
      Track.Color := $32373B
    else
      Track.Color := $D7DEE1;

    { The text and the bar together in the middle }
    Text.Top := (Notice.ClientHeight - Text.Height - Px(11) - Track.Height) div 2;
    Track.Top := Text.Top + Text.Height + Px(11);

    NoticeBar := TPanel.Create(Notice);
    NoticeBar.Parent := Track;
    NoticeBar.BevelOuter := bvNone;
    NoticeBar.ParentBackground := False;
    NoticeBar.Height := Track.Height;
    NoticeBarWidth := Track.Width;
    if Full then
      NoticeBar.Width := NoticeBarWidth
    else
      NoticeBar.Width := 0;
    if Dark then
      NoticeBar.Color := $2F57E0
    else
      NoticeBar.Color := $274AD4;

    Notice.FlipAndCenterIfNeeded(False, WizardForm, False);
    { Rounded corners and a shadow on Windows 11; older versions don't know this attribute }
    Corners := 2;
    DwmSetWindowAttribute(Notice.Handle, 33, Corners, 4);
    { In front of everything, but without taking the keyboard away from what the user is doing, as Notice.Show() would }
    SetWindowPos(Notice.Handle, -1, 0, 0, 0, 0, $13);
    ShowWindow(NoticeBar.Handle, 4);
    ShowWindow(Track.Handle, 4);
    ShowWindow(Notice.Handle, 4);
    Notice.Update();
  except
    { Not worth failing for }
    Log('No notice: ' + GetExceptionMessage());
  end;
end;

{ Update mode: ends the Shuttle being updated. Only for one that was opened in the seconds while setup was at work; the one
  that started the update quits by itself. Its settings are safe: they are written to a new file, which then takes the old
  one's place. Somebody wants to see Shuttle, so the new version doesn't open in the tray then, and the notice says where
  Shuttle has gone. }
procedure EndShuttle();
var
  Locator, Service, Procs, Proc: Variant;
  I: Integer;
  Path: String;
begin
  Log('Shuttle was opened in the meantime, ending it');
  BackToTray := False;
  if Notice = nil then
    ShowNotice(True);
  try
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('.', 'root\CIMV2');
    Procs := Service.ExecQuery('SELECT * FROM Win32_Process WHERE Name = ''{#MyAppExeName}''');
    for I := 0 to Procs.Count - 1 do
    begin
      try
        Proc := Procs.ItemIndex(I);
        Path := Proc.ExecutablePath;
        if CompareText(Copy(Path, 1, Length(ProgramFolder())), ProgramFolder()) = 0 then
          Proc.Terminate();
      except
        { Skip processes whose path cannot be read (e.g. another user's) }
      end;
    end;
  except
    Log('Could not end Shuttle: ' + GetExceptionMessage());
  end;
end;

{ Update mode: the new version lies ready, now Shuttle has to be out of the way for a moment.
  With /STAGE=1 it is still open and decides when: setup creates the file _update\ready, and Shuttle renames it to "go", or
  to "go-hidden" if it is in the tray, and quits. If this is not a good moment it deletes the file. (See
  superviseStagedInstall in app/lib/util/shareme_update/update_installer.dart.) If it was closed without an answer,
  nothing is in the way either, and the new version opens as /HIDDEN says.
  Returns False if it doesn't quit. }
function WaitForShuttleToQuit(): Boolean;
var
  I: Integer;
begin
  Result := True;
  if ShuttleStaysOpen() then
  begin
    SaveStringToFile(UpdateFolder() + 'ready', '', False);
    Log('The new version is ready, waiting for Shuttle to quit');
    I := 0;
    while FileExists(UpdateFolder() + 'ready') and IsTargetRunning() and (I < 1200) do
    begin
      Sleep(100);
      I := I + 1;
    end;
    if FileExists(UpdateFolder() + 'go-hidden') then
      BackToTray := True
    else if FileExists(UpdateFolder() + 'go') then
    begin
      BackToTray := False;
      ShowNotice(True);
    end
    else if IsTargetRunning() then
    begin
      Log('Shuttle did not quit for the update; leaving everything as it is');
      Result := False;
      Exit;
    end;
    WaitWhileTargetRuns(5);
  end;
  { Without /STAGE=1 it has quit long ago }
  if not WaitWhileTargetRuns(1) then
  begin
    EndShuttle();
    { If it is still there after this, the files can be swapped all the same; the new version then opens the next time }
    WaitWhileTargetRuns(3);
  end;
end;

{ The program's files in the order they are swapped. Shuttle.exe comes first and app.so last: app.so is Shuttle's own
  code and knows which build it belongs to. So if the power fails right in between, Shuttle sees at its next start that
  the two don't belong together and updates again (see app/lib/util/shareme_update/installed_version.dart). }
procedure ListProgramFiles(Files: TStringList);
begin
#define ListFor "code"
#emit ProgramLines()
  Files.Delete(Files.IndexOf('data\app.so'));
  Files.Add('data\app.so');
end;

{ Moves by renaming. A virus scanner can hold on to a file for a moment, so this is tried for 5 seconds. }
function MoveProgramFile(FromFolder, ToFolder, Name: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  ForceDirectories(ExtractFileDir(ToFolder + Name));
  for I := 1 to 50 do
  begin
    Result := RenameFile(FromFolder + Name, ToFolder + Name);
    if Result then
    begin
      if I > 1 then
        Log('Moved ' + Name + ' at try ' + IntToStr(I));
      Exit;
    end;
    Sleep(100);
  end;
  Log('Could not move ' + FromFolder + Name + ' to ' + ToFolder);
end;

{ Puts the new version in place: all of it or nothing. }
function SwapInNewVersion(): Boolean;
var
  Files: TStringList;
  Existed: array of Boolean;
  I, Swapped: Integer;
  NewFolder, OldFolder: String;
begin
  Result := False;
  NewFolder := UpdateFolder() + 'new\';
  OldFolder := UpdateFolder() + 'old\';
  Files := TStringList.Create();
  try
    ListProgramFiles(Files);
    for I := 0 to Files.Count - 1 do
      if not FileExists(NewFolder + Files[I]) then
      begin
        Log('Not complete, missing: ' + Files[I]);
        Exit;
      end;
    if not WaitForShuttleToQuit() then
      Exit;
    Log('Swapping');
    SetArrayLength(Existed, Files.Count);
    Swapped := 0;
    Result := True;
    while Result and (Swapped < Files.Count) do
    begin
      Existed[Swapped] := FileExists(ProgramFolder() + Files[Swapped]);
      if Existed[Swapped] then
        Result := MoveProgramFile(ProgramFolder(), OldFolder, Files[Swapped]);
      if Result then
      begin
        Result := MoveProgramFile(NewFolder, ProgramFolder(), Files[Swapped]);
        if Result then
          Swapped := Swapped + 1
        else if Existed[Swapped] then
          MoveProgramFile(OldFolder, ProgramFolder(), Files[Swapped]);
      end;
    end;
    if Result then
    begin
      Log('Swapped ' + IntToStr(Swapped) + ' files');
      { Opened in just this moment, it may have picked up files of both versions }
      if IsTargetRunning() then
      begin
        EndShuttle();
        WaitWhileTargetRuns(3);
      end;
    end
    else
    begin
      Log('Putting the old version back');
      for I := Swapped - 1 downto 0 do
      begin
        MoveProgramFile(ProgramFolder(), NewFolder, Files[I]);
        if Existed[I] then
          MoveProgramFile(OldFolder, ProgramFolder(), Files[I]);
      end;
    end;
  finally
    Files.Free();
  end;
end;

procedure InitializeWizard();
begin
  BackToTray := ExpandConstant('{param:HIDDEN|0}') = '1';
  if IsUpdate() and not ShuttleStaysOpen() and not BackToTray then
    ShowNotice(False);
end;

procedure CurInstallProgressChanged(CurProgress, MaxProgress: Integer);
begin
  if (NoticeBar <> nil) and (MaxProgress > 0) then
    NoticeBar.Width := Round(NoticeBarWidth * (CurProgress / MaxProgress));
end;

{ The notice stays until Shuttle's window is there, or for 15 seconds }
procedure CloseNotice();
var
  I: Integer;
  Shuttle: HWND;
begin
  if Notice = nil then
    Exit;
  for I := 1 to 190 do
  begin
    Shuttle := FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', '{#MyAppName}');
    if (Shuttle <> 0) and ((GetWindowLong(Shuttle, -16) and $10000000) <> 0) then
      Break;
    Sleep(80);
  end;
  NoticeBar := nil;
  Notice.Free();
  Notice := nil;
end;

function InitializeSetup(): Boolean;
begin
  if IsUpdate() then
    Result := ExpandConstant('{param:DIR|}') <> ''
  else
    Result := WaitUntilShuttleClosed();
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if not IsUpdate() then
    Exit;
  if CurStep = ssInstall then
  begin
    UpdateBegun := True;
    { Left over if an earlier update was cut off while unpacking }
    DelTree(UpdateFolder(), True, True, True);
    RegQueryStringValue(HKCU, UninstallKey, 'DisplayVersion', VersionBefore);
  end;
  if CurStep = ssPostInstall then
  begin
    UpdateInstalled := SwapInNewVersion();
    if not UpdateInstalled and (VersionBefore <> '') then
      RegWriteStringValue(HKCU, UninstallKey, 'DisplayVersion', VersionBefore);
  end;
end;

{ Tells a Shuttle that is still open that the update didn't work out }
function GetCustomSetupExitCode(): Integer;
begin
  if IsUpdate() and not UpdateInstalled then
    Result := 1
  else
    Result := 0;
end;

{ The end of every update, whether it worked out or not (disk full, a file that can't be moved, ...): open Shuttle,
  whichever version is in place now, unless it is still or already running, and clean up. }
procedure DeinitializeSetup();
var
  Params: String;
  ResultCode: Integer;
begin
  if not IsUpdate() or (ExpandConstant('{param:DIR|}') = '') then
    Exit;
  if not UpdateBegun and CheckForMutexes('{#SetupSetting("SetupMutex")}') then
  begin
    Log('Another setup is already updating Shuttle');
    Exit;
  end;
  if not IsTargetRunning() then
  begin
    { startHiddenFlag in app/lib/util/native/autostart_helper.dart }
    if BackToTray then
      Params := '--hidden';
    if Exec(ProgramFolder() + '{#MyAppExeName}', Params, ProgramFolder(), SW_SHOWNORMAL, ewNoWait, ResultCode) then
      Log('Opened Shuttle ' + Params)
    else
      Log('Could not open Shuttle: ' + SysErrorMessage(ResultCode));
  end;
  DelTree(UpdateFolder(), True, True, True);
  CloseNotice();
end;

function InitializeUninstall(): Boolean;
begin
  Result := WaitUntilShuttleClosed();
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  RunValue: String;
begin
  if CurUninstallStep = usUninstall then
  begin
    { Run entry written by the app's autostart setting (app/lib/util/native/autostart_helper.dart); only delete
      it if it points to this install location }
    if RegQueryStringValue(HKCU, RunKey, '{#MyAppName}', RunValue) then
      if Pos(Lowercase(ExpandConstant('{app}\{#MyAppExeName}')), Lowercase(RunValue)) > 0 then
        RegDeleteValue(HKCU, RunKey, '{#MyAppName}');
  end;

  if CurUninstallStep = usPostUninstall then
  begin
    { Default "No": after uninstalling and reinstalling, the device identity and pairings are still there.
      A silent uninstall also answers "No". }
    if SuppressibleMsgBox(CustomMessage('DeleteSettings'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
    begin
      DeleteFile(ExpandConstant('{app}\settings.json'));
      { Files next to the settings file: the previous version's backup settings.json.bak, a leftover .tmp that
        was never swapped in, and copies of corrupt files (.corrupt-<time>) }
      DelTree(ExpandConstant('{app}\settings.json.*'), False, True, False);
      DelTree(ExpandConstant('{userappdata}\{#MyAppName}'), True, True, True);
      RemoveDir(ExpandConstant('{app}'));
    end;
  end;
end;
