{ The reader: documents shown rendered and read-only, with the tree of a
  folder's documents on the left. Edit (F4) starts an editor process for
  the document shown, or brings forward the one already open for it.

  lazmd FILE    opens the reader at FILE's project, FILE selected.
  lazmd FOLDER  opens the reader with FOLDER as the top of the tree.

  SPDX-License-Identifier: 0BSD; see LICENSE.
}
unit Reader;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Buttons, ExtCtrls,
  StdCtrls, ComCtrls, LCLIntf, LCLType, IniPropStorage, Process,
  InkRichEdit, InkLabel, FileEye, InfoBar, Toast, DocsTree;

type

  { TfrmReader }

  TfrmReader = class(TForm)
    pnlTree, pnlTreeTop, pnlView, pnlViewTop: TPanel;
    splTree: TSplitter;
    btnUp, btnRescan, btnEdit: TSpeedButton;
    lblRoot, lblCount: TLabel;
    edFilter: TEdit;
    tvDocs: TTreeView;
    lblFile: TInkLabel;
    reDoc: TInkRichEdit;
    Eye: TFileEye;
    Bar: TInfoBar;
    Toast: TToast;
    ScanTimer, FilterTimer: TTimer;
    WindowStorage: TIniPropStorage;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure UpClick(Sender: TObject);
    procedure RescanClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure FilterKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FilterTimerTick(Sender: TObject);
    procedure ScanTimerTick(Sender: TObject);
    procedure TreeSelect(Sender: TObject);
    procedure PageLinkClick(Sender: TObject; const URL: string);
    procedure DocZoom(Sender: TObject);
    procedure EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure WindowRestored(Sender: TObject);
  private
    FRoot: string;         // the top of the tree
    FFile: string;         // the document shown, '' for none
    FGone: boolean;        // the shown file was deleted
    FDocs: TStringList;    // every document under FRoot, relative, sorted
    FShown: TStringList;   // those the filter lets through; a file node's Data is its index + 1
    FScan: TDocScan;
    FFilling: boolean;     // selection changes of our own making
    FLaunched: TList;      // editor processes started from here
    FLaunchFile: string;
    FLaunchTime: QWord;
    procedure StopScan;
    procedure StartScan;
    procedure FillTree;
    procedure ShowTitle;
    procedure SelectFile(const FileName: string);
    function NodeFile(Node: TTreeNode): string;
    function FileNode(const FileName: string): TTreeNode;
    function RelativeName(const FileName: string): string;
    function InsideRoot(const FileName: string): boolean;
    function SavedZoom: integer;
    procedure KeepZoom(Value: integer);
  public
    { a folder becomes the top; a file is shown, the tree at its project }
    procedure OpenPath(const Path: string);
    procedure SetRoot(const ARoot: string);
    { shows FileName; KeepPlace holds the scroll position for a reload }
    procedure ShowDocument(const FileName: string; KeepPlace: boolean = False);
    { starts an editor for the document shown, or brings its editor forward }
    procedure EditDocument;
    function Scanning: boolean;
    property Root: string read FRoot;
    property DocumentFile: string read FFile;
    property Docs: TStringList read FDocs;
  end;

var
  frmReader: TfrmReader;

implementation

{$R *.lfm}

uses
  IniFiles, LazFileUtils, URIParser, InkDraw, MDSource, EditLock;

const
  NoDocument = '*Pick a document on the left.*';

  { ------------------------------------------------------------------ startup }

procedure TfrmReader.FormCreate(Sender: TObject);
begin
  FDocs := TStringList.Create;
  FShown := TStringList.Create;
  FLaunched := TList.Create;
  WindowStorage.IniFileName := GetAppConfigFile(False, True);
  reDoc.Zoom := SavedZoom;
  Bar.Control := reDoc;
  btnUp.Enabled := False;
  btnEdit.Enabled := False;
  ShowTitle;
end;

procedure TfrmReader.FormDestroy(Sender: TObject);
var
  I: integer;
begin
  StopScan;
  { the editors keep running; only the process objects go }
  for I := 0 to FLaunched.Count - 1 do
    TProcess(FLaunched[I]).Free;
  FLaunched.Free;
  FShown.Free;
  FDocs.Free;
end;

{ Saved geometry wins over centering, as in the editor }
procedure TfrmReader.WindowRestored(Sender: TObject);
begin
  if WindowStorage.ReadInteger(Name + '_Width', 0) <= 0 then Exit;
  Position := poDesigned;
  if WindowState = wsMinimized then WindowState := wsNormal;
  MakeFullyVisible;
end;

function TfrmReader.SavedZoom: integer;
var
  Ini: TIniFile;
begin
  Result := 100;
  try
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Result := Ini.ReadInteger('Reader', 'Zoom', 100);
    finally
      Ini.Free;
    end;
  except
    { an unreadable settings file leaves the zoom at 100 }
  end;
end;

procedure TfrmReader.KeepZoom(Value: integer);
var
  Ini: TIniFile;
begin
  try
    ForceDirectories(ExtractFileDir(GetAppConfigFile(False, True)));
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Ini.WriteInteger('Reader', 'Zoom', Value);
    finally
      Ini.Free;
    end;
  except
    { a settings file that cannot be written only costs the convenience }
  end;
end;

procedure TfrmReader.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_F4) and (Shift = []) then EditDocument
  else if (Key = VK_F5) and (Shift = []) then StartScan
  else if (Key = VK_UP) and (Shift = [ssAlt]) then UpClick(nil)
  else if (Key = VK_L) and (Shift = [ssCtrl]) then edFilter.SetFocus
  else if (Key = VK_F) and (Shift = [ssCtrl]) then reDoc.ShowFindBar
  else
    Exit;
  Key := 0;
end;

procedure TfrmReader.FormDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) > 0 then OpenPath(FileNames[0]);
end;

{ --------------------------------------------------------------- the tree }

procedure TfrmReader.OpenPath(const Path: string);
var
  Full: string;
begin
  Full := ExpandFileName(Path);
  if DirectoryExists(Full) then
  begin
    FFile := '';
    reDoc.LoadMarkdown(NoDocument);
    Eye.Enabled := False;
    SetRoot(TreeRootFor(Full));
  end
  else if FileExists(Full) then
  begin
    ShowDocument(Full);
    SetRoot(TreeRootFor(Full));
  end
  else
    Bar.Show('Not found: ' + Full, mtError, [], 'open');
  ShowTitle;
end;

procedure TfrmReader.SetRoot(const ARoot: string);
begin
  FRoot := ARoot;
  lblRoot.Caption := ExtractFileName(ExcludeTrailingPathDelimiter(FRoot));
  if lblRoot.Caption = '' then lblRoot.Caption := FRoot;
  lblRoot.Hint := FRoot;
  btnUp.Enabled := ExtractFileDir(ExcludeTrailingPathDelimiter(FRoot)) <> FRoot;
  StartScan;
  ShowTitle;
end;

procedure TfrmReader.UpClick(Sender: TObject);
var
  Above: string;
begin
  if FRoot = '' then Exit;
  Above := ExtractFileDir(ExcludeTrailingPathDelimiter(FRoot));
  if (Above <> '') and (Above <> FRoot) then SetRoot(Above);
end;

procedure TfrmReader.RescanClick(Sender: TObject);
begin
  StartScan;
end;

procedure TfrmReader.StopScan;
begin
  ScanTimer.Enabled := False;
  if FScan = nil then Exit;
  FScan.Cancel;
  FScan.WaitFor;
  FreeAndNil(FScan);
end;

procedure TfrmReader.StartScan;
begin
  StopScan;
  if FRoot = '' then Exit;
  lblCount.Caption := 'Looking for documents...';
  FScan := TDocScan.Create(FRoot);
  ScanTimer.Enabled := True;
end;

function TfrmReader.Scanning: boolean;
begin
  Result := FScan <> nil;
end;

{ the thread is done when Finished; the timer collects its list }
procedure TfrmReader.ScanTimerTick(Sender: TObject);
var
  Readme: string;
  I: integer;
begin
  if (FScan = nil) or not FScan.Finished then Exit;
  ScanTimer.Enabled := False;
  FDocs.Assign(FScan.Docs);
  FreeAndNil(FScan);
  FillTree;
  { a folder opened on its own shows its README, when it has one }
  if FFile = '' then
    for I := 0 to FDocs.Count - 1 do
      if (Pos(PathDelim, FDocs[I]) = 0) and SameText(ChangeFileExt(FDocs[I], ''), 'readme') then
      begin
        Readme := IncludeTrailingPathDelimiter(FRoot) + FDocs[I];
        ShowDocument(Readme);
        SelectFile(Readme);
        Break;
      end;
end;

{ Builds the tree from the filtered list. The list is sorted with a
  folder's contents together, so a stack of the open folders is enough. }
procedure TfrmReader.FillTree;
var
  Folders: array of TTreeNode;
  Parts: TStringArray;
  I, Depth, K: integer;
  Folder: TTreeNode;
begin
  FilterDocs(FDocs, FShown, edFilter.Text);
  FFilling := True;
  tvDocs.Items.BeginUpdate;
  try
    tvDocs.Items.Clear;
    Folders := nil;
    for I := 0 to FShown.Count - 1 do
    begin
      Parts := FShown[I].Split(PathDelim);
      Depth := 0;
      while (Depth < Length(Folders)) and (Depth < High(Parts)) and (Folders[Depth].Text = Parts[Depth]) do
        Inc(Depth);
      SetLength(Folders, Depth);
      for K := Depth to High(Parts) - 1 do
      begin
        if K = 0 then Folder := nil
        else
          Folder := Folders[K - 1];
        SetLength(Folders, K + 1);
        Folders[K] := tvDocs.Items.AddChild(Folder, Parts[K]);
      end;
      if Length(Folders) = 0 then Folder := nil
      else
        Folder := Folders[High(Folders)];
      tvDocs.Items.AddChildObject(Folder, Parts[High(Parts)], Pointer(PtrInt(I + 1)));
    end;
    { while filtering every match is in sight; otherwise only the way to
      the document shown is open }
    if Trim(edFilter.Text) <> '' then tvDocs.FullExpand;
  finally
    tvDocs.Items.EndUpdate;
    FFilling := False;
  end;
  if Trim(edFilter.Text) <> '' then
    lblCount.Caption := Format('%d of %d documents', [FShown.Count, FDocs.Count])
  else if FDocs.Count = 1 then
    lblCount.Caption := '1 document'
  else
    lblCount.Caption := Format('%d documents', [FDocs.Count]);
  SelectFile(FFile);
end;

function TfrmReader.NodeFile(Node: TTreeNode): string;
begin
  if (Node = nil) or (Node.Data = nil) then Exit('');
  Result := IncludeTrailingPathDelimiter(FRoot) + FShown[PtrUInt(Node.Data) - 1];
end;

function TfrmReader.RelativeName(const FileName: string): string;
begin
  if InsideRoot(FileName) then Result := Copy(FileName, Length(IncludeTrailingPathDelimiter(FRoot)) + 1, MaxInt)
  else
    Result := FileName;
end;

function TfrmReader.InsideRoot(const FileName: string): boolean;
begin
  Result := (FRoot <> '') and (Pos(IncludeTrailingPathDelimiter(FRoot), FileName) = 1);
end;

function TfrmReader.FileNode(const FileName: string): TTreeNode;
var
  I: integer;
begin
  Result := nil;
  if not InsideRoot(FileName) then Exit;
  I := FShown.IndexOf(RelativeName(FileName));
  if I < 0 then Exit;
  Result := tvDocs.Items.GetFirstNode;
  while (Result <> nil) and (PtrUInt(Result.Data) <> PtrUInt(I + 1)) do
    Result := Result.GetNext;
end;

{ selects the file's node, its folders opened, without showing it again }
procedure TfrmReader.SelectFile(const FileName: string);
var
  Node: TTreeNode;
begin
  Node := FileNode(FileName);
  FFilling := True;
  try
    if Node = nil then tvDocs.Selected := nil
    else
    begin
      Node.MakeVisible;
      tvDocs.Selected := Node;
    end;
  finally
    FFilling := False;
  end;
end;

procedure TfrmReader.TreeSelect(Sender: TObject);
var
  FileName: string;
begin
  if FFilling then Exit;
  FileName := NodeFile(tvDocs.Selected);
  if (FileName <> '') and (FileName <> FFile) then ShowDocument(FileName);
end;

procedure TfrmReader.FilterChange(Sender: TObject);
begin
  { typing restarts the wait, so the tree is built once per pause }
  FilterTimer.Enabled := False;
  FilterTimer.Enabled := True;
end;

procedure TfrmReader.FilterTimerTick(Sender: TObject);
begin
  FilterTimer.Enabled := False;
  FillTree;
end;

procedure TfrmReader.FilterKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    edFilter.Text := '';
    Key := 0;
  end
  else if (Key in [VK_DOWN, VK_RETURN]) and (tvDocs.Items.Count > 0) then
  begin
    if FilterTimer.Enabled then FilterTimerTick(nil);
    tvDocs.SetFocus;
    if tvDocs.Selected = nil then tvDocs.Selected := tvDocs.Items.GetFirstNode;
    Key := 0;
  end;
end;

{ ---------------------------------------------------------- the document }

procedure TfrmReader.ShowTitle;
var
  Shown: string;
begin
  if FFile <> '' then Shown := ExtractFileName(FFile)
  else if FRoot <> '' then Shown := lblRoot.Caption
  else
    Shown := '';
  if Shown <> '' then Caption := Shown + ' - LazMD Reader'
  else
    Caption := 'LazMD Reader';
  if FFile = '' then lblFile.Caption := ' '
  else if FGone then
    lblFile.Caption := '<b>' + HTMLEscape(RelativeName(FFile)) + '</b> <font color="#C0392B">(deleted on disk)</font>'
  else
    lblFile.Caption := '<b>' + HTMLEscape(RelativeName(FFile)) + '</b>';
  btnEdit.Enabled := (FFile <> '') and not IsDiffFile(FFile);
end;

procedure TfrmReader.ShowDocument(const FileName: string; KeepPlace: boolean);
var
  Source: string;
  Y: integer;
begin
  try
    Source := ReadMarkdownFile(FileName);
  except
    on E: Exception do
    begin
      if not KeepPlace then Bar.Show('Could not open ' + FileName + ': ' + E.Message, mtError, [], 'open');
      Exit;
    end;
  end;
  if IsDiffFile(FileName) then Source := DiffAsMarkdown(Source)
  else
    Source := MarkdownContent(Source);
  Bar.Hide;
  Y := reDoc.ScrollY;
  reDoc.LoadMarkdown(Source, FilenameToURI(FileName));
  if KeepPlace then reDoc.ScrollTo(Y);
  FFile := FileName;
  FGone := False;
  Eye.Path := FFile;
  Eye.Enabled := True;
  ShowTitle;
end;

{ the editor saved, or another program changed the file: show the new text }
procedure TfrmReader.EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  if FFile = '' then Exit;
  if Change = fcDeleted then
  begin
    FGone := True;
    ShowTitle;
    Exit;
  end;
  ShowDocument(FFile, True);
end;

procedure TfrmReader.DocZoom(Sender: TObject);
begin
  if not Showing then Exit;
  KeepZoom(reDoc.Zoom);
  Toast.Show(Format('Zoom %d%%', [reDoc.Zoom]));
end;

procedure TfrmReader.PageLinkClick(Sender: TObject; const URL: string);
var
  Abs, FileName, Anchor: string;
  P: integer;
begin
  if Pos('#', URL) = 1 then
  begin
    reDoc.JumpToAnchor(Copy(URL, 2, MaxInt));
    Exit;
  end;
  if (FFile = '') or not ResolveRelativeURI(FilenameToURI(FFile), URL, Abs) then Abs := URL;
  if (Pos('http://', Abs) = 1) or (Pos('https://', Abs) = 1) or (Pos('mailto:', Abs) = 1) then
  begin
    OpenURL(Abs);
    Exit;
  end;
  Anchor := '';
  P := Pos('#', Abs);
  if P > 0 then
  begin
    Anchor := Copy(Abs, P + 1, MaxInt);
    Delete(Abs, P, MaxInt);
  end;
  FileName := '';
  if Pos('file://', Abs) = 1 then URIToFilename(Abs, FileName)
  else if FilenameIsAbsolute(Abs) then FileName := Abs;
  if (FileName <> '') and FileExists(FileName) and IsDocFile(FileName) then
  begin
    { a linked document is shown here, in the tree when it is under the top }
    if InsideRoot(FileName) then
    begin
      ShowDocument(FileName);
      SelectFile(FileName);
    end
    else
      OpenPath(FileName);
    if Anchor <> '' then reDoc.JumpToAnchor(Anchor);
  end
  else if FileName <> '' then
    OpenDocument(FileName)
  else
    OpenURL(Abs);
end;

{ ------------------------------------------------------------ the editor }

procedure TfrmReader.EditClick(Sender: TObject);
begin
  EditDocument;
end;

procedure TfrmReader.EditDocument;
var
  Editor: TProcess;
  I: integer;
begin
  if (FFile = '') or IsDiffFile(FFile) then Exit;
  if RaiseEditor(FFile) then
  begin
    Toast.Show(ExtractFileName(FFile) + ' is already open in an editor.');
    Exit;
  end;
  { editors that have closed are let go; asking Running collects them }
  for I := FLaunched.Count - 1 downto 0 do
    if not TProcess(FLaunched[I]).Running then
    begin
      TProcess(FLaunched[I]).Free;
      FLaunched.Delete(I);
    end;
  { a second press while the first editor is still starting }
  if (FLaunchFile = FFile) and (GetTickCount64 - FLaunchTime < 10000) and (FLaunched.Count > 0) and TProcess(FLaunched.Last).Running then
    Exit;
  Editor := TProcess.Create(nil);
  try
    Editor.Executable := Application.ExeName;
    Editor.Parameters.Add('--edit');
    Editor.Parameters.Add(FFile);
    Editor.Execute;
  except
    on E: Exception do
    begin
      Editor.Free;
      Bar.Show('Could not start the editor: ' + E.Message, mtError, [], 'edit');
      Exit;
    end;
  end;
  FLaunched.Add(Editor);
  FLaunchFile := FFile;
  FLaunchTime := GetTickCount64;
  Toast.Show('Opening ' + ExtractFileName(FFile) + ' in the editor.');
end;

end.
