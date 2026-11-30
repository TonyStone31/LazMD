{ LazMD's ties to the desktop, shared by the reader and the editor: the .md
  file association (the FileAss component on this data module) and the
  file manager's "Open LazMD Here" (FolderMenu).
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit SystemLinks;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileAssMan, FATypes;

type

  { TdmSystemLinks }

  TdmSystemLinks = class(TDataModule)
    FileAss: TFileAssMan;
  private
    function Associate(Install: boolean): string;
  end;

{ Each returns a sentence for the user. }
function SetMarkdownAssociation(Install: boolean): string;
function SetFolderMenu(Install: boolean): string;
{ both at once, for --register and --unregister, one sentence a line }
function SetAllSystemLinks(Install: boolean): string;

implementation

{$R *.lfm}

uses
  {$IFDEF LINUX}Process,{$ENDIF} FolderMenu;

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

function SetFolderMenu(Install: boolean): string;
begin
  if Install then Result := InstallFolderMenu(ExpandFileName(ParamStr(0)))
  else
    Result := RemoveFolderMenu;
end;

function SetAllSystemLinks(Install: boolean): string;
begin
  Result := SetMarkdownAssociation(Install) + LineEnding + SetFolderMenu(Install);
end;

initialization
  RegisterClass(TFileAssMan);

end.
