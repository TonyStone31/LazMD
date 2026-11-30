unit DocDetails;

{ Facts about a file for the reader's details panel: size, when it was
  modified and made, and its lines and words. Times are local. }

{$mode objfpc}{$H+}

interface

type
  TFileFacts = record
    Found, HasCreated: boolean;
    Size: int64;
    Modified, Created: TDateTime;
  end;

function GetFileFacts(const FileName: string): TFileFacts;
{ 'just now', '5 minutes ago', 'yesterday at 14:02', or the date }
function HowLongAgo(When, Now_: TDateTime): string;
{ '980 bytes', '12.3 KB', '4.1 MB' }
function SizeText(Size: int64): string;
{ lines and words of a text, counted the way wc does }
procedure CountText(const Text: string; out Lines, Words: integer);

implementation

uses
  // first, so SysUtils' FindFirst and FindClose win
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  SysUtils, DateUtils
  {$IFDEF LINUX}, BaseUnix, Linux{$ENDIF};

function GetFileFacts(const FileName: string): TFileFacts;
var
  {$IFDEF LINUX}
  Info: tstatx;
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  Data: TWin32FileAttributeData;
  {$ENDIF}
  Found: TSearchRec;

{$IFDEF MSWINDOWS}
  function Local(const Time: TFileTime): TDateTime;
  var
    LocalTime: TFileTime;
    System: TSystemTime;
  begin
    FileTimeToLocalFileTime(Time, LocalTime);
    FileTimeToSystemTime(LocalTime, System);
    Result := SystemTimeToDateTime(System);
  end;
{$ENDIF}
begin
  Result := Default(TFileFacts);
  {$IFDEF LINUX}
  // statx gives the time a file was made, where the file system keeps it
  if statx(AT_FDCWD, PAnsiChar(FileName), 0, STATX_SIZE or STATX_MTIME or STATX_BTIME, Info) = 0 then
  begin
    Result.Found := True;
    Result.Size := Info.stx_size;
    Result.Modified := UnixToDateTime(Info.stx_mtime.tv_sec, False);
    Result.HasCreated := (Info.stx_mask and STATX_BTIME) <> 0;
    if Result.HasCreated then Result.Created := UnixToDateTime(Info.stx_btime.tv_sec, False);
    Exit;
  end;
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  if GetFileAttributesExW(pwidechar(unicodestring(FileName)), GetFileExInfoStandard, @Data) then
  begin
    Result.Found := True;
    Result.Size := int64(Data.nFileSizeHigh) shl 32 or Data.nFileSizeLow;
    Result.Modified := Local(Data.ftLastWriteTime);
    Result.Created := Local(Data.ftCreationTime);
    Result.HasCreated := True;
    Exit;
  end;
  {$ENDIF}
  // elsewhere: size and modified time only
  if FindFirst(FileName, faAnyFile, Found) = 0 then
  begin
    Result.Found := True;
    Result.Size := Found.Size;
    Result.Modified := FileDateToDateTime(Found.Time);
    FindClose(Found);
  end;
end;

function HowLongAgo(When, Now_: TDateTime): string;
var
  Seconds: int64;
begin
  Seconds := SecondsBetween(Now_, When);
  if When > Now_ then Result := FormatDateTime('d mmm yyyy hh:nn', When)
  else if Seconds < 45 then Result := 'just now'
  else if Seconds < 90 then Result := 'a minute ago'
  else if Seconds < 3600 then Result := Format('%d minutes ago', [(Seconds + 30) div 60])
  else if Seconds < 5400 then Result := 'an hour ago'
  else if IsSameDay(When, Now_) then Result := Format('%d hours ago', [(Seconds + 1800) div 3600])
  else if IsSameDay(When, IncDay(Now_, -1)) then Result := 'yesterday at ' + FormatDateTime('hh:nn', When)
  else
    Result := FormatDateTime('d mmm yyyy hh:nn', When);
end;

function SizeText(Size: int64): string;
begin
  if Size < 1024 then Result := Format('%d bytes', [Size])
  else if Size < 1024 * 1024 then Result := FormatFloat('0.0', Size / 1024) + ' KB'
  else
    Result := FormatFloat('0.0', Size / (1024 * 1024)) + ' MB';
end;

procedure CountText(const Text: string; out Lines, Words: integer);
var
  I: integer;
  InWord: boolean;
begin
  Lines := 0;
  Words := 0;
  InWord := False;
  for I := 1 to Length(Text) do
    if Text[I] in [#9, #10, #11, #12, #13, ' '] then
    begin
      if Text[I] = #10 then Inc(Lines);
      InWord := False;
    end
    else if not InWord then
    begin
      InWord := True;
      Inc(Words);
    end;
  // a last line without its line end still counts
  if (Text <> '') and (Text[Length(Text)] <> #10) then Inc(Lines);
end;

end.
