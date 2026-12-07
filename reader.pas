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
    lblFile, lblDetails: TInkLabel;
    DetailsTimer: TTimer;
    miMarkRead: TMenuItem;
    reDoc: TInkRichEdit;
    mnuReader: TMainMenu;
    mnuFile, mnuView: TMenuItem;
    miOpenFolder, miEditDoc, miSep1, miRegister, miUnregister, miFolderAdd, miFolderRemove, miSep2, miQuit: TMenuItem;
    miRefresh, miUp, miCollapse, miSep3, miFilter, miFind, miSep4, miZoomIn, miZoomOut, miZoomReset: TMenuItem;
    dlgFolder: TSelectDirectoryDialog;
    pmTree: TPopupMenu;
    miTreeShow, miTreeOpenFolder, miTreeEdit: TMenuItem;
    ilTree: TImageList;
    Eye, TreeEye: TFileEye;
    Bar: TInfoBar;
    Toast: TToast;
    ScanTimer, FilterTimer, TreeTimer: TTimer;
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
    procedure TreeContextPopup(Sender: TObject; MousePos: TPoint; var Handled: boolean);
    procedure TreeShowClick(Sender: TObject);
    procedure TreeOpenFolderClick(Sender: TObject);
    procedure TreeSelect(Sender: TObject);
    procedure TreeDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: boolean);
    procedure TreeDrawBadge(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; Stage: TCustomDrawStage; var PaintImages, DefaultDraw: boolean);
    procedure DetailsTimerTick(Sender: TObject);
    procedure MarkReadClick(Sender: TObject);
    procedure TreeEyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure TreeEyeFolderChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure TreeEyeSkipFolder(Sender: TObject; const Folder: string; var Skip: boolean);
    procedure TreeTimerTick(Sender: TObject);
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
    FQuietScan: boolean;   // the scan runs because watching lost track. The view stays as it is.
    FNew: TStringList;     // documents that came while the tree was shown, until read
    FChanged: TStringList; // documents whose text changed while the tree was shown, until read
    FCameFiles: TStringList; // documents created, deleted or renamed since the tree was last updated
    FGoneFolders: TStringList; // folders deleted or moved away since then
    FLostTrack: boolean;   // the watcher missed changes: look again
    FFirstCame, FLastCame: QWord;
    FFilling: boolean;     // selection changes of our own making
    FLaunched: TList;      // editor processes started from here
    FLaunchFile: string;
    FLaunchTime: QWord;
    procedure LoadTreeImages;
    procedure StopScan;
    procedure StartScan(Quiet: boolean = False);
    procedure WatchRoot;
    procedure NoteTreeChange;
    procedure ApplyTreeChanges;
    procedure UpdateDocs(List: TStrings);
    procedure FillTree(KeepView: boolean = False);
    function NodePath(Node: TTreeNode): string;
    function NodeAt(const Path: string): TTreeNode;
    procedure KeepOpenFolders;
    procedure ShowTitle;
    procedure ShowEmpty;
    procedure KeepLastDocument;
    procedure SelectFile(const FileName: string);
    function NodeFile(Node: TTreeNode): string;
    function IsUnread(const RelPath: string): boolean;
    procedure MarkChanged(const RelPath: string);
    { the panel under the tree: the picked document or folder }
    procedure ShowDetails;
    function FileNode(const FileName: string): TTreeNode;
    function FolderPath(Node: TTreeNode): string;
    function RelativeName(const FileName: string): string;
    function InsideRoot(const FileName: string): boolean;
    function ReadSetting(const Section, Key, Default: string): string;
    procedure WriteSetting(const Section, Key, Value: string);
  public
    { new and changed documents not read yet: at Prefix and below, or all }
    function UnreadBelow(const Prefix: string): integer;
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
    { True for a document that came while the tree was shown, not read yet }
    function IsNew(const RelPath: string): boolean;
    property Root: string read FRoot;
    property DocumentFile: string read FFile;
    property Docs: TStringList read FDocs;
  end;

var
  frmReader: TfrmReader;

implementation

{$R *.lfm}

uses
  IniFiles, LazFileUtils, URIParser, ShowInFolder, DocDetails, Math, DateUtils, InkDraw, InkTouch, MDSource, EditLock, SystemLinks,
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
  FNew := TStringList.Create;
  FNew.CaseSensitive := True;
  FNew.UseLocale := False;
  FNew.Sorted := True;
  FChanged := TStringList.Create;
  FChanged.CaseSensitive := True;
  FChanged.UseLocale := False;
  FChanged.Sorted := True;
  FChanged.Duplicates := dupIgnore;
  FCameFiles := TStringList.Create;
  FCameFiles.Sorted := True;
  FCameFiles.CaseSensitive := True;
  FGoneFolders := TStringList.Create;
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
  FGoneFolders.Free;
  FCameFiles.Free;
  FNew.Free;
  FChanged.Free;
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
    FNew.Clear;
    FChanged.Clear;
    tvDocs.Items.Clear;
  end;
  FRoot := ARoot;
  WatchRoot;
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

procedure TfrmReader.StartScan(Quiet: boolean);
begin
  StopScan;
  if FRoot = '' then Exit;
  FQuietScan := Quiet;
  if not Quiet then lblCount.Caption := 'Looking for documents...';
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
  if FQuietScan then
  begin
    UpdateDocs(FScan.Docs);
    FreeAndNil(FScan);
    Exit;
  end;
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

{ ------------------------------------------------------ watching the tree }

{ The whole tree is watched, so documents that come, go or move show up
  without F5. The changes are gathered and the tree updated once a burst
  is over. }
procedure TfrmReader.WatchRoot;
begin
  if (TreeEye.Path = FRoot) and TreeEye.Enabled then Exit;
  TreeEye.Enabled := False;
  FCameFiles.Clear;
  FGoneFolders.Clear;
  FLostTrack := False;
  TreeTimer.Enabled := False;
  TreeEye.Path := FRoot;
  TreeEye.Enabled := FRoot <> '';
end;

procedure TfrmReader.TreeEyeSkipFolder(Sender: TObject; const Folder: string; var Skip: boolean);
begin
  Skip := IsSkippedFolder(ExtractFileName(Folder)) or IsSystemFolder(Folder);
end;

{ a change to a file's contents leaves the tree as it is }
procedure TfrmReader.TreeEyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  if not IsDocFile(FileName) or not InsideRoot(FileName) then Exit;
  if Change = fcChanged then
  begin
    MarkChanged(RelativeName(FileName));
    Exit;
  end;
  FCameFiles.Add(RelativeName(FileName));
  NoteTreeChange;
end;

{ The documents in a folder that came are reported one by one. Those in a
  folder that went are not. fcChanged on the top means changes were lost. }
procedure TfrmReader.TreeEyeFolderChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  if Change = fcCreated then Exit;
  if (Change = fcChanged) or (FileName = FRoot) then FLostTrack := True
  else if InsideRoot(FileName) then
    FGoneFolders.Add(RelativeName(FileName));
  NoteTreeChange;
end;

procedure TfrmReader.NoteTreeChange;
begin
  FLastCame := GetTickCount64;
  if not TreeTimer.Enabled then
  begin
    FFirstCame := FLastCame;
    TreeTimer.Enabled := True;
  end;
end;

{ once the changes stop for a moment, and at least once a second while
  they go on }
procedure TfrmReader.TreeTimerTick(Sender: TObject);
var
  Tick: QWord;
begin
  if FScan <> nil then Exit;
  Tick := GetTickCount64;
  if (Tick - FLastCame < 300) and (Tick - FFirstCame < 1000) then Exit;
  TreeTimer.Enabled := False;
  ApplyTreeChanges;
end;

{ The documents as they are now: a file reported is checked on disk, so
  the order of the events does not matter. }
procedure TfrmReader.ApplyTreeChanges;
var
  List: TStringList;
  Folder, S: string;
  I: integer;
begin
  if FLostTrack then
  begin
    FLostTrack := False;
    FCameFiles.Clear;
    FGoneFolders.Clear;
    StartScan(True);
    Exit;
  end;
  List := TStringList.Create;
  try
    List.CaseSensitive := True;
    List.UseLocale := False;
    List.Sorted := True;
    List.Duplicates := dupIgnore;
    List.AddStrings(FDocs);
    for Folder in FGoneFolders do
      for I := List.Count - 1 downto 0 do
        if Pos(Folder + PathDelim, List[I]) = 1 then List.Delete(I);
    for S in FCameFiles do
      if FileExists(IncludeTrailingPathDelimiter(FRoot) + S) then
      begin
        // saved by writing a copy and renaming it over the old one
        if FDocs.IndexOf(S) >= 0 then MarkChanged(S);
        List.Add(S);
      end
      else
      begin
        I := List.IndexOf(S);
        if I >= 0 then List.Delete(I);
      end;
    FCameFiles.Clear;
    FGoneFolders.Clear;
    List.Sorted := False;
    SortDocs(List);
    UpdateDocs(List);
  finally
    List.Free;
  end;
end;

{ takes a new list of the documents, marks those that were not there before,
  and builds the tree again with the reader's view kept }
procedure TfrmReader.UpdateDocs(List: TStrings);
var
  Old: TStringList;
  I: integer;
begin
  if List.Equals(FDocs) then Exit;
  Old := TStringList.Create;
  try
    Old.CaseSensitive := True;
    Old.UseLocale := False;
    Old.Sorted := True;
    Old.AddStrings(FDocs);
    for I := 0 to List.Count - 1 do
      if Old.IndexOf(List[I]) < 0 then FNew.Add(List[I]);
  finally
    Old.Free;
  end;
  FDocs.Assign(List);
  for I := FNew.Count - 1 downto 0 do
    if FDocs.IndexOf(FNew[I]) < 0 then FNew.Delete(I);
  for I := FChanged.Count - 1 downto 0 do
    if FDocs.IndexOf(FChanged[I]) < 0 then FChanged.Delete(I);
  FillTree(True);
  ShowTitle;
  ShowDetails;
end;

function TfrmReader.IsNew(const RelPath: string): boolean;
begin
  Result := FNew.IndexOf(RelPath) >= 0;
end;

function TfrmReader.IsUnread(const RelPath: string): boolean;
begin
  Result := (FNew.IndexOf(RelPath) >= 0) or (FChanged.IndexOf(RelPath) >= 0);
end;

function TfrmReader.UnreadBelow(const Prefix: string): integer;

  function CountIn(List: TStringList; Other: TStringList): integer;
  var
    I: integer;
  begin
    Result := 0;
    I := 0;
    if Prefix <> '' then List.Find(Prefix, I);
    while (I < List.Count) and ((Prefix = '') or (Pos(Prefix, List[I]) = 1)) do
    begin
      // a document both new and changed counts once
      if (Other = nil) or (Other.IndexOf(List[I]) < 0) then Inc(Result);
      Inc(I);
    end;
  end;

begin
  Result := CountIn(FNew, nil) + CountIn(FChanged, FNew);
end;

procedure TfrmReader.MarkChanged(const RelPath: string);
begin
  if (FDocs.IndexOf(RelPath) < 0) or (FNew.IndexOf(RelPath) >= 0) then Exit;
  FChanged.Add(RelPath);
  tvDocs.Invalidate;
  ShowTitle;
  ShowDetails;
end;

{ a new or changed document is bold until it is read, and so are the
  folders above it }
procedure TfrmReader.TreeDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: boolean);
var
  Marked: boolean;
begin
  if (FNew.Count = 0) and (FChanged.Count = 0) then Exit;
  if Node.Data <> nil then Marked := IsUnread(FShown[PtrUInt(Node.Data) - 1])
  else
    Marked := UnreadBelow(FolderPath(Node) + PathDelim) > 0;
  if Marked then Sender.Canvas.Font.Style := Sender.Canvas.Font.Style + [fsBold];
end;

{ After the row is drawn: a folder shows how many documents below it are
  unread, as a mail program does, and a document says new or changed. }
procedure TfrmReader.TreeDrawBadge(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; Stage: TCustomDrawStage; var PaintImages, DefaultDraw: boolean);
var
  Badge, Rel: string;
  Count, W, H, X, Y: integer;
  Row: TRect;
  Fill: TColor;
  Saved: TFont;
begin
  if Stage <> cdPostPaint then Exit;
  if (FNew.Count = 0) and (FChanged.Count = 0) then Exit;
  if Node.Data = nil then
  begin
    Count := UnreadBelow(FolderPath(Node) + PathDelim);
    if Count = 0 then Exit;
    Badge := IntToStr(Count);
    Fill := $00B5772C; // blue
  end
  else
  begin
    Rel := FShown[PtrUInt(Node.Data) - 1];
    if FNew.IndexOf(Rel) >= 0 then
    begin
      Badge := 'new';
      Fill := $00609F2E; // green
    end
    else if FChanged.IndexOf(Rel) >= 0 then
    begin
      Badge := 'changed';
      Fill := $00227ED3; // orange
    end
    else
      Exit;
  end;
  Row := Node.DisplayRect(False);
  { the tree measures its rows with this canvas font, so it goes back }
  Saved := TFont.Create;
  try
    Saved.Assign(Sender.Canvas.Font);
    with Sender.Canvas do
    begin
      Font.Style := [fsBold];
      Font.Height := -Max(9, (Row.Bottom - Row.Top) * 3 div 5);
      W := TextWidth(Badge) + 12;
      H := TextHeight(Badge) + 2;
      X := Sender.ClientWidth - W - 6;
      Y := (Row.Top + Row.Bottom - H) div 2;
      Brush.Color := Fill;
      Pen.Color := Fill;
      RoundRect(X, Y, X + W, Y + H, H, H);
      Brush.Style := bsClear;
      Font.Color := clWhite;
      TextOut(X + 6, Y + 1, Badge);
      Brush.Style := bsSolid;
    end;
  finally
    Sender.Canvas.Font.Assign(Saved);
    Saved.Free;
  end;
end;

{ a node's place, to find it again in a rebuilt tree: a document by its
  path, a folder by its path and a delimiter }
function TfrmReader.NodePath(Node: TTreeNode): string;
begin
  if Node = nil then Result := ''
  else if Node.Data <> nil then
    Result := FShown[PtrUInt(Node.Data) - 1]
  else
    Result := FolderPath(Node) + PathDelim;
end;

function TfrmReader.NodeAt(const Path: string): TTreeNode;
begin
  Result := nil;
  if Path = '' then Exit;
  Result := tvDocs.Items.GetFirstNode;
  while (Result <> nil) and (NodePath(Result) <> Path) do
    Result := Result.GetNext;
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
procedure TfrmReader.FillTree(KeepView: boolean);
var
  Folders, Reopen: array of TTreeNode;
  Parts: TStringArray;
  I, Depth, K: integer;
  Folder, Node: TTreeNode;
  Path, Picked, AtTop: string;
begin
  { with KeepView the tree changed under the reader: the same node stays
    picked and the same one at the top, nothing opens by itself }
  Picked := NodePath(tvDocs.Selected);
  AtTop := NodePath(tvDocs.TopItem);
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
  if TreeEye.Rescanning then lblCount.Hint := 'New documents are looked for every few seconds.'
  else if TreeEye.Enabled then
    lblCount.Hint := 'New documents show up as they are made.'
  else
    lblCount.Hint := '';
  if not KeepView then SelectFile(FFile)
  else
  begin
    FFilling := True;
    try
      tvDocs.Selected := NodeAt(Picked);
      Node := NodeAt(AtTop);
      if Node <> nil then tvDocs.TopItem := Node;
    finally
      FFilling := False;
    end;
  end;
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
  ShowDetails;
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
  if UnreadBelow('') > 0 then Caption := Format('(%d) %s', [UnreadBelow(''), Caption]);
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
  if InsideRoot(FFile) and IsUnread(RelativeName(FFile)) then
  begin
    if IsNew(RelativeName(FFile)) then FNew.Delete(FNew.IndexOf(RelativeName(FFile)));
    if FChanged.IndexOf(RelativeName(FFile)) >= 0 then FChanged.Delete(FChanged.IndexOf(RelativeName(FFile)));
    tvDocs.Invalidate;
  end;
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

{ Right click: the row under the pointer is picked first, as file managers
  do. A document offers Show in Folder, a folder offers Open Folder. }
procedure TfrmReader.TreeContextPopup(Sender: TObject; MousePos: TPoint; var Handled: boolean);
var
  Node: TTreeNode;
begin
  if (MousePos.X >= 0) and (MousePos.Y >= 0) then
  begin
    Node := tvDocs.GetNodeAt(MousePos.X, MousePos.Y);
    if Node = nil then
    begin
      Handled := True;
      Exit;
    end;
    if Node <> tvDocs.Selected then tvDocs.Selected := Node;
  end;
  Node := tvDocs.Selected;
  if Node = nil then
  begin
    Handled := True;
    Exit;
  end;
  miTreeShow.Visible := Node.Data <> nil;
  miTreeOpenFolder.Visible := Node.Data = nil;
  miTreeEdit.Visible := (Node.Data <> nil) and btnEdit.Enabled;
end;

procedure TfrmReader.TreeShowClick(Sender: TObject);
var
  Problem: string;
begin
  Problem := ShowFileInFolder(NodeFile(tvDocs.Selected));
  if Problem <> '' then Toast.Show(Problem);
end;

procedure TfrmReader.TreeOpenFolderClick(Sender: TObject);
var
  Problem: string;
begin
  if (tvDocs.Selected = nil) or (tvDocs.Selected.Data <> nil) then Exit;
  Problem := OpenFolder(IncludeTrailingPathDelimiter(FRoot) + FolderPath(tvDocs.Selected));
  if Problem <> '' then Toast.Show(Problem);
end;

{ The panel under the tree. For a document: where it is, its size, lines
  and words, and when it was changed and made. For a folder: its documents
  and the newest change among them. The times stay fresh by the timer. }
procedure TfrmReader.ShowDetails;
const
  Gray = '<font color="#7F8C8D">';
var
  Node: TTreeNode;
  FileName, Rel, SizeLine, Prefix, Newest, Lines: string;
  Facts, Other: TFileFacts;
  LineCount, WordCount, I, Count: integer;
  NewestTime: TDateTime;
begin
  Node := tvDocs.Selected;
  if Node = nil then
  begin
    lblDetails.Caption := Gray + 'Pick a document to see its details.</font>';
    Exit;
  end;
  if Node.Data <> nil then
  begin
    FileName := NodeFile(Node);
    Rel := RelativeName(FileName);
    Facts := GetFileFacts(FileName);
    Lines := '<b>' + HTMLEscape(ExtractFileName(FileName)) + '</b>';
    if FNew.IndexOf(Rel) >= 0 then Lines := Lines + ' <font color="#2E9F60">new</font>'
    else if FChanged.IndexOf(Rel) >= 0 then Lines := Lines + ' <font color="#D37E22">changed</font>';
    if ExtractFileDir(Rel) <> '' then Lines := Lines + '<br>' + Gray + 'in</font> ' + HTMLEscape(ExtractFileDir(Rel));
    if not Facts.Found then
    begin
      lblDetails.Caption := Lines + '<br><font color="#C0392B">not on disk any more</font>';
      Exit;
    end;
    SizeLine := SizeText(Facts.Size);
    if Facts.Size <= 4 * 1024 * 1024 then
    begin
      try
        CountText(ReadMarkdownFile(FileName), LineCount, WordCount);
        SizeLine := SizeLine + Format(', %d lines, %d words', [LineCount, WordCount]);
      except
        // unreadable for now: the size alone
      end;
    end;
    Lines := Lines + '<br>' + SizeLine + '<br>' + Gray + 'Modified</font> ' + HowLongAgo(Facts.Modified, Now) + Gray + ', ' +
      FormatDateTime('d mmm yyyy hh:nn', Facts.Modified) + '</font>';
    if Facts.HasCreated then
      Lines := Lines + '<br>' + Gray + 'Created</font> ' + HowLongAgo(Facts.Created, Now) + Gray + ', ' + FormatDateTime('d mmm yyyy hh:nn', Facts.Created) + '</font>';
    lblDetails.Caption := Lines;
    Exit;
  end;
  Prefix := FolderPath(Node) + PathDelim;
  Count := 0;
  Newest := '';
  NewestTime := 0;
  for I := 0 to FDocs.Count - 1 do
  begin
    if Pos(Prefix, FDocs[I]) <> 1 then Continue;
    Inc(Count);
    // the newest change, looked for in folders of a sensible size
    if Count <= 500 then
    begin
      Other := GetFileFacts(IncludeTrailingPathDelimiter(FRoot) + FDocs[I]);
      if Other.Found and (Other.Modified > NewestTime) then
      begin
        NewestTime := Other.Modified;
        Newest := FDocs[I];
      end;
    end;
  end;
  Lines := '<b>' + HTMLEscape(Node.Text) + '</b><br>';
  if Count = 1 then Lines := Lines + '1 document'
  else
    Lines := Lines + Format('%d documents', [Count]);
  if UnreadBelow(Prefix) > 0 then Lines := Lines + Format(', <font color="#2C77B5">%d unread</font>', [UnreadBelow(Prefix)]);
  if Newest <> '' then
    Lines := Lines + '<br>' + Gray + 'Latest change</font> ' + HowLongAgo(NewestTime, Now) + '<br>' + Gray + HTMLEscape(Copy(Newest, Length(Prefix) + 1, MaxInt)) + '</font>';
  lblDetails.Caption := Lines;
end;

procedure TfrmReader.DetailsTimerTick(Sender: TObject);
begin
  if Visible and (WindowState <> wsMinimized) then ShowDetails;
end;

procedure TfrmReader.MarkReadClick(Sender: TObject);
begin
  FNew.Clear;
  FChanged.Clear;
  tvDocs.Invalidate;
  ShowTitle;
  ShowDetails;
end;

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
