(*
MIT License

Copyright (c) 2026 by.LaoZhang qq600585

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*)
unit PM.Common;

{ ============================================================================
  pascal_make_tool - shared helpers.

  Responsibility split
  --------------------
  This unit only holds things that have no knowledge of the script grammar or
  of project file syntax:
    * text file IO that always produces CR+LF and UTF-8 without BOM,
    * path arithmetic that never leaks an absolute path into a generated file,
    * a tiny logger the CLI and the GUI both subscribe to,
    * thin conversion helpers between plain UnicodeString and the Z string
      record types (TUPascalString / TPascalString).

  Why the path helpers exist at all
  --------------------------------
  The tool is required to emit *relative* paths only.  Windows cannot express a
  relative path between two different volumes, so every generated path has to
  pass through PRelative() first; when it returns an empty string the caller
  must drop the setting and warn instead of silently writing "X:\...".
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.UPascalStrings, PM.Status;

type
  { All text that crosses this unit stays Unicode.  On FPC an implicit 'string'
    would be AnsiString in Delphi mode, which mangles non ASCII paths. }
  TPMStr = UnicodeString;

  { The Z string record differs between the two compilers, see Z.UPascalStrings. }
{$IFDEF FPC}
  TZStr = TUPascalString;
{$ELSE}
  TZStr = TPascalString;
{$ENDIF}

  TPMLogKind = (lkInfo, lkDetail, lkWarn, lkError);

  { Callback shape used by the CLI (stdout) and by the GUI (memo). }
  TPMLogEvent = procedure(kind: TPMLogKind; const msg: TPMStr) of object;

  TPMLogger = class(TCore_Object)
  private
    FOnLog: TPMLogEvent;
    FCounts: array [TPMLogKind] of integer;
  public
    procedure Log(kind: TPMLogKind; const msg: TPMStr);
    procedure Info(const msg: TPMStr);
    procedure Detail(const msg: TPMStr);
    procedure Warn(const msg: TPMStr);
    procedure Error(const msg: TPMStr);
    procedure ResetCounts;
    function CountOf(kind: TPMLogKind): integer;
    property OnLog: TPMLogEvent read FOnLog write FOnLog;
  end;

{ ---- Z string bridge ------------------------------------------------------ }

function ZS(const s: TPMStr): TZStr;
function ToU(const z: TZStr): TPMStr;

{ ---- text files ----------------------------------------------------------- }

function ReadTextFile(const fn: TPMStr): TPMStr;
function WriteTextFile(const fn, text: TPMStr): boolean;
function ForceCRLF(const text: TPMStr): TPMStr;
function EnsureDirOf(const fn: TPMStr): boolean;

{ ---- paths --------------------------------------------------------------- }

const
  { Directory separator of the host.  Every path built by this unit uses it, so
    one script produces a .dproj (always Windows form, see WinSep) on the one
    hand and a .lpi that matches the machine that will build it on the other. }
  PSep: char = PathDelim;
  WinSep: char = '\';
{$IFDEF MSWINDOWS}
  { 'C:\' is three characters and must keep its separator. }
  MinRootLen = 3;
{$ELSE}
  MinRootLen = 1;
{$ENDIF}

{ '.exe' on Windows, nothing on POSIX: the one place where every probe and
  every build command takes the host's executable suffix from. }
function ExeSuffix: TPMStr;
function PUnify(const p: TPMStr): TPMStr;
function PIsAbs(const p: TPMStr): boolean;
function PVolumeOf(const p: TPMStr): TPMStr;
function PCombine(const baseDir, rel: TPMStr): TPMStr;
function PAbsolute(const p: TPMStr): TPMStr;
function PRelative(const FromDir, ToPath: TPMStr): TPMStr;
function PRelativeDir(const FromDir, ToDir: TPMStr): TPMStr;
{ Shortest readable form of a path for log output: relative to the current
  directory when both are on the same volume, otherwise the absolute path.  It
  only affects messages, never what gets written into a project file. }
function PDisplay(const p: TPMStr): TPMStr;
function PSameDir(const a, b: TPMStr): boolean;
function PSwapExt(const fn, newExt: TPMStr): TPMStr;
function PFileName(const fn: TPMStr): TPMStr;
function PParentDir(const fn: TPMStr): TPMStr;

{ ---- host shell ---------------------------------------------------------- }

{ The shell every external tool is run through and its "run this line" switch:
  cmd.exe /c on Windows, /bin/sh -c elsewhere. }
function ShellExe: TPMStr;
function ShellSwitch: TPMStr;

{ Wraps cmdLine so that it runs with workDir as the current directory.  Both
  the sequential builder (PM.Build) and the parallel one (PM.Jobs) go through
  this, so a tree build and a --build hand the compiler an identical line. }
function ShellLine(const workDir, cmdLine: TPMStr): TPMStr;

{ ---- text ---------------------------------------------------------------- }

{ Last count lines of s, CR LF joined.  A character loop on purpose: TStringList
  is an AnsiString container and compiler output on this machine names folders
  in Chinese.  Returns s unchanged when it is shorter than count lines. }
function TailOfText(const s: TPMStr; count: integer): TPMStr;

{ ---- misc ---------------------------------------------------------------- }

function StartsWithText(const s, prefix: TPMStr): boolean;
function StrToBoolDef(const s: TPMStr; def: boolean): boolean;

{ Milliseconds since boot, monotonic.  Wraps the host's GetTickCount64: in
  FPC's SysUtils it is there on every target, Delphi only declares it in
  Winapi.Windows.  Used to time builds, never to measure a date. }
function TickMs: Int64;

implementation

{$IFNDEF FPC}
uses
  Winapi.Windows;
{$ENDIF}

{ ============================================================================
  logger
  ============================================================================ }

procedure TPMLogger.Log(kind: TPMLogKind; const msg: TPMStr);
begin
  inc(FCounts[kind]);
  if Assigned(FOnLog) then
    FOnLog(kind, msg);
end;

procedure TPMLogger.Info(const msg: TPMStr);
begin
  Log(lkInfo, msg);
end;

procedure TPMLogger.Detail(const msg: TPMStr);
begin
  Log(lkDetail, msg);
end;

procedure TPMLogger.Warn(const msg: TPMStr);
begin
  Log(lkWarn, msg);
end;

procedure TPMLogger.Error(const msg: TPMStr);
begin
  Log(lkError, msg);
end;

procedure TPMLogger.ResetCounts;
var
  k: TPMLogKind;
begin
  for k := Low(TPMLogKind) to High(TPMLogKind) do
    FCounts[k] := 0;
end;

function TPMLogger.CountOf(kind: TPMLogKind): integer;
begin
  Result := FCounts[kind];
end;

{ ============================================================================
  Z string bridge
  ============================================================================ }

function ZS(const s: TPMStr): TZStr;
begin
  { A string literal or a plain string variable cannot be passed directly to
    Z APIs under FPC: the implicit operators only exist under Delphi. }
  Result.Text := s;
end;

function ToU(const z: TZStr): TPMStr;
begin
  Result := z.Text;
end;

{ ============================================================================
  text files
  ============================================================================ }

function ForceCRLF(const text: TPMStr): TPMStr;
var
  i, n: integer;
begin
  { Normalise in a single pass so that already correct CR+LFs are untouched.
    Scripts and project files are a few kilobytes, so plain concatenation is
    fast enough and keeps the code obvious. }
  Result := '';
  i := 1;
  n := Length(text);
  while i <= n do
    begin
      if text[i] = #13 then
        begin
          Result := Result + #13#10;
          if (i < n) and (text[i + 1] = #10) then
            inc(i); // already a CR+LF pair
        end
      else if text[i] = #10 then
        Result := Result + #13#10 // a lone LF becomes CR+LF
      else
        Result := Result + text[i];
      inc(i);
    end;
end;

function ReadTextFile(const fn: TPMStr): TPMStr;
var
  fs: TFileStream;
  bytes: TBytes;
  n: integer;
  raw: RawByteString;
  decoded: TPMStr;
begin
  Result := '';
  if not SysUtils.FileExists(fn) then
    exit;
  fs := TFileStream.Create(fn, fmOpenRead or fmShareDenyWrite);
  try
    n := fs.Size;
    SetLength(bytes, n);
    if n > 0 then
      fs.ReadBuffer(bytes[0], n);
  finally
    DisposeObject(fs);
  end;

  { Skip a UTF-8 BOM: keeping it would break the first token of the script. }
  if (n >= 3) and (bytes[0] = $EF) and (bytes[1] = $BB) and (bytes[2] = $BF) then
    begin
      Delete(bytes, 0, 3);
      n := n - 3;
    end;

  if n = 0 then
    exit;

  SetLength(raw, n);
  Move(bytes[0], raw[1], n);

  { Try UTF-8 first; fall back to the system code page when the byte stream is
    not valid UTF-8 (old Delphi sources on this machine are frequently ANSI). }
  decoded := UTF8Decode(raw);
  if (Pos(#$FFFD, decoded) > 0) and (Pos(#$FFFD, raw) = 0) then
    Result := string(raw)
  else
    Result := decoded;
end;

function WriteTextFile(const fn, text: TPMStr): boolean;
var
  fs: TFileStream;
  raw: RawByteString;
  n: integer;
begin
  Result := false;
  if not EnsureDirOf(fn) then
    exit;
  raw := UTF8Encode(ForceCRLF(text));
  n := Length(raw);
  try
    fs := TFileStream.Create(fn, fmCreate);
  except
    exit;
  end;
  try
    if n > 0 then
      fs.WriteBuffer(raw[1], n);
  finally
    DisposeObject(fs);
  end;
  Result := true;
end;

function EnsureDirOf(const fn: TPMStr): boolean;
var
  d: TPMStr;
begin
  Result := true;
  d := PParentDir(fn);
  if d = '' then
    exit;
  if SysUtils.DirectoryExists(d) then
    exit;
  try
    ForceDirectories(d);
  except
    exit(false);
  end;
end;

{ ============================================================================
  paths
  ============================================================================ }

function PUnify(const p: TPMStr): TPMStr;
var
  i: integer;
begin
  Result := p;
  if Result = '' then
    exit;
  { Both spellings are accepted on input, the host one is produced.  On
    Windows this is the historical backslash behaviour; on POSIX a Windows
    flavoured script still resolves because '\\' becomes '/'. }
  for i := 1 to Length(Result) do
    if (Result[i] = '/') or (Result[i] = '\') then
      Result[i] := PSep;
  Result := Trim(Result);
end;

function PIsAbs(const p: TPMStr): boolean;
var
  s: TPMStr;
begin
  s := PUnify(p);
  if s = '' then
    exit(false);
{$IFDEF MSWINDOWS}
  if (Length(s) >= 2) and (s[2] = ':') then
    exit(true); // drive qualified
  if Copy(s, 1, 2) = '\\' then
    exit(true); // UNC
  if Copy(s, 1, 3) = '/\' then
    exit(true);
{$ELSE}
  { POSIX has one absolute form only.  PUnify already turned any '/' into PSep,
    so a single test covers both spellings. }
  if (s <> '') and (s[1] = PSep) then
    exit(true);
{$ENDIF}
  Result := false;
end;

function PVolumeOf(const p: TPMStr): TPMStr;
var
  s: TPMStr;
begin
  s := PUnify(p);
  Result := '';
  if (Length(s) >= 2) and (s[2] = ':') then
    exit(UpperCase(Copy(s, 1, 2)));
  if Copy(s, 1, 2) = '\\' then
    begin
      { UNC: volume identity is server + share. }
      Result := UpperCase(s);
      Result := Copy(Result, 1, Pos('\', Result, 3) - 1);
      exit;
    end;
end;

{ Splits an absolute path into volume + list of components.  A root path such
  as 'D:\' yields an empty component list. }
procedure SplitAbsPath(const p: TPMStr; var vol: TPMStr; var parts: TStringList);
var
  s, rest: TPMStr;
  i: integer;
begin
  s := PUnify(p);
  vol := PVolumeOf(s);
  if vol <> '' then
    rest := TrimLeft(Copy(s, Length(vol) + 1, MaxInt))
  else
    rest := s;
  while (rest <> '') and (rest[1] = PSep) do
    rest := Copy(rest, 2, MaxInt);
  parts.Clear;
  while rest <> '' do
    begin
      i := Pos(PSep, rest);
      if i = 0 then
        begin
          parts.Add(rest);
          rest := '';
        end
      else
        begin
          parts.Add(Copy(rest, 1, i - 1));
          rest := Copy(rest, i + 1, MaxInt);
        end;
    end;
  { Drop empty components produced by doubled separators. }
  for i := parts.Count - 1 downto 0 do
    if parts[i] = '' then
      parts.Delete(i);
end;

function ExeSuffix: TPMStr;
begin
  {$IFDEF MSWINDOWS}
  Result := '.exe';
  {$ELSE}
  Result := '';
  {$ENDIF}
end;

function PCombine(const baseDir, rel: TPMStr): TPMStr;
var
  b, r: TPMStr;
begin
  r := PUnify(rel);
  if PIsAbs(r) then
    exit(r);
  b := PUnify(baseDir);
  if b = '' then
    exit(r);
  if b[Length(b)] <> PSep then
    b := b + PSep;
  Result := b + r;
end;

function PAbsolute(const p: TPMStr): TPMStr;
var
  rooted: boolean;
  s, vol, cur: TPMStr;
  src, dst: TStringList;
  i: integer;
begin
  Result := '';
  s := PUnify(p);
  if s = '' then
    exit;
  if not PIsAbs(s) then
    begin
      cur := PUnify(GetCurrentDir);
      s := PCombine(cur, s);
    end;

  { Resolve '.', '..' and doubled separators textually.  Doing it by hand keeps
    the behaviour identical for local drives, mapped shares and UNC paths, and
    it never touches the file system (the target may not exist yet). }
  { Only POSIX needs this flag: there a rooted path is just a leading
    separator, while on Windows the volume carries the root.  Reading 'vol'
    here would be use of an uninitialised local, so test the text instead. }
  rooted := (s <> '') and (s[1] = PSep);
  src := TStringList.Create;
  dst := TStringList.Create;
  try
    vol := '';
    SplitAbsPath(s, vol, src);
    for i := 0 to src.Count - 1 do
      begin
        if src[i] = '.' then
          continue;
        if src[i] = '..' then
          begin
            if dst.Count > 0 then
              dst.Delete(dst.Count - 1);
            continue;
          end;
        dst.Add(src[i]);
      end;

    { A POSIX path has no volume, so the root is a bare leading separator.
      SplitAbsPath throws it away together with the volume split; put it back
      here or '/home/user/x' would come out as 'home/user/x'. }
    Result := vol;
    if (vol <> '') or rooted then
      Result := Result + PSep;
    for i := 0 to dst.Count - 1 do
      begin
        if i > 0 then
          Result := Result + PSep;
        Result := Result + dst[i];
      end;
    if (Result = '') and (vol = '') then
      Result := PSep;
  finally
    DisposeObject(src);
    DisposeObject(dst);
  end;
end;

function PRelative(const FromDir, ToPath: TPMStr): TPMStr;
var
  fv, tv: TPMStr;
  fp, tp: TStringList;
  i, common: integer;
  sb: TStringBuilder;
begin
  Result := '';
  fv := PVolumeOf(FromDir);
  tv := PVolumeOf(ToPath);
  { Different volumes: Windows has no relative form.  The caller drops the
    setting instead of writing an absolute path.  POSIX has no volumes at all,
    so both sides report '' and every pair stays comparable - that asymmetry is
    the only platform difference in this function. }
  if fv <> tv then
    exit('');
  if (fv = '') and (tv <> '') then
    exit('');
  if (fv <> '') and (tv = '') then
    exit('');

  fp := TStringList.Create;
  tp := TStringList.Create;
  sb := TStringBuilder.Create;
  try
    SplitAbsPath(FromDir, fv, fp);
    SplitAbsPath(ToPath, tv, tp);

    common := 0;
    while (common < fp.Count) and (common < tp.Count) do
      begin
        if not SameText(fp[common], tp[common]) then
          break;
        inc(common);
      end;

    for i := common to fp.Count - 1 do
      sb.Append('..' + PSep);
    for i := common to tp.Count - 1 do
      begin
        sb.Append(tp[i]);
        if i < tp.Count - 1 then
          sb.Append(PSep);
      end;

    Result := sb.ToString;
    { A target that is a volume root leaves a trailing separator behind (the
      '..\' steps are all there is).  Drop it so the value stays a plain
      relative folder. }
    while (Result <> '') and (Result[Length(Result)] = PSep) do
      Result := Copy(Result, 1, Length(Result) - 1);
    { The target *is* the from directory: express it as the current dir. }
    if Result = '' then
      Result := '.';
  finally
    DisposeObject(fp);
    DisposeObject(tp);
    DisposeObject(sb);
  end;
end;

function PRelativeDir(const FromDir, ToDir: TPMStr): TPMStr;
begin
  Result := PRelative(FromDir, ToDir);
end;

function PDisplay(const p: TPMStr): TPMStr;
var
  abs_, rel: TPMStr;
begin
  abs_ := PAbsolute(p);
  if abs_ = '' then
    exit('');
  rel := PRelative(PAbsolute(GetCurrentDir), abs_);
  if rel = '' then
    Result := abs_
  else if rel = '.' then
    Result := '.' + PSep
  else
    Result := '.' + PSep + rel;
end;

function PSameDir(const a, b: TPMStr): boolean;
var
  x, y: TPMStr;
begin
  x := PUnify(a);
  y := PUnify(b);
  while (x <> '') and (x[Length(x)] = PSep) and (Length(x) > MinRootLen) do
    x := Copy(x, 1, Length(x) - 1);
  while (y <> '') and (y[Length(y)] = PSep) and (Length(y) > MinRootLen) do
    y := Copy(y, 1, Length(y) - 1);
  Result := SameText(x, y);
end;

function PSwapExt(const fn, newExt: TPMStr): TPMStr;
var
  e: TPMStr;
begin
  e := newExt;
  if (e <> '') and (e[1] <> '.') then
    e := '.' + e;
  Result := ChangeFileExt(fn, e);
end;

function PFileName(const fn: TPMStr): TPMStr;
begin
  Result := ExtractFileName(PUnify(fn));
end;

function PParentDir(const fn: TPMStr): TPMStr;
var
  s: TPMStr;
begin
  s := PUnify(fn);
  Result := ExtractFileDir(s);
  { ExtractFileDir('d:\a') still returns 'd:\', which is what we want, but a
    bare drive has to keep its separator or PCombine would glue it wrongly. }
  if (Length(Result) = 2) and (Result[2] = ':') then
    Result := Result + PSep;
end;

{ ============================================================================
  misc
  ============================================================================ }

function StartsWithText(const s, prefix: TPMStr): boolean;
begin
  Result := (Length(s) >= Length(prefix)) and SameText(Copy(s, 1, Length(prefix)), prefix);
end;

function StrToBoolDef(const s: TPMStr; def: boolean): boolean;
var
  t: TPMStr;
begin
  t := LowerCase(Trim(s));
  if (t = 'on') or (t = 'true') or (t = 'yes') or (t = '1') or (t = 'enable') or (t = 'enabled') then
    exit(true);
  if (t = 'off') or (t = 'false') or (t = 'no') or (t = '0') or (t = 'disable') or (t = 'disabled') then
    exit(false);
  Result := def;
end;


{ ============================================================================
  host shell and text tail
  ============================================================================ }

function ShellExe: TPMStr;
begin
{$IFDEF MSWINDOWS}
  Result := GetEnvironmentVariable('ComSpec');
  if Result = '' then
    Result := 'cmd.exe';
{$ELSE}
  Result := '/bin/sh';
{$ENDIF}
end;

function ShellSwitch: TPMStr;
begin
{$IFDEF MSWINDOWS}
  Result := '/c';
{$ELSE}
  Result := '-c';
{$ENDIF}
end;

function ShellLine(const workDir, cmdLine: TPMStr): TPMStr;
begin
{$IFDEF MSWINDOWS}
  { "cd /d" because a build may be planned for another volume than the one the
    process starts on; "call" is added by the caller that needs rsvars.bat. }
  if workDir = '' then
    Result := cmdLine
  else
    Result := 'cd /d "' + workDir + '" && ' + cmdLine;
{$ELSE}
  if workDir = '' then
    Result := cmdLine
  else
    Result := 'cd "' + workDir + '" && ' + cmdLine;
{$ENDIF}
end;

function TailOfText(const s: TPMStr; count: integer): TPMStr;
var
  i, total, seen, startAt: integer;
begin
  Result := '';
  if (s = '') or (count < 1) then
    exit;
  total := 1;
  for i := 1 to Length(s) do
    if s[i] = #10 then
      inc(total);
  if total <= count then
    exit(s);
  { Position of the first character of line (total - count + 1). }
  seen := 0;
  startAt := 1;
  for i := 1 to Length(s) do
    if s[i] = #10 then
      begin
        inc(seen);
        if seen = total - count then
          begin
            startAt := i + 1;
            break;
          end;
      end;
  Result := Copy(s, startAt, MaxInt);
end;

function TickMs: Int64;
begin
  Result := Int64(GetTickCount64);
end;

end.
