{ The reader: documents shown rendered and read-only, with the tree of a
  folder's documents on the left. Open in Editor (F4) starts an editor
  process for the document shown, or brings forward the one already open
  for it.

  lazmd FILE    opens the reader at FILE's project, FILE selected.
  lazmd FOLDER  opens the reader with FOLDER as the top of the tree, and
                shows the document last read there, else its README.

  SPDX-License-Identifier: 0BSD; see LICENSE.
}
unit Reader;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Buttons, ExtCtrls,
  StdCtrls, ComCtrls, Menus, LCLIntf, LCLType, IniPropStorage, Process,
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
    mnuReader: TMainMenu;
    mnuFile, mnuView: TMenuItem;
    miOpenFolder, miEditDoc, miSep1, miRegister, miUnregister, miFolderAdd, miFolderRemove, miSep2, miQuit: TMenuItem;
    miRefresh, miUp, miCollapse, miSep3, miFilter, miFind, miSep4, miZoomIn, miZoomOut, miZoomReset: TMenuItem;
    dlgFolder: TSelectDirectoryDialog;
    ilTree: TImageList;
    Eye: TFileEye;
    Bar: TInfoBar;
    Toast: TToast;
    ScanTimer, FilterTimer: TTimer;
    WindowStorage: TIniPropStorage;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure OpenFolderClick(Sender: TObject);
    procedure AssociationClick(Sender: TObject);
    procedure FolderMenuClick(Sender: TObject);
    procedure QuitClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure RescanClick(Sender: TObject);
    procedure CollapseClick(Sender: TObject);
    procedure FilterFocusClick(Sender: TObject);
    procedure FindClick(Sender: TObject);
    procedure ZoomClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure FilterKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FilterTimerTick(Sender: TObject);
    procedure ScanTimerTick(Sender: TObject);
    procedure TreeKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure TreeSelect(Sender: TObject);
    procedure PageLinkClick(Sender: TObject; const URL: string);
    procedure DocZoom(Sender: TObject);
    procedure EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
    procedure WindowRestored(Sender: TObject);
  private
    FRoot: string;         // the top of the tree
    FFile: string;         // the document shown, '' for none
    FGone: boolean;        // the shown file was deleted
    FDocs: TStringList;    // every document under FRoot, relative, sorted
    FShown: TStringList;   // those the filter lets through; a file node's Data is its index + 1
    FOpen: TStringList;    // the folders left open, relative, kept across refreshes
    FFiltered: boolean;    // the tree was last filled through a filter
    FScan: TDocScan;
    FFilling: boolean;     // selection changes of our own making
    FLaunched: TList;      // editor processes started from here
    FLaunchFile: string;
    FLaunchTime: QWord;
    procedure LoadTreeImages;
    procedure StopScan;
    procedure StartScan;
    procedure FillTree;
    procedure KeepOpenFolders;
    procedure ShowTitle;
    procedure ShowEmpty;
    procedure KeepLastDocument;
    procedure SelectFile(const FileName: string);
    function NodeFile(Node: TTreeNode): string;
    function FileNode(const FileName: string): TTreeNode;
    function FolderPath(Node: TTreeNode): string;
    function RelativeName(const FileName: string): string;
    function InsideRoot(const FileName: string): boolean;
    function ReadSetting(const Section, Key, Default: string): string;
    procedure WriteSetting(const Section, Key, Value: string);
  public
    { a folder becomes the top; a file is shown, the tree at its project }
    procedure OpenPath(const Path: string);
    procedure SetRoot(const ARoot: string);
    { shows FileName; KeepPlace holds the scroll position for a reload }
    procedure ShowDocument(const FileName: string; KeepPlace: boolean = False);
    { starts an editor for the document shown, or brings its editor forward }
    procedure EditDocument;
    { looks for documents again and reloads the one shown (F5) }
    procedure Refresh;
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
  IniFiles, LazFileUtils, URIParser, InkDraw, InkTouch, MDSource, EditLock, SystemLinks,
  EditBtn; // links the LCL's folder and page pictures the tree uses

const
  ImgFolder = 0;
  ImgDocument = 1;
  SettingsReader = 'Reader';
  { the document last read under each top folder, by the folder's path }
  SettingsLastDocs = 'ReaderDocuments';

  { ------------------------------------------------------------------ startup }

procedure TfrmReader.FormCreate(Sender: TObject);
begin
  FDocs := TStringList.Create;
  FShown := TStringList.Create;
  FOpen := TStringList.Create;
  FOpen.Sorted := True;
  FOpen.CaseSensitive := True;
  FLaunched := TList.Create;
  WindowStorage.IniFileName := GetAppConfigFile(False, True);
  reDoc.Zoom := StrToIntDef(ReadSetting(SettingsReader, 'Zoom', '100'), 100);
  Bar.Control := reDoc;
  LoadTreeImages;
  btnUp.Enabled := False;
  ShowTitle;
  ShowEmpty;
end;

procedure TfrmReader.FormDestroy(Sender: TObject);
var
  I: integer;
begin
  StopScan;
  KeepLastDocument;
  { the editors keep running; only the process objects go }
  for I := 0 to FLaunched.Count - 1 do
    TProcess(FLaunched[I]).Free;
  FLaunched.Free;
  FOpen.Free;
  FShown.Free;
  FDocs.Free;
end;

{ the folder and page pictures the LCL keeps for its file and folder edit
  buttons, at each size it has them }
procedure TfrmReader.LoadTreeImages;

  procedure Add(const Name: string);
  var
    Sizes: array[0..2] of TCustomBitmap;
    I: integer;
  begin
    for I := 0 to High(Sizes) do
      Sizes[I] := TPortableNetworkGraphic.Create;
    try
      try
        Sizes[0].LoadFromResourceName(HInstance, Name);
        Sizes[1].LoadFromResourceName(HInstance, Name + '_150');
        Sizes[2].LoadFromResourceName(HInstance, Name + '_200');
        ilTree.AddMultipleResolutions(Sizes);
      except
        { a tree without pictures still works }
      end;
    finally
      for I := 0 to High(Sizes) do
        Sizes[I].Free;
    end;
  end;

begin
  ilTree.Clear;
  ilTree.RegisterResolutions([16, 24, 32]);
  Add('btnseldir');
  Add('btnselfile');
  if ilTree.Count < 2 then tvDocs.Images := nil;
end;

{ Saved geometry wins over centering, as in the editor }
procedure TfrmReader.WindowRestored(Sender: TObject);
begin
  if WindowStorage.ReadInteger(Name + '_Width', 0) <= 0 then Exit;
  Position := poDesigned;
  if WindowState = wsMinimized then WindowState := wsNormal;
  MakeFullyVisible;
end;

function TfrmReader.ReadSetting(const Section, Key, Default: string): string;
var
  Ini: TIniFile;
begin
  Result := Default;
  try
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Result := Ini.ReadString(Section, Key, Default);
    finally
      Ini.Free;
    end;
  except
    { an unreadable settings file leaves the default }
  end;
end;

procedure TfrmReader.WriteSetting(const Section, Key, Value: string);
var
  Ini: TIniFile;
begin
  try
    ForceDirectories(ExtractFileDir(GetAppConfigFile(False, True)));
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Ini.WriteString(Section, Key, Value);
    finally
      Ini.Free;
    end;
  except
    { a settings file that cannot be written only costs the convenience }
  end;
end;

{ the top folder, and the document read in it, for the next time }
procedure TfrmReader.KeepLastDocument;
begin
  if FRoot = '' then Exit;
  WriteSetting(SettingsReader, 'LastFolder', FRoot);
  if (FFile <> '') and InsideRoot(FFile) then WriteSetting(SettingsLastDocs, FRoot, RelativeName(FFile));
end;

{ F6 and Escape move between the tree and the page. The rest are menu
  shortcuts. }
procedure TfrmReader.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_F6) and (Shift = []) then
  begin
    if tvDocs.Focused then reDoc.SetFocus
    else
      tvDocs.SetFocus;
  end
  else if (Key = VK_ESCAPE) and (Shift = []) and reDoc.Focused then
    tvDocs.SetFocus
  else
    Exit;
  Key := 0;
end;

procedure TfrmReader.FormDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) > 0 then OpenPath(FileNames[0]);
end;

{ ------------------------------------------------------------------- menu }

procedure TfrmReader.OpenFolderClick(Sender: TObject);
begin
  if FRoot <> '' then dlgFolder.InitialDir := FRoot
  else
    dlgFolder.InitialDir := ReadSetting(SettingsReader, 'LastFolder', '');
  if dlgFolder.Execute then OpenPath(dlgFolder.FileName);
end;

{ Tag 0 creates, Tag 1 removes }
procedure TfrmReader.AssociationClick(Sender: TObject);
begin
  Toast.Show(SetMarkdownAssociation(TMenuItem(Sender).Tag = 0));
end;

procedure TfrmReader.FolderMenuClick(Sender: TObject);
begin
  Toast.Show(SetFolderMenu(TMenuItem(Sender).Tag = 0));
end;

procedure TfrmReader.QuitClick(Sender: TObject);
begin
  Close;
end;

procedure TfrmReader.CollapseClick(Sender: TObject);
begin
  tvDocs.FullCollapse;
  FOpen.Clear;
  if tvDocs.Selected <> nil then tvDocs.Selected.MakeVisible;
end;

procedure TfrmReader.FilterFocusClick(Sender: TObject);
begin
  edFilter.SetFocus;
  edFilter.SelectAll;
end;

procedure TfrmReader.FindClick(Sender: TObject);
begin
  reDoc.ShowFindBar;
end;

{ Tag 1 zooms in, -1 out, 0 back to 100 }
procedure TfrmReader.ZoomClick(Sender: TObject);
begin
  if TMenuItem(Sender).Tag = 0 then reDoc.Zoom := 100
  else
    reDoc.Zoom := InkZoomStep(reDoc.Zoom, TMenuItem(Sender).Tag);
end;

{ --------------------------------------------------------------- the tree }

procedure TfrmReader.OpenPath(const Path: string);
var
  Full: string;
begin
  Full := ExpandFileName(Path);
  if DirectoryExists(Full) then
  begin
    KeepLastDocument;
    FFile := '';
    Eye.Enabled := False;
    SetRoot(TreeRootFor(Full));
    ShowEmpty;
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
  if ARoot <> FRoot then
  begin
    KeepLastDocument;
    { the open folders are named from the old top }
    FOpen.Clear;
    tvDocs.Items.Clear;
  end;
  FRoot := ARoot;
  lblRoot.Caption := ExtractFileName(ExcludeTrailingPathDelimiter(FRoot));
  if lblRoot.Caption = '' then lblRoot.Caption := FRoot;
  lblRoot.Hint := FRoot;
  btnUp.Enabled := ExtractFileDir(ExcludeTrailingPathDelimiter(FRoot)) <> FRoot;
  miUp.Enabled := btnUp.Enabled;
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
  Refresh;
end;

procedure TfrmReader.Refresh;
begin
  if (FFile <> '') and FileExists(FFile) then ShowDocument(FFile, True);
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

{ the thread is done when Finished. The timer shows its progress and
  collects its list. }
procedure TfrmReader.ScanTimerTick(Sender: TObject);
var
  Pick: string;
  I: integer;
begin
  if FScan = nil then Exit;
  if not FScan.Finished then
  begin
    if FScan.Found > 0 then lblCount.Caption := Format('Looking for documents... %d so far', [FScan.Found]);
    Exit;
  end;
  ScanTimer.Enabled := False;
  FDocs.Assign(FScan.Docs);
  FreeAndNil(FScan);
  FillTree;
  if FFile <> '' then Exit;
  { a folder opened on its own shows the document last read there, else
    its README }
  Pick := ReadSetting(SettingsLastDocs, FRoot, '');
  if (Pick <> '') and (FDocs.IndexOf(Pick) < 0) then Pick := '';
  if Pick = '' then
    for I := 0 to FDocs.Count - 1 do
      if (Pos(PathDelim, FDocs[I]) = 0) and SameText(ChangeFileExt(FDocs[I], ''), 'readme') then
      begin
        Pick := FDocs[I];
        Break;
      end;
  if Pick <> '' then
  begin
    ShowDocument(IncludeTrailingPathDelimiter(FRoot) + Pick);
    SelectFile(FFile);
  end
  else
    ShowEmpty;
end;

{ the folder's path from the top, as the scan names it }
function TfrmReader.FolderPath(Node: TTreeNode): string;
begin
  Result := Node.Text;
  Node := Node.Parent;
  while Node <> nil do
  begin
    Result := Node.Text + PathDelim + Result;
    Node := Node.Parent;
  end;
end;

{ notes which folders are open, unless a filter opened them all }
procedure TfrmReader.KeepOpenFolders;
var
  Node: TTreeNode;
begin
  if FFiltered then Exit;
  FOpen.Clear;
  Node := tvDocs.Items.GetFirstNode;
  while Node <> nil do
  begin
    if (Node.Data = nil) and Node.Expanded then FOpen.Add(FolderPath(Node));
    Node := Node.GetNext;
  end;
end;

{ Builds the tree from the filtered list. The list is sorted with a
  folder's contents together, so a stack of the open folders is enough. }
procedure TfrmReader.FillTree;
var
  Folders, Reopen: array of TTreeNode;
  Parts: TStringArray;
  I, Depth, K: integer;
  Folder, Node: TTreeNode;
  Path: string;
begin
  KeepOpenFolders;
  FilterDocs(FDocs, FShown, edFilter.Text);
  FFiltered := Trim(edFilter.Text) <> '';
  FFilling := True;
  tvDocs.Items.BeginUpdate;
  try
    tvDocs.Items.Clear;
    Folders := nil;
    Reopen := nil;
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
        Node := tvDocs.Items.AddChild(Folder, Parts[K]);
        Node.ImageIndex := ImgFolder;
        Node.SelectedIndex := ImgFolder;
        Folders[K] := Node;
        if not FFiltered and (FOpen.Count > 0) then
        begin
          Path := string.Join(PathDelim, Parts, 0, K + 1);
          if FOpen.IndexOf(Path) >= 0 then Reopen := Concat(Reopen, [Node]);
        end;
      end;
      if Length(Folders) = 0 then Folder := nil
      else
        Folder := Folders[High(Folders)];
      Node := tvDocs.Items.AddChildObject(Folder, Parts[High(Parts)], Pointer(PtrInt(I + 1)));
      Node.ImageIndex := ImgDocument;
      Node.SelectedIndex := ImgDocument;
    end;
    { while filtering every match is in sight. Otherwise the folders that
      were open stay open, and the way to the document shown }
    if FFiltered then tvDocs.FullExpand
    else
      for Node in Reopen do
        Node.Expanded := True;
  finally
    tvDocs.Items.EndUpdate;
    FFilling := False;
  end;
  if FFiltered and (FShown.Count = 0) then
    lblCount.Caption := Format('No match among %d documents', [FDocs.Count])
  else if FFiltered then
    lblCount.Caption := Format('%d of %d documents', [FShown.Count, FDocs.Count])
  else if FDocs.Count = 0 then
    lblCount.Caption := 'No documents'
  else if FDocs.Count = 1 then
    lblCount.Caption := '1 document'
  else
    lblCount.Caption := Format('%d documents', [FDocs.Count]);
  SelectFile(FFile);
  if FFile = '' then ShowEmpty;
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

{ Enter on a document moves to the page. On a folder it opens or closes it. }
procedure TfrmReader.TreeKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
var
  Node: TTreeNode;
begin
  Node := tvDocs.Selected;
  if (Key <> VK_RETURN) or (Shift <> []) or (Node = nil) then Exit;
  if Node.Data <> nil then
  begin
    if NodeFile(Node) <> FFile then ShowDocument(NodeFile(Node));
    reDoc.SetFocus;
  end
  else
    Node.Expanded := not Node.Expanded;
  Key := 0;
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
var
  Node: TTreeNode;
begin
  if Key = VK_ESCAPE then
  begin
    if edFilter.Text <> '' then edFilter.Text := ''
    else
      tvDocs.SetFocus;
    Key := 0;
  end
  else if (Key in [VK_DOWN, VK_RETURN]) and (tvDocs.Items.Count > 0) then
  begin
    if FilterTimer.Enabled then FilterTimerTick(nil);
    tvDocs.SetFocus;
    if tvDocs.Selected = nil then
    begin
      { the first match, not the folder above it }
      Node := tvDocs.Items.GetFirstNode;
      while (Node <> nil) and (Node.Data = nil) do Node := Node.GetNext;
      if Node = nil then Node := tvDocs.Items.GetFirstNode;
      tvDocs.Selected := Node;
    end;
    Key := 0;
  end;
end;

{ ---------------------------------------------------------- the document }

procedure TfrmReader.ShowTitle;
var
  Place: string;
begin
  { the file first, so a narrow task bar still shows it }
  if FFile <> '' then
  begin
    Place := ExtractFileDir(RelativeName(FFile));
    if not InsideRoot(FFile) then Place := ExtractFileDir(FFile)
    else if Place = '' then Place := lblRoot.Caption
    else
      Place := lblRoot.Caption + PathDelim + Place;
    Caption := ExtractFileName(FFile) + ' (' + Place + ') - LazMD Reader';
  end
  else if FRoot <> '' then
    Caption := lblRoot.Caption + ' - LazMD Reader'
  else
    Caption := 'LazMD Reader';
  if FFile = '' then lblFile.Caption := ' '
  else if FGone then
    lblFile.Caption := '<b>' + HTMLEscape(RelativeName(FFile)) + '</b> <font color="#C0392B">(deleted on disk)</font>'
  else
    lblFile.Caption := '<b>' + HTMLEscape(RelativeName(FFile)) + '</b>';
  btnEdit.Enabled := (FFile <> '') and not IsDiffFile(FFile);
  miEditDoc.Enabled := btnEdit.Enabled;
end;

{ the page when no document is shown: what the folder holds and how to
  find one }
procedure TfrmReader.ShowEmpty;
begin
  if FFile <> '' then Exit;
  reDoc.LoadMarkdown(EmptyPageMarkdown(lblRoot.Caption, FDocs.Count, (FRoot <> '') and Scanning));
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

{ The editor saved, or another program changed the file. The text stays
  put so the reader can finish where they are; the bar offers the new one. }
procedure TfrmReader.EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  if FFile = '' then Exit;
  if Change = fcDeleted then
  begin
    FGone := True;
    ShowTitle;
    Exit;
  end;
  if FGone then
  begin
    FGone := False;
    ShowTitle;
  end;
  Bar.ShowQuestion(ExtractFileName(FFile) + ' was changed on disk. Reload it when you are ready.', mtInformation,
    [mrYes, '&Reload', mrNo, '&Not now'], 'changed');
end;

procedure TfrmReader.BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
begin
  if (Key = 'changed') and (Answer = mrYes) and (FFile <> '') then ShowDocument(FFile, True);
end;

procedure TfrmReader.DocZoom(Sender: TObject);
begin
  if not Showing then Exit;
  WriteSetting(SettingsReader, 'Zoom', IntToStr(reDoc.Zoom));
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
  if FFile = '' then
  begin
    Toast.Show('Pick a document in the tree first.');
    Exit;
  end;
  if IsDiffFile(FFile) then Exit;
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
