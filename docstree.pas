{ The reader's document list: which files are documents, which folders are
  passed over, where the tree starts, the filter, and the scan that runs
  in a background thread. No LCL here, so the tests can use it alone.
  SPDX-License-Identifier: 0BSD; see LICENSE. }
unit DocsTree;
{$mode objfpc}{$H+}
{$WARN SYMBOL_PLATFORM OFF}// faSymLink: a link on Unix, a reparse point on Windows
interface

uses
  Classes, SysUtils;

const
  { the extensions the tree lists; add '.rst' here once it renders }
  DocExtensions: array[0..3] of string = ('.md', '.markdown', '.diff', '.patch');
  { folders never looked into: build output, editor backups, packages.
    Hidden folders such as .git are passed over too. }
  SkippedFolders: array[0..9] of string = ('lib', 'backup', 'build', 'dist',
    'node_modules', '__pycache__', 'venv', 'obj', 'bower_components', 'site-packages');

type
  { Lists the documents under Root, as paths relative to it, sorted the
    way the tree shows them. Check Finished, then read Docs. }
  TDocScan = class(TThread)
  private
    FRoot: string;
    FDocs: TStringList;
    FCancel: boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    { ends the walk early; Docs is then incomplete }
    procedure Cancel;
    { how many documents so far, readable while the walk runs }
    function Found: integer;
    property Root: string read FRoot;
    property Docs: TStringList read FDocs;
  end;

function IsDocFile(const FileName: string): boolean;
function IsDiffFile(const FileName: string): boolean;
function IsSkippedFolder(const Name: string): boolean;
{ the kernel's own folders, which hold no documents and endless files }
function IsSystemFolder(const Dir: string): boolean;
{ the nearest folder above FileName that holds a .git entry, else its own folder }
function ProjectRootOf(const FileName: string): string;
{ a folder is its own top; a file starts the tree at its project }
function TreeRootFor(const Path: string): string;
{ adds the documents under Root to Docs, relative to Root; stops early when
  Stop becomes True }
procedure ScanDocs(const Root: string; Docs: TStrings; Stop: PBoolean = nil);
{ folders before files at every level, then by name, case ignored }
function CompareDocPaths(const A, B: string): integer;
procedure SortDocs(Docs: TStringList);
{ True when the file name contains Filter, case ignored. A filter with a
  path delimiter in it is looked for in the whole relative path. }
function MatchesFilter(const RelPath, Filter: string): boolean;
procedure FilterDocs(Docs, Shown: TStrings; const Filter: string);
{ a diff or patch as Markdown: one diff code block, so it is colored the
  way a ```diff block is }
function DiffAsMarkdown(const Source: string): string;
{ Text with Markdown's punctuation escaped, so it shows as written }
function MarkdownText(const Text: string): string;
{ the reader's page when no document is shown: Count documents under the
  folder RootName, or none yet while Scanning }
function EmptyPageMarkdown(const RootName: string; Count: integer; Scanning: boolean): string;

implementation

uses
  LazUTF8;

function IsDocFile(const FileName: string): boolean;
var
  Ext, E: string;
begin
  Ext := LowerCase(ExtractFileExt(FileName));
  for E in DocExtensions do
    if Ext = E then Exit(True);
  Result := False;
end;

function IsDiffFile(const FileName: string): boolean;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FileName));
  Result := (Ext = '.diff') or (Ext = '.patch');
end;

function IsSkippedFolder(const Name: string): boolean;
var
  S: string;
begin
  { hidden folders hold tool state (.git, .svn, .cache, .venv); .github
    holds templates and guides people read }
  if (Name <> '') and (Name[1] = '.') then Exit(LowerCase(Name) <> '.github');
  for S in SkippedFolders do
    if CompareText(Name, S) = 0 then Exit(True);
  Result := False;
end;

function ProjectRootOf(const FileName: string): string;
var
  Dir, Parent, Git: string;
begin
  Result := ExtractFileDir(ExpandFileName(FileName));
  Dir := Result;
  repeat
    Git := IncludeTrailingPathDelimiter(Dir) + '.git';
    if DirectoryExists(Git) or FileExists(Git) then Exit(Dir);
    Parent := ExtractFileDir(ExcludeTrailingPathDelimiter(Dir));
    if (Parent = Dir) or (Parent = '') then Break;
    Dir := Parent;
  until False;
end;

function TreeRootFor(const Path: string): string;
begin
  if DirectoryExists(Path) then
  begin
    Result := ExpandFileName(Path);
    { the file system's root keeps its delimiter }
    if Length(Result) > Length(ExtractFileDrive(Result)) + 1 then
      Result := ExcludeTrailingPathDelimiter(Result);
  end
  else
    Result := ProjectRootOf(Path);
end;

function IsSystemFolder(const Dir: string): boolean;
var
  D: string;
begin
  {$IFDEF UNIX}
  D := IncludeTrailingPathDelimiter(Dir);
  Result := (D = '/proc/') or (D = '/sys/') or (D = '/dev/') or (D = '/run/');
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

procedure ScanDocs(const Root: string; Docs: TStrings; Stop: PBoolean);

  procedure Walk(const Dir, Rel: string);
  var
    Info: TSearchRec;
  begin
    if ((Stop <> nil) and Stop^) or IsSystemFolder(Dir) then Exit;
    { faAnyFile leaves faSymLink out, and without it FPC on Unix reports a
      link as what it points to, so the check below never sees one }
    if FindFirst(Dir + AllFilesMask, faAnyFile or faSymLink, Info) <> 0 then
    begin
      FindClose(Info);
      Exit;
    end;
    try
      repeat
        if (Info.Name = '.') or (Info.Name = '..') then Continue;
        if (Info.Attr and faDirectory) <> 0 then
        begin
          { a linked folder can point back up the tree }
          if ((Info.Attr and faSymLink) = 0) and not IsSkippedFolder(Info.Name) then
            Walk(Dir + Info.Name + PathDelim, Rel + Info.Name + PathDelim);
        end
        else if IsDocFile(Info.Name) then
          Docs.Add(Rel + Info.Name);
      until FindNext(Info) <> 0;
    finally
      FindClose(Info);
    end;
  end;

begin
  Walk(IncludeTrailingPathDelimiter(Root), '');
end;

function CompareDocPaths(const A, B: string): integer;
var
  PA, PB, EA, EB: integer;
  FolderA, FolderB: boolean;
begin
  PA := 1;
  PB := 1;
  repeat
    { the next part of each path, and whether a folder follows it }
    EA := PA;
    while (EA <= Length(A)) and (A[EA] <> PathDelim) do Inc(EA);
    EB := PB;
    while (EB <= Length(B)) and (B[EB] <> PathDelim) do Inc(EB);
    FolderA := EA <= Length(A);
    FolderB := EB <= Length(B);
    if FolderA <> FolderB then
    begin
      if FolderA then Exit(-1)
      else
        Exit(1);
    end;
    { code point order with case folded: the same on every system, unlike
      the locale's collation }
    Result := CompareStr(UTF8LowerCase(Copy(A, PA, EA - PA)), UTF8LowerCase(Copy(B, PB, EB - PB)));
    if Result = 0 then Result := CompareStr(Copy(A, PA, EA - PA), Copy(B, PB, EB - PB));
    if (Result <> 0) or not FolderA then Exit;
    PA := EA + 1;
    PB := EB + 1;
  until False;
end;

function CompareDocItems(List: TStringList; I, J: integer): integer;
begin
  Result := CompareDocPaths(List[I], List[J]);
end;

procedure SortDocs(Docs: TStringList);
begin
  Docs.CustomSort(@CompareDocItems);
end;

function MatchesFilter(const RelPath, Filter: string): boolean;
var
  F: string;
begin
  F := UTF8LowerCase(Trim(Filter));
  if F = '' then Exit(True);
  {$IFDEF WINDOWS}
  F := StringReplace(F, '/', PathDelim, [rfReplaceAll]);
  {$ENDIF}
  if Pos(PathDelim, F) > 0 then Result := Pos(F, UTF8LowerCase(RelPath)) > 0
  else
    Result := Pos(F, UTF8LowerCase(ExtractFileName(RelPath))) > 0;
end;

procedure FilterDocs(Docs, Shown: TStrings; const Filter: string);
var
  S: string;
begin
  Shown.Clear;
  for S in Docs do
    if MatchesFilter(S, Filter) then Shown.Add(S);
end;

function DiffAsMarkdown(const Source: string): string;
var
  Longest, Run, I: integer;
  Fence, Text: string;
begin
  Text := Source;
  if Copy(Text, 1, 3) = #$EF#$BB#$BF then Delete(Text, 1, 3);
  { the fence is longer than any run of backticks inside, so nothing in
    the patch can close it }
  Longest := 0;
  Run := 0;
  for I := 1 to Length(Text) do
    if Text[I] = '`' then
    begin
      Inc(Run);
      if Run > Longest then Longest := Run;
    end
    else
      Run := 0;
  Fence := StringOfChar('`', Longest + 1);
  if Length(Fence) < 3 then Fence := '```';
  if (Text <> '') and not (Text[Length(Text)] in [#10, #13]) then Text := Text + LineEnding;
  Result := Fence + 'diff' + LineEnding + Text + Fence + LineEnding;
end;

function MarkdownText(const Text: string): string;
var
  C: char;
begin
  Result := '';
  for C in Text do
  begin
    if C in ['\', '`', '*', '_', '{', '}', '[', ']', '<', '>', '(', ')', '#', '+', '-', '.', '!', '|', '~'] then
      Result := Result + '\';
    Result := Result + C;
  end;
end;

function EmptyPageMarkdown(const RootName: string; Count: integer; Scanning: boolean): string;
const
  Keys = '**Ctrl+L** filters the tree by name. **F4** opens the document shown in the editor. ' +
    '**F5** looks again. **Alt+Up** shows the folder above. **Ctrl+O** opens another folder.';
begin
  if RootName = '' then
    Exit('# LazMD Reader' + LineEnding + LineEnding + 'Open a folder with **Ctrl+O**, or drop a folder or a Markdown file on this window.' + LineEnding);
  Result := '# ' + MarkdownText(RootName) + LineEnding + LineEnding;
  if Scanning then
    Result := Result + '*Looking for documents...*' + LineEnding
  else if Count = 0 then
    Result := Result + 'No Markdown documents in this folder or below it. **Alt+Up** shows the folder above, and **Ctrl+O** opens another one.' + LineEnding
  else
  begin
    if Count = 1 then Result := Result + 'One document in this folder and below it. Pick it on the left.'
    else
      Result := Result + Format('%d documents in this folder and below it. Pick one on the left.', [Count]);
    Result := Result + LineEnding + LineEnding + Keys + LineEnding;
  end;
end;

{ TDocScan }

constructor TDocScan.Create(const ARoot: string);
begin
  FRoot := ARoot;
  FDocs := TStringList.Create;
  inherited Create(False);
end;

destructor TDocScan.Destroy;
begin
  FDocs.Free;
  inherited Destroy;
end;

procedure TDocScan.Cancel;
begin
  FCancel := True;
  Terminate;
end;

function TDocScan.Found: integer;
begin
  { a plain read of a count the thread only raises. Close is good enough. }
  Result := FDocs.Count;
end;

procedure TDocScan.Execute;
begin
  ScanDocs(FRoot, FDocs, @FCancel);
  if not FCancel then SortDocs(FDocs);
end;

end.
