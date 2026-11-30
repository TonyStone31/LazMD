{ LazMD - a small Markdown editor built on LazInk.

  Rendered - the page itself, edited in place (TInkRichEdit).
  Raw      - the Markdown source, lightly colored (TInkCodeMemo).
  Split    - both side by side, each following the other's edits.

  The source text is the document. An edit in Rendered rewrites only the
  blocks it touched, so opening, reading and saving a file never
  reformats a byte of it.

  lazmd --edit FILE   opens FILE here; lazmd FILE opens the reader.
  lazmd --register    registers .md with the desktop and exits.
  lazmd --unregister  removes that registration and exits.

  SPDX-License-Identifier: 0BSD; see LICENSE.
}
unit Main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Menus, Buttons,
  ExtCtrls, StdCtrls, LCLIntf, LCLType, LazUTF8, IniPropStorage,
  InkRichEdit, InkCodeMemo, InkLabel,
  FileAssMan, FATypes, FileEye, InfoBar, Toast;

type
  TLazMDMode = (lmEdit, lmRaw);

  TTablePickEvent = procedure(ACols, ARows: integer) of object;

  { The table-size picker: a little grid under the Table button. Moving
    the mouse stretches the blue area - and the grid itself grows as the
    pointer nears its edge - and the click on the bottom-right cell is
    the size. Borderless, closes on Escape or on losing focus. }
  TfrmTablePick = class(TForm)
  private
    FCols, FRows: integer;    // the hovered size, 0 before the mouse arrives
    FGridC, FGridR: integer;  // how many cells are shown
    FOnPick: TTablePickEvent;
    procedure FitToGrid;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: integer); override;
    procedure KeyDown(var Key: word; Shift: TShiftState); override;
    procedure Deactivate; override;
    procedure DoClose(var CloseAction: TCloseAction); override;
  public
    constructor CreateNew(AOwner: TComponent; Num: integer = 0); override;
    procedure SetHover(ACols, ARows: integer);
    procedure PickNow;
    property OnPick: TTablePickEvent read FOnPick write FOnPick;
  end;

  { TfrmMain }

  TfrmMain = class(TForm)
    mnuMain: TMainMenu;
    mnuFile: TMenuItem;
    miNew, miOpen, miSave, miSaveAs, miSep1, miRegister, miUnregister, miSep2, miQuit: TMenuItem;
    mnuMode, mnuEdit: TMenuItem;
    miUndo, miRedo, miCut, miCopy, miPaste, miSelectAll, miFind: TMenuItem;
    miBold, miItalic, miStrike, miInlineCode, miLink, miImage: TMenuItem;
    miModeEdit, miModeRaw, miSplit: TMenuItem;
    miZoomSep, miZoomIn, miZoomOut, miZoomReset: TMenuItem;

    pnlTools, pnlDocument: TPanel;
    splSource: TSplitter;
    btnUndo, btnRedo, btnBold, btnItalic, btnStrike, btnInlineCode, btnLink, btnImage: TSpeedButton;
    btnKindH1, btnKindH2, btnKindBullet, btnKindNumber, btnKindQuote, btnKindCode, btnTable: TSpeedButton;
    lblFile: TInkLabel;

    reDoc: TInkRichEdit;
    memRaw: TInkCodeMemo;

    dlgOpen: TOpenDialog;
    dlgSave: TSaveDialog;
    FileAss: TFileAssMan;
    Eye: TFileEye;
    Bar: TInfoBar;
    Toast: TToast;
    WindowStorage: TIniPropStorage;

    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure FileNewClick(Sender: TObject);
    procedure FileOpenClick(Sender: TObject);
    procedure FileSaveClick(Sender: TObject);
    procedure FileSaveAsClick(Sender: TObject);
    procedure FileQuitClick(Sender: TObject);
    procedure RegisterClick(Sender: TObject);
    procedure UnregisterClick(Sender: TObject);
    procedure ModeClick(Sender: TObject);
    procedure ToolsResize(Sender: TObject);
    procedure SplitClick(Sender: TObject);
    procedure SourceMoved(Sender: TObject);
    procedure DocumentResize(Sender: TObject);
    procedure WindowRestored(Sender: TObject);
    procedure WindowSaved(Sender: TObject);
    procedure ZoomClick(Sender: TObject);
    procedure DocZoom(Sender: TObject);
    procedure EditorEnter(Sender: TObject);
    procedure EditAction(Sender: TObject);
    procedure ImageClick(Sender: TObject);
    procedure PageLinkClick(Sender: TObject; const URL: string);
    procedure RawChanged(Sender: TObject);
    procedure DocChanged(Sender: TObject);
    procedure DocSelectionChange(Sender: TObject);
    procedure DocGoToSource(Sender: TObject);
    procedure btnKindClick(Sender: TObject);
    procedure btnTableClick(Sender: TObject);
    procedure MdCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
    procedure EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
  private
    FSource: string;     // exact bytes; the raw memo normalizes line endings
    FFile: string;
    FMode: TLazMDMode;
    FSplit: boolean;
    FSourceShare: double; // the source pane's share of the width, 0.1 to 0.9
    FToolsLayout: boolean;
    FImageRelative, FImageCopy: boolean;
    FImageFolder: string;
    FDirty: boolean;      // the document differs from the file on disk
    FGone: boolean;       // the file was deleted under us
    FSyncing: boolean;    // a change of our own making, not the user's
    FEditFresh: boolean;  // reDoc holds the current source
    { the raw view's colors: whole lines classified once per change,
      the per-character event only reads the map }
    FMdColor: array of TColor;
    FMdStyle: array of TFontStyles;
    procedure SetMode(AMode: TLazMDMode);
    procedure Freshen;
    procedure FreshenEditor;
    procedure ReloadFile;
    procedure TableSizePicked(ACols, ARows: integer);
    procedure PullFromEditor;
    procedure MdRecolor;
    procedure ShowTitle;
    procedure UpdateKindButtons;
    function BaseURI: string;
    function DisplayName: string;
    function Content: TControl;
    function ConfirmClose: boolean;
    function SaveFile: boolean;
    function SaveFileAs: boolean;
    { the last folder browsed to, per kind ('Documents', 'Pictures'), kept
      in LazMD's settings file; '' when none or it is gone }
    function LastFolder(const Kind: string): string;
    procedure KeepFolder(const Kind, FileName: string);
    { the view - zoom, mode, side by side, the source pane's width - kept
      in the settings file's [View] }
    function SavedView(const Key: string; Default: integer): integer;
    procedure KeepView(const Key: string; Value: integer);
    procedure FitSource;
  public
    procedure LoadFile(const AFileName: string);
    { the file being edited, '' for a new document }
    function DocumentFile: string;
    { used by the --register / --unregister command line too }
    function RegisterWithSystem(AInstall: boolean): string;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}

uses
  Math, IniFiles, LazFileUtils, URIParser, Process, InkDraw, InkMarkdown, InkTouch, MDSource, ImageInsert, NemoAction;

  { ------------------------------------------------------------------ startup }

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FMode := lmEdit;
  FFile := '';
  FEditFresh := True;
  FImageRelative := True;
  FImageFolder := 'assets';
  { the window where it was left; WindowRestored runs after this }
  WindowStorage.IniFileName := GetAppConfigFile(False, True);
  { the view it was left in }
  FSplit := SavedView('Split', 0) = 1;
  FSourceShare := EnsureRange(SavedView('SourceWidth', 50), 10, 90) / 100;
  FitSource;
  SetMode(TLazMDMode(EnsureRange(SavedView('Mode', 0), Ord(Low(TLazMDMode)), Ord(High(TLazMDMode)))));
  ToolsResize(nil);
  reDoc.Zoom := SavedView('Zoom', 100);
  ShowTitle;
end;

procedure TfrmMain.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  CanClose := ConfirmClose;
end;

procedure TfrmMain.FormDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) = 0 then Exit;
  if ConfirmClose then LoadFile(FileNames[0]);
end;

{ ----------------------------------------------------------------- document }

function TfrmMain.DisplayName: string;
begin
  if FFile = '' then Result := 'untitled'
  else
    Result := ExtractFileName(FFile);
end;

{ the visible view; the bar is pinned to it }
function TfrmMain.Content: TControl;
begin
  if FMode = lmRaw then Result := memRaw
  else
    Result := reDoc;
end;

function TfrmMain.BaseURI: string;
begin
  { relative images and links are found beside the file }
  if FFile <> '' then Result := FilenameToURI(FFile)
  else
    Result := '';
end;

procedure TfrmMain.ShowTitle;
var
  Note: string;
begin
  if FGone then Note := 'deleted on disk'
  else if FDirty then Note := 'changed'
  else
    Note := '';
  if Note <> '' then
  begin
    Caption := DisplayName + ' (' + Note + ') - LazMD';
    lblFile.Caption := '<b>' + HTMLEscape(DisplayName) + '</b> <font color="#C0392B">(' + Note + ')</font>';
  end
  else
  begin
    Caption := DisplayName + ' - LazMD';
    lblFile.Caption := '<b>' + HTMLEscape(DisplayName) + '</b>';
  end;
end;

function TfrmMain.DocumentFile: string;
begin
  Result := FFile;
end;

procedure TfrmMain.LoadFile(const AFileName: string);
begin
  FSyncing := True;
  try
    try
      FSource := ReadMarkdownFile(AFileName);
      memRaw.Text := MarkdownEditorText(FSource);
    except
      on E: Exception do
      begin
        Bar.Show('Could not open ' + AFileName + ': ' + E.Message, mtError, [], 'open');
        Exit;
      end;
    end;
  finally
    FSyncing := False;
  end;
  Bar.Hide;
  FFile := AFileName;
  FDirty := False;
  FGone := False;
  FEditFresh := False;
  reDoc.Modified := False;
  MdRecolor;
  { a file opens in the view that was chosen }
  SetMode(FMode);
  ShowTitle;
  Eye.Path := FFile;
  Eye.Enabled := True;
end;

{ Another program changed the file and there are no edits here to lose:
  take theirs, staying in the same mode. }
procedure TfrmMain.ReloadFile;
begin
  FSyncing := True;
  try
    try
      FSource := ReadMarkdownFile(FFile);
      memRaw.Text := MarkdownEditorText(FSource);
    except
      // still being written; the next change brings the rest
      Exit;
    end;
  finally
    FSyncing := False;
  end;
  Bar.Hide;
  FDirty := False;
  FGone := False;
  FEditFresh := False;
  reDoc.Modified := False;
  MdRecolor;
  Freshen;
  ShowTitle;
end;

function TfrmMain.SaveFile: boolean;
begin
  PullFromEditor;
  if FFile = '' then Exit(SaveFileAs);
  try
    WriteMarkdownFile(FFile, FSource);
  except
    on E: Exception do
    begin
      MessageDlg('LazMD', 'Could not save ' + FFile + LineEnding + E.Message, mtError, [mbOK], 0);
      Exit(False);
    end;
  end;
  // after Save As, watch the new name; our own save is not an outside change
  Eye.Path := FFile;
  Eye.Enabled := True;
  Eye.MarkOwnWrite(FFile);
  // a save answers whatever the bar was asking
  Bar.Hide;
  FDirty := False;
  FGone := False;
  ShowTitle;
  Toast.Show('Saved.');
  Result := True;
end;

function TfrmMain.LastFolder(const Kind: string): string;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(GetAppConfigFile(False, True));
  try
    Result := Ini.ReadString('Folders', Kind, '');
  finally
    Ini.Free
  end;
  if (Result <> '') and not DirectoryExists(Result) then Result := '';
end;

procedure TfrmMain.KeepFolder(const Kind, FileName: string);
var
  Ini: TIniFile;
begin
  if FileName = '' then Exit;
  try
    ForceDirectories(ExtractFileDir(GetAppConfigFile(False, True)));
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Ini.WriteString('Folders', Kind, ExtractFileDir(ExpandFileName(FileName)));
    finally
      Ini.Free
    end;
  except
    { a settings file that cannot be written only costs the convenience }
  end;
end;

function TfrmMain.SavedView(const Key: string; Default: integer): integer;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(GetAppConfigFile(False, True));
  try
    Result := Ini.ReadInteger('View', Key, Default);
  finally
    Ini.Free
  end;
end;

procedure TfrmMain.KeepView(const Key: string; Value: integer);
var
  Ini: TIniFile;
begin
  try
    ForceDirectories(ExtractFileDir(GetAppConfigFile(False, True)));
    Ini := TIniFile.Create(GetAppConfigFile(False, True));
    try
      Ini.WriteInteger('View', Key, Value);
    finally
      Ini.Free
    end;
  except
    { a settings file that cannot be written only costs the convenience }
  end;
end;

function TfrmMain.SaveFileAs: boolean;
var
  OldFile: string;
begin
  if FFile <> '' then dlgSave.FileName := FFile
  else
  begin
    dlgSave.FileName := 'untitled.md';
    dlgSave.InitialDir := LastFolder('Documents');
  end;
  if not dlgSave.Execute then Exit(False);
  KeepFolder('Documents', dlgSave.FileName);
  OldFile := FFile;
  FFile := dlgSave.FileName;
  Result := SaveFile;
  if not Result then FFile := OldFile
  else
    reDoc.ImageBaseURI := BaseURI;
  ShowTitle;
end;

function TfrmMain.ConfirmClose: boolean;
var
  Question: string;
begin
  PullFromEditor;
  if not FDirty and not FGone then Exit(True);
  if FDirty then Question := 'Save changes to ' + DisplayName + '?'
  else
    Question := DisplayName + ' was deleted on disk. Save it again?';
  case MessageDlg('LazMD', Question, mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: Result := SaveFile;
    mrNo: Result := True;
    else
      Result := False;
  end;
end;

{ -------------------------------------------------------------------- modes }

{ What leaving the WYSIWYG editor means: its edits become the source.
  Safe to call any time - it only acts when the editor is current and
  actually touched. }
procedure TfrmMain.PullFromEditor;
begin
  if (FMode <> lmEdit) or not reDoc.Modified then Exit;
  FSyncing := True;
  try
    if Copy(FSource, 1, 3) = #$EF#$BB#$BF then
      FSource := #$EF#$BB#$BF + reDoc.AsMarkdown
    else
      FSource := reDoc.AsMarkdown;
    memRaw.Text := MarkdownEditorText(FSource);
  finally
    FSyncing := False;
  end;
  reDoc.Modified := False;
  MdRecolor;
  FDirty := True;
  FEditFresh := True;
  ShowTitle;
end;

procedure TfrmMain.FreshenEditor;
var
  Start, Count, Y: integer;
begin
  if FEditFresh then Exit;
  Start := reDoc.SelStart;
  Count := reDoc.SelLength;
  Y := reDoc.ScrollY;
  FSyncing := True;
  try
    reDoc.LoadMarkdown(MarkdownContent(FSource), BaseURI);
    reDoc.SelStart := Start;
    reDoc.SelLength := Count;
    reDoc.ScrollTo(Y);
  finally
    FSyncing := False;
  end;
  reDoc.Modified := False;
  FEditFresh := True;
end;

procedure TfrmMain.Freshen;
begin
  if (FMode = lmEdit) or FSplit then FreshenEditor;
end;

procedure TfrmMain.SetMode(AMode: TLazMDMode);
begin
  PullFromEditor;
  FMode := AMode;
  Freshen;
  pnlDocument.DisableAlign;
  try
    reDoc.Visible := FSplit or (AMode = lmEdit);
    memRaw.Visible := FSplit or (AMode = lmRaw);
    splSource.Visible := FSplit;
    if FSplit then
    begin
      memRaw.Align := alRight;
      memRaw.Left := pnlDocument.ClientWidth - memRaw.Width;
      splSource.Left := memRaw.Left - splSource.Width;
    end
    else
      memRaw.Align := alClient;
  finally
    pnlDocument.EnableAlign;
  end;
  miSplit.Checked := FSplit;
  Bar.Control := Content;
  miModeEdit.Checked := AMode = lmEdit;
  miModeRaw.Checked := AMode = lmRaw;
  pnlTools.Visible := FSplit or (AMode = lmEdit);
  if Showing then
    case AMode of
      lmEdit: if reDoc.CanFocus then reDoc.SetFocus;
      lmRaw: if memRaw.CanFocus then memRaw.SetFocus;
    end;
  UpdateKindButtons;
end;

procedure TfrmMain.ToolsResize(Sender: TObject);
var
  I, X, Y: integer;
  Button: TControl;
begin
  if FToolsLayout or (csLoading in ComponentState) then Exit;
  FToolsLayout := True;
  try
    X := 8;
    Y := 5;
    for I := 0 to pnlTools.ControlCount - 1 do
    begin
      Button := pnlTools.Controls[I];
      if (X > 8) and (X + Button.Width > pnlTools.ClientWidth - 8) then
      begin
        X := 8;
        Inc(Y, 31);
      end;
      Button.SetBounds(X, Y, Button.Width, 28);
      Inc(X, Button.Width + 3);
      if (Button = btnRedo) or (Button = btnInlineCode) or (Button = btnLink) then Inc(X, 8);
    end;
    pnlTools.Height := Y + 33;
  finally
    FToolsLayout := False
  end;
end;

{ the Mode menu's items; the mode is in the Tag }
procedure TfrmMain.ModeClick(Sender: TObject);
begin
  SetMode(TLazMDMode((Sender as TComponent).Tag));
  KeepView('Mode', Ord(FMode));
end;

procedure TfrmMain.SplitClick(Sender: TObject);
begin
  PullFromEditor;
  FSplit := not FSplit;
  FitSource;
  SetMode(FMode);
  KeepView('Split', Ord(FSplit));
end;

{ the source pane's share of the width, kept as a percentage so it suits
  the next window's size }
procedure TfrmMain.SourceMoved(Sender: TObject);
begin
  if pnlDocument.ClientWidth <= 0 then Exit;
  FSourceShare := EnsureRange(memRaw.Width / pnlDocument.ClientWidth, 0.1, 0.9);
  KeepView('SourceWidth', Round(FSourceShare * 100));
end;

{ side by side keeps its proportion as the window changes size }
procedure TfrmMain.FitSource;
begin
  if FSplit and (pnlDocument.ClientWidth > 0) then
    memRaw.Width := Max(splSource.MinSize, Min(Round(pnlDocument.ClientWidth * FSourceShare), pnlDocument.ClientWidth - splSource.Width - splSource.MinSize));
end;

procedure TfrmMain.DocumentResize(Sender: TObject);
begin
  FitSource;
end;

{ Saved geometry wins over centering, and stays on a screen that is still
  there; a window closed minimized comes back normal. }
procedure TfrmMain.WindowRestored(Sender: TObject);
begin
  if WindowStorage.ReadInteger(Name + '_Width', 0) <= 0 then Exit;
  Position := poDesigned;
  if WindowState = wsMinimized then WindowState := wsNormal;
  MakeFullyVisible;
end;

{ a maximized window keeps the size it returns to }
procedure TfrmMain.WindowSaved(Sender: TObject);
begin
  if WindowState <> wsMaximized then Exit;
  WindowStorage.WriteInteger(Name + '_Left', RestoredLeft);
  WindowStorage.WriteInteger(Name + '_Top', RestoredTop);
  WindowStorage.WriteInteger(Name + '_Width', RestoredWidth);
  WindowStorage.WriteInteger(Name + '_Height', RestoredHeight);
end;

{ Zoom In, Zoom Out (Tag 1 and -1) and Actual Size; the views' own
  Ctrl+wheel and Ctrl+plus/minus/0 come through DocZoom }
procedure TfrmMain.ZoomClick(Sender: TObject);
begin
  if TMenuItem(Sender).Tag = 0 then reDoc.Zoom := 100
  else
    reDoc.Zoom := InkZoomStep(reDoc.Zoom, TMenuItem(Sender).Tag);
end;

{ one zoom for both views, remembered for the next start }
procedure TfrmMain.DocZoom(Sender: TObject);
var
  Z: integer;
begin
  Z := TInkRichEdit(Sender).Zoom;
  reDoc.Zoom := Z;
  memRaw.Zoom := Z;
  if not Showing then Exit;
  KeepView('Zoom', Z);
  Toast.Show(Format('Zoom %d%%', [Z]));
end;

procedure TfrmMain.EditorEnter(Sender: TObject);
begin
  if FSyncing or not FSplit then Exit;
  if (Sender = memRaw) and (FMode <> lmRaw) then SetMode(lmRaw)
  else if (Sender = reDoc) and (FMode <> lmEdit) then SetMode(lmEdit);
end;

procedure TfrmMain.ImageClick(Sender: TObject);
var
  Picker: TfrmImageInsert;
begin
  if FSplit then SetMode(lmEdit);
  if (FMode <> lmEdit) or (reDoc.SelParaKind in [ipkCode, ipkSource]) then Exit;
  Picker := TfrmImageInsert.Create(Self);
  try
    Picker.Prepare(FFile, reDoc.SelText);
    if LastFolder('Pictures') <> '' then Picker.dlgPicture.InitialDir := LastFolder('Pictures');
    Picker.chkRelative.Checked := FImageRelative;
    Picker.chkCopy.Checked := FImageCopy;
    Picker.edFolder.Text := FImageFolder;
    Picker.ShowModal;
    { the dialog's file name is set only when Browse picked one }
    KeepFolder('Pictures', Picker.dlgPicture.FileName);
    if Picker.ModalResult = mrOk then
    begin
      FImageRelative := Picker.chkRelative.Checked;
      FImageCopy := Picker.chkCopy.Checked;
      FImageFolder := Picker.edFolder.Text;
      reDoc.InsertImage(Picker.ImageSource, Picker.edAlt.Text, Picker.edTitle.Text);
    end;
  finally
    Picker.Free
  end;
  reDoc.SetFocus;
end;

procedure TfrmMain.EditAction(Sender: TObject);
var
  Editor: TInkRichEdit;
  URL: string;
  Command: integer;
begin
  Command := (Sender as TComponent).Tag;
  if FSplit and (Sender is TSpeedButton) and (Command in [3..7]) then SetMode(lmEdit);
  if FMode = lmRaw then Editor := memRaw
  else
    Editor := reDoc;
  if (Command in [3..7]) and (FMode <> lmEdit) then Exit;
  case Command of
    1: Editor.Undo;
    2: Editor.Redo;
    3: Editor.ApplyStyle(fsBold, not (fsBold in Editor.SelStyle));
    4: Editor.ApplyStyle(fsItalic, not (fsItalic in Editor.SelStyle));
    5: Editor.ApplyStyle(fsStrikeOut, not (fsStrikeOut in Editor.SelStyle));
    6: if Editor.SelFace = '' then Editor.ApplyFace(InkMonoFace)
      else
        Editor.ApplyFace('');
    7:
    begin
      if Editor.SelLength = 0 then
      begin
        Toast.Show('Select the text to link first.');
        Exit;
      end;
      URL := Editor.SelLink;
      if InputQuery('Link', 'Address (leave empty to remove the link):', URL) then
        Editor.ApplyLink(Trim(URL));
    end;
    8: Editor.CutToClipboard;
    9: Editor.CopyToClipboard;
    10: Editor.PasteFromClipboard;
    11: Editor.SelectAll;
    12:
    begin
      Editor.ShowFindBar;
      Exit;
    end;
  end;
  Editor.SetFocus;
  UpdateKindButtons;
end;

{ ------------------------------------------------------------------- events }

procedure TfrmMain.RawChanged(Sender: TObject);
begin
  if FSyncing then Exit;
  FSource := UpdateMarkdownSource(FSource, memRaw.Text);
  FDirty := True;
  FEditFresh := False;
  if FSplit then FreshenEditor;
  MdRecolor;
  UpdateKindButtons;
  ShowTitle;
end;

procedure TfrmMain.DocChanged(Sender: TObject);
begin
  if FSyncing then Exit;
  if FSplit then PullFromEditor;
  FDirty := True;
  ShowTitle;
  UpdateKindButtons;
end;

{ Another program changed the file. Untouched here, it simply reloads;
  with edits of ours at stake, the bar asks. }
procedure TfrmMain.EyeChange(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  if Change = fcDeleted then
  begin
    FGone := True;
    ShowTitle;
    Bar.Hide('changed');
    Bar.ShowQuestion(DisplayName + ' was deleted on disk.', mtWarning, [mrYes, '&Save it again'], 'deleted');
    Exit;
  end;
  // the file is back: drop the deleted-file question
  if FGone then Bar.Hide('deleted');
  FGone := False;
  PullFromEditor;
  if FDirty then
    Bar.ShowQuestion(DisplayName + ' was changed by another program.', mtWarning, [mrYes, '&Reload', mrNo, '&Keep mine'], 'changed')
  else
  begin
    ReloadFile;
    Toast.Show('Reloaded: another program changed ' + DisplayName + '.');
  end;
end;

{ Reload, or Save it again for a file that is gone. Any other answer keeps
  the text here; the next save overwrites the file. }
procedure TfrmMain.BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
begin
  if Answer <> mrYes then Exit;
  if Key = 'deleted' then SaveFile
  else if Key = 'changed' then ReloadFile;
end;

procedure TfrmMain.DocSelectionChange(Sender: TObject);
begin
  UpdateKindButtons;
end;

procedure TfrmMain.DocGoToSource(Sender: TObject);
var
  First, Count: integer;
  Source, Before, Selected: string;
begin
  PullFromEditor;
  if not reDoc.MarkdownSourceRange(First, Count) then
  begin
    Toast.Show('Could not locate this position in the source.');
    Exit;
  end;
  Source := MarkdownContent(FSource);
  Before := StringReplace(Copy(Source, 1, First - 1), #13#10, #10, [rfReplaceAll]);
  Before := StringReplace(Before, #13, #10, [rfReplaceAll]);
  Selected := StringReplace(Copy(Source, First, Count), #13#10, #10, [rfReplaceAll]);
  Selected := StringReplace(Selected, #13, #10, [rfReplaceAll]);
  SetMode(lmRaw);
  memRaw.SelStart := UTF8Length(Before);
  memRaw.SelLength := UTF8Length(Selected);
  memRaw.SetFocus;
end;

procedure TfrmMain.UpdateKindButtons;
begin
  if FMode = lmRaw then
  begin
    btnUndo.Enabled := memRaw.CanUndo;
    btnRedo.Enabled := memRaw.CanRedo;
  end
  else
  begin
    btnUndo.Enabled := reDoc.CanUndo;
    btnRedo.Enabled := reDoc.CanRedo;
  end;
  btnBold.Down := fsBold in reDoc.SelStyle;
  btnItalic.Down := fsItalic in reDoc.SelStyle;
  btnStrike.Down := fsStrikeOut in reDoc.SelStyle;
  btnInlineCode.Down := reDoc.SelFace <> '';
  miBold.Checked := btnBold.Down;
  miItalic.Checked := btnItalic.Down;
  miStrike.Checked := btnStrike.Down;
  miInlineCode.Checked := btnInlineCode.Down;
  miBold.Enabled := FMode = lmEdit;
  miItalic.Enabled := FMode = lmEdit;
  miStrike.Enabled := FMode = lmEdit;
  miInlineCode.Enabled := FMode = lmEdit;
  miLink.Enabled := FMode = lmEdit;
  { in split view ImageClick goes to the edited side itself }
  miImage.Enabled := ((FMode = lmEdit) or FSplit) and not (reDoc.SelParaKind in [ipkCode, ipkSource]);
  btnImage.Enabled := miImage.Enabled;
  btnKindH1.Down := reDoc.SelParaKind = ipkH1;
  btnKindH2.Down := reDoc.SelParaKind = ipkH2;
  btnKindBullet.Down := reDoc.SelParaKind = ipkBullet;
  btnKindNumber.Down := reDoc.SelParaKind = ipkNumber;
  btnKindQuote.Down := reDoc.SelParaKind = ipkQuote;
  btnKindCode.Down := reDoc.SelParaKind = ipkCode;
end;

procedure TfrmMain.btnKindClick(Sender: TObject);
var
  Want: boolean;
begin
  { read the press first: SetMode sets every button from the caret again }
  Want := (Sender as TSpeedButton).Down;
  if FSplit then SetMode(lmEdit);
  if Want then
    reDoc.ApplyParaKind(TInkParaKind((Sender as TSpeedButton).Tag))
  else
    reDoc.ApplyParaKind(ipkText);
  reDoc.SetFocus;
  UpdateKindButtons;
end;

procedure TfrmMain.btnTableClick(Sender: TObject);
var
  Pick: TfrmTablePick;
  P: TPoint;
begin
  if FSplit then SetMode(lmEdit);
  Pick := TfrmTablePick.CreateNew(Self);
  Pick.OnPick := @TableSizePicked;
  P := btnTable.ClientToScreen(Point(0, btnTable.Height));
  Pick.Left := P.X;
  Pick.Top := P.Y;
  Pick.Show;
end;

procedure TfrmMain.TableSizePicked(ACols, ARows: integer);
begin
  reDoc.InsertTable(ACols, ARows);
  reDoc.SetFocus;
end;

procedure TfrmMain.PageLinkClick(Sender: TObject; const URL: string);
var
  Abs, FileName, Anchor, Ext: string;
  P: integer;
begin
  if Pos('#', URL) = 1 then
  begin
    reDoc.JumpToAnchor(Copy(URL, 2, MaxInt));
    Exit;
  end;
  if not ResolveRelativeURI(BaseURI, URL, Abs) then Abs := URL;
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
  Ext := LowerCase(ExtractFileExt(FileName));
  if (FileName <> '') and FileExists(FileName) and ((Ext = '.md') or (Ext = '.markdown')) then
  begin
    { a linked Markdown file becomes the document, like following a link }
    if not ConfirmClose then Exit;
    LoadFile(FileName);
    if Anchor <> '' then reDoc.JumpToAnchor(Anchor);
  end
  else if FileName <> '' then
    OpenDocument(FileName)
  else
    OpenURL(Abs);
end;

{ --------------------------------------------------------------- file menu }

procedure TfrmMain.FileNewClick(Sender: TObject);
begin
  if not ConfirmClose then Exit;
  FSyncing := True;
  try
    FSource := '';
    memRaw.Text := '';
  finally
    FSyncing := False;
  end;
  Eye.Enabled := False;
  Bar.Hide;
  FFile := '';
  FDirty := False;
  FGone := False;
  FEditFresh := False;
  reDoc.Modified := False;
  MdRecolor;
  { a file opens in the view that was chosen }
  SetMode(FMode);
  ShowTitle;
end;

procedure TfrmMain.FileOpenClick(Sender: TObject);
begin
  if not ConfirmClose then Exit;
  dlgOpen.InitialDir := LastFolder('Documents');
  if (dlgOpen.InitialDir = '') and (FFile <> '') then dlgOpen.InitialDir := ExtractFileDir(FFile);
  if dlgOpen.Execute then
  begin
    KeepFolder('Documents', dlgOpen.FileName);
    LoadFile(dlgOpen.FileName);
  end;
end;

procedure TfrmMain.FileSaveClick(Sender: TObject);
begin
  SaveFile;
end;

procedure TfrmMain.FileSaveAsClick(Sender: TObject);
begin
  PullFromEditor;
  SaveFileAs;
end;

procedure TfrmMain.FileQuitClick(Sender: TObject);
begin
  Close;
end;

{ -------------------------------------------------------- file association }

function TfrmMain.RegisterWithSystem(AInstall: boolean): string;
var
  R: TFileAssResult;
  Folders: string;
  {$IFDEF LINUX}
  CmdOut: string;
  {$ENDIF}
begin
  FileAss.ExecutablePath := ExpandFileName(ParamStr(0));
  if AInstall then R := FileAss.RegisterAll
  else
    R := FileAss.UnregisterAll;
  if not R.Succeeded then Exit(R.Message);
  if not AInstall then
  begin
    RemoveNemoActions;
    Exit('The system file association for .md is removed.');
  end;
  { the file manager's "Open in LazMD" on folders; a failure here leaves
    the .md association in place and is reported with it }
  Folders := InstallNemoActions(FileAss.ExecutablePath);
  if Folders <> '' then
    Exit('The system file association for .md is created, but the folder action is not: ' + Folders);
  Result := 'The system file association for .md is created. To make LazMD the default program, use Open With in your file manager.';
  {$IFDEF LINUX}
  { FileAss registers without changing the default program; this menu item
    asks for the default, so set it with xdg-mime }
  if RunCommand('/usr/bin/xdg-mime', ['default',
    FileAss.ApplicationID + '.desktop', 'text/markdown'], CmdOut) then
    Result := 'The system file association for .md is created; LazMD is the default program.';
  {$ENDIF}
end;

procedure TfrmMain.RegisterClick(Sender: TObject);
begin
  Toast.Show(RegisterWithSystem(True));
end;

procedure TfrmMain.UnregisterClick(Sender: TObject);
begin
  Toast.Show(RegisterWithSystem(False));
end;

{ ---------------------------------------------------------- the raw colors }

{ The source colored as Markdown: headings blue, markers and fences orange,
  code teal, quotes gray.  Line by line, so a construct spanning lines can
  be colored wrong. }
procedure TfrmMain.MdRecolor;
const
  cHead = $00DE862E;    // blue   (TColor is BGR)
  cMark = $001980E6;    // orange
  cCode = $00847016;    // teal
  cDim = $008D8C7F;    // gray
var
  i, j, CP, N, LineStart: integer;
  L: string;
  InFence, Table: boolean;

  procedure Put(AAt: integer; AColor: TColor; AStyle: TFontStyles);
  begin
    if (AAt >= 0) and (AAt < N) then
    begin
      FMdColor[AAt] := AColor;
      FMdStyle[AAt] := AStyle;
    end;
  end;

  procedure PutRun(AFrom, ATo: integer; AColor: TColor; AStyle: TFontStyles);
  var
    K: integer;
  begin
    for K := AFrom to ATo do
      Put(K, AColor, AStyle);
  end;

begin
  N := 0;
  for i := 0 to memRaw.Lines.Count - 1 do
    Inc(N, UTF8Length(memRaw.Lines[i]) + 1);
  SetLength(FMdColor, N);
  SetLength(FMdStyle, N);
  for i := 0 to N - 1 do
  begin
    FMdColor[i] := clDefault;
    FMdStyle[i] := [];
  end;
  InFence := False;
  LineStart := 0;
  for i := 0 to memRaw.Lines.Count - 1 do
  begin
    L := memRaw.Lines[i];
    if Copy(TrimLeft(L), 1, 3) = '```' then
    begin
      InFence := not InFence;
      PutRun(LineStart, LineStart + UTF8Length(L) - 1, cMark, []);
    end
    else if InFence then
      PutRun(LineStart, LineStart + UTF8Length(L) - 1, cCode, [])
    else if (L <> '') and (L[1] = '#') then
      PutRun(LineStart, LineStart + UTF8Length(L) - 1, cHead, [fsBold])
    else if Copy(TrimLeft(L), 1, 1) = '>' then
      PutRun(LineStart, LineStart + UTF8Length(L) - 1, cDim, [fsItalic])
    else
    begin
      j := 1;
      while (j <= Length(L)) and (L[j] = ' ') do Inc(j);
      { a list marker: -, *, + or 1. at the line's start }
      if (j <= Length(L)) and (L[j] in ['-', '*', '+']) and (j < Length(L)) and (L[j + 1] = ' ') then
        PutRun(LineStart + j - 1, LineStart + j - 1, cMark, [fsBold])
      else if (j <= Length(L)) and (L[j] in ['0'..'9']) then
      begin
        while (j <= Length(L)) and (L[j] in ['0'..'9']) do Inc(j);
        if (j <= Length(L)) and (L[j] = '.') then
          PutRun(LineStart, LineStart + j - 1, cMark, [fsBold]);
      end;
      { inline: markers dimmed, code spans teal, pipes orange.  The map is
        per codepoint, so the walk is too - an em-dash before a marker must
        not shift its color onto a neighbor }
      Table := (Pos('|', L) > 0);
      j := 1;
      CP := 0;
      while j <= Length(L) do
      begin
        case L[j] of
          '`':
          begin
            Put(LineStart + CP, cMark, []);
            Inc(j);
            Inc(CP);
            while (j <= Length(L)) and (L[j] <> '`') do
            begin
              Put(LineStart + CP, cCode, []);
              Inc(j, UTF8CodepointSize(@L[j]));
              Inc(CP);
            end;
            if j <= Length(L) then Put(LineStart + CP, cMark, []);
          end;
          '*', '_', '~':
            Put(LineStart + CP, cMark, []);
          '[', ']', '(', ')':
            if Pos('](', L) > 0 then Put(LineStart + CP, cMark, []);
          '|':
            if Table then Put(LineStart + CP, cMark, [fsBold]);
        end;
        if j <= Length(L) then
        begin
          Inc(j, UTF8CodepointSize(@L[j]));
          Inc(CP);
        end;
      end;
    end;
    Inc(LineStart, UTF8Length(L) + 1);
  end;
end;

procedure TfrmMain.MdCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
begin
  if (AIndex >= 1) and (AIndex <= Length(FMdColor)) then
  begin
    if FMdColor[AIndex - 1] <> clDefault then AColor := FMdColor[AIndex - 1];
    AStyle := AStyle + FMdStyle[AIndex - 1];
  end;
end;

{ ---------------------------------------------------- the table-size picker }

const
  PK_CELL = 22;   // one cell's pitch; the box inside is PK_CELL - 4
  PK_MARG = 8;
  PK_LABELH = 22;
  PK_MINC = 5;
  PK_MINR = 4;
  PK_MAXC = 12;
  PK_MAXR = 10;

constructor TfrmTablePick.CreateNew(AOwner: TComponent; Num: integer);
begin
  inherited CreateNew(AOwner, Num);
  BorderStyle := bsNone;
  ShowInTaskBar := stNever;
  PopupMode := pmAuto;
  Color := clWindow;
  FCols := 0;
  FRows := 0;
  FGridC := PK_MINC;
  FGridR := PK_MINR;
  FitToGrid;
end;

procedure TfrmTablePick.FitToGrid;
begin
  SetBounds(Left, Top, PK_MARG * 2 + FGridC * PK_CELL,
    PK_MARG * 2 + FGridR * PK_CELL + PK_LABELH);
end;

procedure TfrmTablePick.Paint;
var
  C, R, X, Y: integer;
  Hot: boolean;
  S: string;
begin
  Canvas.Brush.Color := clWindow;
  Canvas.FillRect(ClientRect);
  for R := 0 to FGridR - 1 do
    for C := 0 to FGridC - 1 do
    begin
      X := PK_MARG + C * PK_CELL;
      Y := PK_MARG + R * PK_CELL;
      Hot := (C < FCols) and (R < FRows);
      if Hot then
      begin
        Canvas.Brush.Color := $00FEEADB;  // a light blue wash (BGR)
        Canvas.Pen.Color := $00F48542;    // and its stronger edge
      end
      else
      begin
        Canvas.Brush.Color := clWhite;
        Canvas.Pen.Color := $00C8C8C8;
      end;
      Canvas.Rectangle(X, Y, X + PK_CELL - 4, Y + PK_CELL - 4);
    end;
  if FCols > 0 then
    S := Format('%d ' + #$C3#$97 + ' %d', [FCols, FRows])
  else
    S := 'Table size';
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color := clWindowText;
  Canvas.TextOut(PK_MARG, PK_MARG + FGridR * PK_CELL + 2, S);
  Canvas.Brush.Style := bsSolid;
  { the popup's own outline, since there is no window border }
  Canvas.Brush.Style := bsClear;
  Canvas.Pen.Color := $00A0A0A0;
  Canvas.Rectangle(0, 0, ClientWidth, ClientHeight);
  Canvas.Brush.Style := bsSolid;
end;

procedure TfrmTablePick.SetHover(ACols, ARows: integer);
begin
  FCols := Max(1, Min(PK_MAXC, ACols));
  FRows := Max(1, Min(PK_MAXR, ARows));
  { the grid keeps one spare row and column in reach, so dragging toward
    the corner keeps growing it }
  FGridC := Max(PK_MINC, Min(PK_MAXC, FCols + 1));
  FGridR := Max(PK_MINR, Min(PK_MAXR, FRows + 1));
  FitToGrid;
  Invalidate;
end;

procedure TfrmTablePick.MouseMove(Shift: TShiftState; X, Y: integer);
begin
  inherited MouseMove(Shift, X, Y);
  SetHover((X - PK_MARG) div PK_CELL + 1, (Y - PK_MARG) div PK_CELL + 1);
end;

procedure TfrmTablePick.PickNow;
begin
  if (FCols > 0) and Assigned(FOnPick) then FOnPick(FCols, FRows);
  Close;
end;

procedure TfrmTablePick.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then PickNow;
end;

procedure TfrmTablePick.KeyDown(var Key: word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    Close;
  end
  else
    inherited KeyDown(Key, Shift);
end;

procedure TfrmTablePick.Deactivate;
begin
  inherited Deactivate;
  Close;
end;

procedure TfrmTablePick.DoClose(var CloseAction: TCloseAction);
begin
  inherited DoClose(CloseAction);
  CloseAction := caFree;
end;

initialization
  RegisterClass(TFileAssMan);

end.
