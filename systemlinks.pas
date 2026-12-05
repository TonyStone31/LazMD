{ LazMD's ties to the desktop, shared by the reader and the editor: the .md
  file association and the file manager's "Open in LazMD" and "Open LazMD
  Here", all FileAss components on this data module.
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit SystemLinks;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileAssMan, FileAssMenu, FATypes;

type

  { TdmSystemLinks }

  TdmSystemLinks = class(TDataModule)
    FileAss: TFileAssMan;
    FolderMenu: TFileAssMenu;
    HereMenu: TFileAssMenu;
  private
    function Associate(Install: boolean): string;
    function FolderItems(Install: boolean): string;
  end;

{ Each returns a sentence for the user. }
function SetMarkdownAssociation(Install: boolean): string;
function SetFolderMenu(Install: boolean): string;
{ both at once, for --register and --unregister, one sentence a line }
function SetAllSystemLinks(Install: boolean): string;

implementation

{$R *.lfm}

uses
  {$IFDEF LINUX}Process, FAMenuLinux,{$ENDIF} FAFormats;

function TdmSystemLinks.Associate(Install: boolean): string;
var
  R: TFileAssResult;
  {$IFDEF LINUX}
  CmdOut: string;
  {$ENDIF}
begin
  FileAss.ExecutablePath := ExpandFileName(ParamStr(0));
  if Install then R := FileAss.RegisterAll
  else
    R := FileAss.UnregisterAll;
  if not R.Succeeded then Exit(R.Message);
  if not Install then Exit('The system file association for .md is removed.');
  Result := 'The system file association for .md is created. To make LazMD the default program, use Open With in your file manager.';
  {$IFDEF LINUX}
  { FileAss registers without changing the default program. This item asks
    for the default, so xdg-mime sets it. }
  if RunCommand('/usr/bin/xdg-mime', ['default', FileAss.ApplicationID + '.desktop', 'text/markdown'], CmdOut) then
    Result := 'The system file association for .md is created. LazMD is the default program.';
  {$ENDIF}
end;

function SetMarkdownAssociation(Install: boolean): string;
var
  Module: TdmSystemLinks;
begin
  Module := TdmSystemLinks.Create(nil);
  try
    Result := Module.Associate(Install);
  finally
    Module.Free;
  end;
end;

{ LazMD wrote its own file manager items before FileAss could. Those files
  are deleted when they carry LazMD's mark, or the new Nautilus script,
  which has the same name, would be refused. }
procedure RemoveOldFolderMenu;
{$IFDEF LINUX}
const
  Old: array[0..5] of string = ('nemo/actions/lazmd-open-folder.nemo_action', 'nemo/actions/lazmd-open-here.nemo_action',
    'file-manager/actions/lazmd-open-folder.desktop', 'file-manager/actions/lazmd-open-here.desktop',
    'nautilus/scripts/Open LazMD Here', 'kio/servicemenus/lazmd-open-here.desktop');
var
  Name, Path, Text: string;
begin
  for Name in Old do
  begin
    Path := FileAssMenuDataHome + '/' + Name;
    if not FileExists(Path) then Continue;
    try
      Text := FileAssReadFile(Path);
    except
      Continue;
    end;
    if (Pos('# Written by LazMD.', Text) > 0) or (Pos('# Put here by LazMD ', Text) > 0) then DeleteFile(Path);
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

{ "Open in LazMD" on a folder and "Open LazMD Here" inside one }
function TdmSystemLinks.FolderItems(Install: boolean): string;
var
  Menus: array[0..1] of TFileAssMenu;
  Menu: TFileAssMenu;
  R: TFileAssResult;
begin
  Result := '';
  RemoveOldFolderMenu;
  Menus[0] := FolderMenu;
  Menus[1] := HereMenu;
  for Menu in Menus do
  begin
    Menu.ExecutablePath := ExpandFileName(ParamStr(0));
    if Install then R := Menu.Install
    else
      R := Menu.Uninstall;
    { "There was nothing to remove" once, not twice }
    if Pos(R.Message, Result) = 0 then Result := Trim(Result + ' ' + R.Message);
  end;
end;

function SetFolderMenu(Install: boolean): string;
var
  Module: TdmSystemLinks;
begin
  Module := TdmSystemLinks.Create(nil);
  try
    Result := Module.FolderItems(Install);
  finally
    Module.Free;
  end;
end;

function SetAllSystemLinks(Install: boolean): string;
begin
  Result := SetMarkdownAssociation(Install) + LineEnding + SetFolderMenu(Install);
end;

initialization
  RegisterClass(TFileAssMan);
  RegisterClass(TFileAssMenu);

end.
