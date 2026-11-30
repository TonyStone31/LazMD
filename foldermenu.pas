{ "Open LazMD Here" in the file manager's menu, on a folder and on the empty
  space inside one. Written for each file manager found: Nemo and Caja
  actions, a Nautilus script and a Dolphin service menu. Every file carries
  LazMDMarker, and removal deletes only files that have it. Thunar keeps
  its actions in one shared uca.xml, so it is left alone.
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit FolderMenu;
{$mode objfpc}{$H+}
interface

uses SysUtils, FAFormats;

type
  TFolderMenuHost = (fmhNemo, fmhCaja, fmhNautilus, fmhDolphin);
  TFolderMenuHosts = set of TFolderMenuHost;

const
  FolderMenuHere = 'Open LazMD Here';
  FolderMenuOpenIn = 'Open in LazMD';
  { the theme name FileAss installs LazMD's icon under (its ApplicationID) }
  FolderMenuIcon = 'io.github.tonystone31.lazmd';
  { the line that marks a file as LazMD's own }
  LazMDMarker = '# Written by LazMD. Removing the folder item from LazMD''s File menu deletes this file.';
  FolderMenuHostNames: array[TFolderMenuHost] of string = ('Nemo', 'Caja', 'Nautilus', 'Dolphin');

  NemoFolderAction = 'lazmd-open-folder.nemo_action';
  NemoBackgroundAction = 'lazmd-open-here.nemo_action';
  CajaFolderAction = 'lazmd-open-folder.desktop';
  CajaBackgroundAction = 'lazmd-open-here.desktop';
  NautilusScript = FolderMenuHere;
  DolphinServiceMenu = 'lazmd-open-here.desktop';

{ $XDG_DATA_HOME, else ~/.local/share }
function FolderMenuDataHome: string;
{ the files a host gets, as full paths under DataHome }
function FolderMenuFiles(Host: TFolderMenuHost; const DataHome: string): TStringArray;
{ the text of one of those files. Index follows FolderMenuFiles. }
function FolderMenuText(Host: TFolderMenuHost; Index: integer; const ExePath: string): string;
{ hosts whose program is on SearchPath or whose data folder exists }
function FolderMenuHostsFound(const DataHome, SearchPath: string): TFolderMenuHosts;
{ True when the file is there and carries LazMDMarker }
function IsLazMDFile(const Path: string): boolean;
{ Writes the files of each host in Hosts. Done gets the hosts written in
  full; the result is '' or the reasons the others failed. }
function InstallFolderMenuIn(const DataHome, ExePath: string; Hosts: TFolderMenuHosts; out Done: TFolderMenuHosts): string;
{ Deletes LazMD's own files for every host. Removed gets the hosts that had
  one; the result is '' or the reasons some stayed. }
function RemoveFolderMenuIn(const DataHome: string; out Removed: TFolderMenuHosts): string;
{ "Nemo", "Nemo and Dolphin", "Nemo, Caja and Dolphin" }
function HostList(Hosts: TFolderMenuHosts): string;

{ What the menu items and --register call: the result is a sentence for
  the user. Only Linux has these file managers, elsewhere they say so. }
function InstallFolderMenu(const ExePath: string): string;
function RemoveFolderMenu: string;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF} Classes;

const
  Tooltip = 'Show the Markdown files in this folder and below it';

function FolderMenuDataHome: string;
begin
  Result := GetEnvironmentVariable('XDG_DATA_HOME');
  if (Result = '') or (Result[1] <> '/') then
    Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.local/share';
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function FolderMenuFiles(Host: TFolderMenuHost; const DataHome: string): TStringArray;
var
  D: string;
begin
  D := IncludeTrailingPathDelimiter(DataHome);
  case Host of
    fmhNemo: Result := [D + 'nemo/actions/' + NemoFolderAction, D + 'nemo/actions/' + NemoBackgroundAction];
    fmhCaja: Result := [D + 'file-manager/actions/' + CajaFolderAction, D + 'file-manager/actions/' + CajaBackgroundAction];
    fmhNautilus: Result := [D + 'nautilus/scripts/' + NautilusScript];
    fmhDolphin: Result := [D + 'kio/servicemenus/' + DolphinServiceMenu];
  end;
end;

{ a value for a key file, with ; escaped for a list key }
function ListValue(const S: string): string;
begin
  Result := StringReplace(FileAssDesktopValue(S), ';', '\;', [rfReplaceAll]) + ';';
end;

{ Nemo reads the file with GKeyFile, puts each path in for %F or %P quoted
  by g_shell_quote, and splits Exec with g_shell_parse_argv. The program is
  quoted the way FileAss quotes it in LazMD's .desktop entry. }
function NemoText(const ExePath: string; Background: boolean): string;
const
  Selection: array[boolean] of string = ('s', 'none');
  Extensions: array[boolean] of string = ('dir;', 'any;');
  Token: array[boolean] of string = ('%F', '%P');
  Name: array[boolean] of string = (FolderMenuOpenIn, FolderMenuHere);
begin
  Result := '[Nemo Action]' + #10 + LazMDMarker + #10 + 'Name=' + Name[Background] + #10 + 'Comment=' + Tooltip + #10 + 'Exec=' +
    FileAssDesktopArgument(ExePath) + ' ' + Token[Background] + #10 + 'Icon-Name=' + FolderMenuIcon + #10 + 'Selection=' + Selection[Background] +
    #10 + 'Extensions=' + Extensions[Background] + #10 + 'UriScheme=file' + #10 +
    // hides the item when the program is no longer there
    'Dependencies=' + ListValue(ExePath) + #10;
end;

{ Caja actions follow the FileManager-Actions format. TargetLocation is the
  empty space of a folder, and there %f is that folder. }
function CajaText(const ExePath: string; Background: boolean): string;
const
  Name: array[boolean] of string = (FolderMenuOpenIn, FolderMenuHere);
  Context: array[boolean] of string = ('true', 'false');
  Location: array[boolean] of string = ('false', 'true');
  { one folder picked; the empty space has no selection to count }
  Count: array[boolean] of string = ('SelectionCount==1' + #10, '');
begin
  Result := '[Desktop Entry]' + #10 + LazMDMarker + #10 + 'Type=Action' + #10 + 'Name=' + Name[Background] + #10 + 'Tooltip=' + Tooltip +
    #10 + 'Icon=' + FolderMenuIcon + #10 + 'TargetContext=' + Context[Background] + #10 + 'TargetLocation=' + Location[Background] + #10 +
    'Profiles=lazmd;' + #10 + #10 + '[X-Action-Profile lazmd]' + #10 + 'Name=' + Name[Background] + #10 + 'MimeTypes=inode/directory;' +
    #10 + 'Schemes=file;' + #10 + Count[Background] + 'Exec=' + FileAssDesktopArgument(ExePath) + ' %f' + #10;
end;

{ single quotes for sh: a quote inside becomes '\'' }
function ShellQuote(const S: string): string;
begin
  Result := '''' + StringReplace(S, '''', '''\''''', [rfReplaceAll]) + '''';
end;

{ Nautilus lists the scripts folder under Scripts, on a selection and on
  the empty space. A selected folder is opened, else the current one, which
  is the script's working folder. }
function NautilusText(const ExePath: string): string;
begin
  Result := '#!/bin/sh' + #10 + LazMDMarker + #10 + 'first=$(printf ''%s\n'' "$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS" | head -n 1)' + #10 +
    'if [ -n "$first" ] && [ -d "$first" ]; then' + #10 + '  exec ' + ShellQuote(ExePath) + ' "$first"' + #10 + 'fi' + #10 + 'exec ' + ShellQuote(ExePath) + ' "$PWD"' + #10;
end;

{ Dolphin shows a service menu for inode/directory both on a folder and on
  the empty space, where %f is the folder shown. }
function DolphinText(const ExePath: string): string;
begin
  Result := '[Desktop Entry]' + #10 + LazMDMarker + #10 + 'Type=Service' + #10 + 'MimeType=inode/directory;' + #10 + 'Actions=openLazMD;' +
    #10 + 'X-KDE-Priority=TopLevel' + #10 + #10 + '[Desktop Action openLazMD]' + #10 + 'Name=' + FolderMenuOpenIn + #10 + 'Icon=' +
    FolderMenuIcon + #10 + 'Exec=' + FileAssDesktopArgument(ExePath) + ' %f' + #10;
end;

function FolderMenuText(Host: TFolderMenuHost; Index: integer; const ExePath: string): string;
begin
  case Host of
    fmhNemo: Result := NemoText(ExePath, Index = 1);
    fmhCaja: Result := CajaText(ExePath, Index = 1);
    fmhNautilus: Result := NautilusText(ExePath);
    fmhDolphin: Result := DolphinText(ExePath);
  end;
end;

function FolderMenuHostsFound(const DataHome, SearchPath: string): TFolderMenuHosts;
const
  Programs: array[TFolderMenuHost] of string = ('nemo', 'caja', 'nautilus', 'dolphin');
  Folders: array[TFolderMenuHost] of string = ('nemo', 'caja', 'nautilus', 'kio/servicemenus');
var
  Host: TFolderMenuHost;
begin
  Result := [];
  for Host in TFolderMenuHost do
    if (ExeSearch(Programs[Host], SearchPath) <> '') or DirectoryExists(IncludeTrailingPathDelimiter(DataHome) + Folders[Host]) then
      Include(Result, Host);
end;

function IsLazMDFile(const Path: string): boolean;
var
  Text: string;
begin
  Result := False;
  if not FileExists(Path) then Exit;
  try
    Text := FileAssReadFile(Path);
  except
    Exit;
  end;
  { the first build marked its Nemo actions with this line }
  Result := (Pos(LazMDMarker, Text) > 0) or (Pos('# Put here by LazMD ', Text) > 0);
end;

function InstallFolderMenuIn(const DataHome, ExePath: string; Hosts: TFolderMenuHosts; out Done: TFolderMenuHosts): string;
var
  Host: TFolderMenuHost;
  Files: TStringArray;
  I: integer;
begin
  Result := '';
  Done := [];
  for Host in Hosts do
  begin
    Files := FolderMenuFiles(Host, DataHome);
    try
      for I := 0 to High(Files) do
      begin
        { a file of the same name that someone else made stays }
        if FileExists(Files[I]) and not IsLazMDFile(Files[I]) then
          raise Exception.Create(Files[I] + ' is not LazMD''s');
        if not ForceDirectories(ExtractFileDir(Files[I])) then
          raise Exception.Create('cannot create ' + ExtractFileDir(Files[I]));
        FileAssWriteFile(Files[I], FolderMenuText(Host, I, ExePath));
        {$IFDEF UNIX}
        { a Nautilus script runs only with it, Dolphin reads a menu only with it }
        if Host in [fmhNautilus, fmhDolphin] then FpChmod(Files[I], &755);
        {$ENDIF}
      end;
      Include(Done, Host);
    except
      on E: Exception do
      begin
        if Result <> '' then Result := Result + ' ';
        Result := Result + FolderMenuHostNames[Host] + ': ' + E.Message + '.';
      end;
    end;
  end;
end;

function RemoveFolderMenuIn(const DataHome: string; out Removed: TFolderMenuHosts): string;
var
  Host: TFolderMenuHost;
  Path: string;
begin
  Result := '';
  Removed := [];
  for Host in TFolderMenuHost do
    for Path in FolderMenuFiles(Host, DataHome) do
      if IsLazMDFile(Path) then
      begin
        if DeleteFile(Path) then Include(Removed, Host)
        else
        begin
          if Result <> '' then Result := Result + ' ';
          Result := Result + 'Cannot remove ' + Path + '.';
        end;
      end;
end;

function HostList(Hosts: TFolderMenuHosts): string;
var
  Host: TFolderMenuHost;
  Names: TStringArray;
  I: integer;
begin
  Names := nil;
  for Host in Hosts do
    Names := Concat(Names, [FolderMenuHostNames[Host]]);
  Result := '';
  for I := 0 to High(Names) do
  begin
    if I = 0 then Result := Names[I]
    else if I = High(Names) then Result := Result + ' and ' + Names[I]
    else
      Result := Result + ', ' + Names[I];
  end;
end;

function InstallFolderMenu(const ExePath: string): string;
  {$IFDEF LINUX}
var
  Found, Done: TFolderMenuHosts;
  Failed: string;
  {$ENDIF}
begin
  {$IFDEF LINUX}
  Found := FolderMenuHostsFound(FolderMenuDataHome, GetEnvironmentVariable('PATH'));
  if Found = [] then
    Exit('No file manager found that LazMD can add "' + FolderMenuHere + '" to. It knows Nemo, Caja, Nautilus and Dolphin.');
  Failed := InstallFolderMenuIn(FolderMenuDataHome, ExePath, Found, Done);
  if Done <> [] then Result := '"' + FolderMenuHere + '" is added to ' + HostList(Done) + '.'
  else
    Result := '"' + FolderMenuHere + '" is not added.';
  if Failed <> '' then Result := Result + ' ' + Failed;
  {$ELSE}
  Result := 'The folder menu item is made for Linux file managers only.';
  {$ENDIF}
end;

function RemoveFolderMenu: string;
  {$IFDEF LINUX}
var
  Removed: TFolderMenuHosts;
  Failed: string;
  {$ENDIF}
begin
  {$IFDEF LINUX}
  Failed := RemoveFolderMenuIn(FolderMenuDataHome, Removed);
  if Removed <> [] then Result := '"' + FolderMenuHere + '" is removed from ' + HostList(Removed) + '.'
  else if Failed = '' then
    Result := 'There was no "' + FolderMenuHere + '" item to remove.'
  else
    Result := '';
  if Failed <> '' then Result := Trim(Result + ' ' + Failed);
  {$ELSE}
  Result := 'The folder menu item is made for Linux file managers only.';
  {$ENDIF}
end;

end.
