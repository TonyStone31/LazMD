{ "Open in LazMD" in Nemo's menu, on a folder and on the empty space inside
  one: two action files in $XDG_DATA_HOME/nemo/actions. Other systems have
  no Nemo, so there the calls do nothing.
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit NemoAction;
{$mode objfpc}{$H+}
interface

uses SysUtils, FAFormats;

const
  NemoFolderAction = 'lazmd-open-folder.nemo_action';
  NemoBackgroundAction = 'lazmd-open-here.nemo_action';
  // the theme name FileAss installs LazMD's icon under (its ApplicationID)
  NemoActionIcon = 'io.github.tonystone31.lazmd';

function NemoActionsDirectory: string;
function NemoActionText(const ExePath: string; Background: boolean): string;
function InstallNemoActionsIn(const Directory, ExePath: string): string;
function RemoveNemoActionsIn(const Directory: string): string;
function NemoActionsInstalledIn(const Directory, ExePath: string): boolean;

{ Each returns '' when it worked, else the reason. }
function InstallNemoActions(const ExePath: string): string;
function RemoveNemoActions: string;
{ True when both files are there and start this ExePath. }
function NemoActionsInstalled(const ExePath: string): boolean;

implementation

function NemoActionsDirectory: string;
begin
  Result := GetEnvironmentVariable('XDG_DATA_HOME');
  if (Result = '') or (Result[1] <> '/') then
    Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.local/share';
  Result := IncludeTrailingPathDelimiter(Result) + 'nemo/actions';
end;

{ Nemo reads the file with GKeyFile, puts each path in for %F or %P quoted
  by g_shell_quote, and splits Exec with g_shell_parse_argv; the program is
  quoted the way FileAss quotes it in LazMD's .desktop entry. }
function NemoActionText(const ExePath: string; Background: boolean): string;
var
  Selection, Extensions, Token: string;
begin
  if Background then
  begin
    Selection := 'none';
    Extensions := 'any;';
    Token := '%P';
  end
  else
  begin
    Selection := 's';
    Extensions := 'dir;';
    Token := '%F';
  end;
  Result := '[Nemo Action]' + #10 + '# Put here by LazMD with its .md association, and removed with it.' + #10 + 'Name=Open in LazMD' +
    #10 + 'Comment=Show the Markdown files in this folder and below it' + #10 + 'Exec=' + FileAssDesktopArgument(ExePath) + ' ' + Token +
    #10 + 'Icon-Name=' + NemoActionIcon + #10 + 'Selection=' + Selection + #10 + 'Extensions=' + Extensions + #10 + 'UriScheme=file' + #10 +
    // hides the item when the program is no longer there
    'Dependencies=' + StringReplace(FileAssDesktopValue(ExePath), ';', '\;', [rfReplaceAll]) + ';' + #10;
end;

function InstallNemoActionsIn(const Directory, ExePath: string): string;
begin
  Result := '';
  try
    if not ForceDirectories(Directory) then
      Exit('Cannot create ' + Directory);
    FileAssWriteFile(IncludeTrailingPathDelimiter(Directory) + NemoFolderAction, NemoActionText(ExePath, False));
    FileAssWriteFile(IncludeTrailingPathDelimiter(Directory) + NemoBackgroundAction, NemoActionText(ExePath, True));
  except
    on E: Exception do Result := E.Message;
  end;
end;

function RemoveNemoActionsIn(const Directory: string): string;
var
  Name, Path: string;
begin
  Result := '';
  for Name in [NemoFolderAction, NemoBackgroundAction] do
  begin
    Path := IncludeTrailingPathDelimiter(Directory) + Name;
    if FileExists(Path) and not DeleteFile(Path) then
      Result := 'Cannot remove ' + Path;
  end;
end;

function NemoActionsInstalledIn(const Directory, ExePath: string): boolean;

  function Matches(const Name: string; Background: boolean): boolean;
  var
    Path: string;
  begin
    Path := IncludeTrailingPathDelimiter(Directory) + Name;
    Result := FileExists(Path) and (FileAssReadFile(Path) = NemoActionText(ExePath, Background));
  end;

begin
  try
    Result := Matches(NemoFolderAction, False) and Matches(NemoBackgroundAction, True);
  except
    Result := False;
  end;
end;

function InstallNemoActions(const ExePath: string): string;
begin
  {$IFDEF LINUX}
  Result := InstallNemoActionsIn(NemoActionsDirectory, ExePath);
  {$ELSE}
  Result := '';
  {$ENDIF}
end;

function RemoveNemoActions: string;
begin
  {$IFDEF LINUX}
  Result := RemoveNemoActionsIn(NemoActionsDirectory);
  {$ELSE}
  Result := '';
  {$ENDIF}
end;

function NemoActionsInstalled(const ExePath: string): boolean;
begin
  {$IFDEF LINUX}
  Result := NemoActionsInstalledIn(NemoActionsDirectory, ExePath);
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

end.
