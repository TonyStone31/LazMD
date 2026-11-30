unit ShowInFolder;

{ Opens the system's file manager at a folder, or at the folder holding a
  file with that file picked out. }

{$mode objfpc}{$H+}

interface

{ shows FileName in its folder, picked out where the file manager can.
  Returns '' or what went wrong. }
function ShowFileInFolder(const FileName: string): string;
{ opens Folder in the file manager. Returns '' or what went wrong. }
function OpenFolder(const Folder: string): string;

implementation

uses
  Classes, SysUtils, Process, LCLIntf, URIParser;

function OpenFolder(const Folder: string): string;
begin
  Result := '';
  if not DirectoryExists(Folder) then Exit('There is no folder ' + Folder + '.');
  if not OpenDocument(Folder) then Result := 'The file manager could not be started for ' + Folder + '.';
end;

{ starts a program and does not wait for it }
function Launch(const Exe: string; const Args: array of string): boolean;
var
  P: TProcess;
  A: string;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    for A in Args do P.Parameters.Add(A);
    P.Options := [poNoConsole];
    try
      P.Execute;
      Result := True;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

{$IF DEFINED(UNIX) AND NOT DEFINED(DARWIN)}
{ the freedesktop FileManager1 call that Nemo, Nautilus, Caja, Dolphin and
  Thunar answer: it opens the folder with the file picked out }
function ShowItems(const FileName: string): boolean;
var
  Output: string;
begin
  Result := RunCommand('dbus-send', ['--session', '--print-reply', '--dest=org.freedesktop.FileManager1', '--type=method_call',
    '/org/freedesktop/FileManager1', 'org.freedesktop.FileManager1.ShowItems', 'array:string:' + FilenameToURI(FileName), 'string:'],
    Output, [poNoConsole]);
end;
{$ENDIF}

function ShowFileInFolder(const FileName: string): string;
begin
  Result := '';
  if not FileExists(FileName) then Exit('There is no file ' + FileName + '.');
  {$IF DEFINED(MSWINDOWS)}
  if Launch('explorer.exe', ['/select,' + FileName]) then Exit;
  {$ELSEIF DEFINED(DARWIN)}
  if Launch('/usr/bin/open', ['-R', FileName]) then Exit;
  {$ELSE}
  if ShowItems(FileName) then Exit;
  {$ENDIF}
  // no way to pick it out: the folder alone
  Result := OpenFolder(ExtractFileDir(FileName));
end;

end.
