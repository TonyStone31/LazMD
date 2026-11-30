{ One editor window per document. An editor process runs a small IPC
  server named after the file it shows; the reader asks whether one is
  running and, if so, sends it a message to come forward instead of
  starting a second editor. On Unix the server is a named pipe, and a pipe
  left behind by a process that died is detected and removed by
  TSimpleIPCClient.ServerRunning.
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit EditLock;
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Forms, ExtCtrls, SimpleIPC;

type
  TCurrentFileFunc = function: string of object;

  { Lives in an editor process: keeps a server for the file the editor
    shows, following it through Open and Save As, and brings the form
    forward when a reader asks. }
  TEditorPresence = class(TComponent)
  private
    FForm: TForm;
    FCurrentFile: TCurrentFileFunc;
    FServer: TSimpleIPCServer;
    FKeyedFile: string;
    FTimer: TTimer;
    FOnRaise: TNotifyEvent;
    procedure Tick(Sender: TObject);
    procedure Message(Sender: TObject);
    procedure StopServer;
  public
    constructor Create(AForm: TForm; ACurrentFile: TCurrentFileFunc); reintroduce;
    destructor Destroy; override;
    { follows the editor's file and answers waiting messages; the timer
      calls it every 250 ms }
    procedure Poll;
    { the file the server is named after, '' when none }
    property KeyedFile: string read FKeyedFile;
    { replaces bringing the form forward, for the tests }
    property OnRaise: TNotifyEvent read FOnRaise write FOnRaise;
  end;

{ the server name for a document: the same for every process of this user }
function EditorServerID(const FileName: string): string;
{ True when an editor for FileName is running }
function EditorRunning(const FileName: string): boolean;
{ asks the editor for FileName to come forward; False when there is none }
function RaiseEditor(const FileName: string): boolean;

implementation

uses
  md5 {$IFDEF UNIX}, BaseUnix{$ENDIF};

const
  RaiseRequest = 'raise';

function EditorServerID(const FileName: string): string;
begin
  { the IPC unit keeps it in the temporary folder; on Unix the user's
    number keeps two users apart }
  Result := 'lazmd-edit-' + MD5Print(MD5String(ExpandFileName(FileName)));
  {$IFDEF UNIX}
  Result := Result + '-' + IntToStr(FpGetUID);
  {$ENDIF}
end;

function NewClient(const FileName: string): TSimpleIPCClient;
begin
  Result := TSimpleIPCClient.Create(nil);
  Result.ServerID := EditorServerID(FileName);
end;

function EditorRunning(const FileName: string): boolean;
var
  Client: TSimpleIPCClient;
begin
  Client := NewClient(FileName);
  try
    try
      Result := Client.ServerRunning;
    except
      { no server, or no pipe that can be opened }
      Result := False;
    end;
  finally
    Client.Free;
  end;
end;

function RaiseEditor(const FileName: string): boolean;
var
  Client: TSimpleIPCClient;
begin
  Result := False;
  Client := NewClient(FileName);
  try
    try
      if not Client.ServerRunning then Exit;
      Client.Active := True;
      Client.SendStringMessage(RaiseRequest);
      Result := True;
    except
      { the editor closed between the check and the message }
      Result := False;
    end;
  finally
    Client.Free;
  end;
end;

{ TEditorPresence }

constructor TEditorPresence.Create(AForm: TForm; ACurrentFile: TCurrentFileFunc);
begin
  inherited Create(AForm);
  FForm := AForm;
  FCurrentFile := ACurrentFile;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := @Tick;
  Poll;
end;

destructor TEditorPresence.Destroy;
begin
  StopServer;
  inherited Destroy;
end;

procedure TEditorPresence.StopServer;
begin
  if FServer <> nil then
  try
    FServer.Active := False;
  except
    { the pipe was removed already }
  end;
  FreeAndNil(FServer);
  FKeyedFile := '';
end;

procedure TEditorPresence.Tick(Sender: TObject);
begin
  Poll;
end;

procedure TEditorPresence.Poll;
var
  Current: string;
begin
  Current := FCurrentFile();
  if Current <> '' then Current := ExpandFileName(Current);
  if Current <> FKeyedFile then
  begin
    StopServer;
    { another editor already has this file: it keeps the name, and this
      one tries again on a later check }
    if (Current <> '') and not EditorRunning(Current) then
    begin
      FServer := TSimpleIPCServer.Create(Self);
      try
        FServer.ServerID := EditorServerID(Current);
        FServer.Global := True;
        FServer.OnMessage := @Message;
        FServer.StartServer;
        FKeyedFile := Current;
      except
        { the editor works on without it; a reader then opens a second one }
        FreeAndNil(FServer);
      end;
    end;
  end;
  if FServer <> nil then
  try
    while FServer.PeekMessage(0, True) do ;
  except
    StopServer;
  end;
end;

procedure TEditorPresence.Message(Sender: TObject);
begin
  if FServer.StringMessage <> RaiseRequest then Exit;
  if Assigned(FOnRaise) then
  begin
    FOnRaise(Self);
    Exit;
  end;
  if FForm.WindowState = wsMinimized then FForm.WindowState := wsNormal;
  Application.Restore;
  FForm.ShowOnTop;
end;

end.
