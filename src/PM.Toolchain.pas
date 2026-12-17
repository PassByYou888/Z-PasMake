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
unit PM.Toolchain;

{ ============================================================================
  pascal_make_tool - toolchain discovery ("doctor").

  cmake begins by finding the C++ compiler; this tool begins by finding the
  Pascal ones.  No location is assumed, because a checkout has to work on a
  machine where Lazarus sits on C:\lazarus, on one where it sits elsewhere, and
  on one where only Delphi is installed.

  Detection order, cheapest first:
    1. environment variables (LAZARUS_DIR, FPC_DIR)
    2. the registry, which is where a Delphi installation registers itself
    3. PATH
    4. a two level scan of the fixed drive roots for a well known folder name

  The unit only reads: no directory is created, no environment variable is
  changed, nothing is executed that has side effects.  That is what makes it
  safe to call from the GUI at any moment.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Registry,{$ELSE}System.Win.Registry, Winapi.Windows,{$ENDIF}
  {$ENDIF}
  PM.Core, PM.PascalStrings,
  PM.Common;

const
  { A machine with more than eight Studios installed is not a case worth
    supporting; the report would be unreadable long before that. }
  MaxDelphiInstalls = 8;
  MaxDccPerInstall = 16;

type
  { One discovered tool.  Found is about the file, not about the version: a file
    that exists but cannot be asked anything still counts as found, and an empty
    Version is the hint that the probe produced nothing. }
  TPMTool = record
    Found: boolean;
    Path: TPMStr;
    Version: TPMStr;
    Note: TPMStr;
  end;

  { One command line compiler of one Delphi installation.  A modern Studio ships
    nine of them (Win32, Win64, macOS, iOS, Android, Linux), all living in the
    same bin folder and all reporting the same version number - which is exactly
    why "Delphi is installed" is not a useful statement and the report has to
    list them one by one. }
  TPMDcc = record
    FileName: TPMStr;
    Path: TPMStr;
    Version: TPMStr;
    Platform: TPMStr;
  end;

  { One Delphi installation as the registry describes it.  Machines with two
    Studio versions installed are common, so this is a list, not a singleton. }
  TPMDelphiInstall = record
    Version: TPMStr;
    RootDir: TPMStr;
    IdePath: TPMStr;
    BinDir: TPMStr;
    Rsvars: TPMStr;
    DccCount: integer;
    Dcc: array [0 .. MaxDccPerInstall - 1] of TPMDcc;
  end;

  TPMToolchain = class(TCore_Object)
  private
    FLazBuild: TPMTool;
    FLazarusIde: TPMTool;
    FFpc: TPMTool;
    FDelphiCompiler: TPMTool;
    FDelphiIde: TPMTool;
    FRsvars: TPMTool;
    FMsbuild: TPMTool;
    { Registry key name the Delphi compiler was found through, e.g. "37.0". }
    FDelphiVersion: TPMStr;
    { Everything the environment report needs beyond the seven tools above. }
    FFpcTarget: TPMStr;
    FFpcDate: TPMStr;
    FFpcConfig: TPMStr;
    FFpcUnits: TPMStr;
    FLazConfig: TPMStr;
    FLclUnits: TPMStr;
    FInstalls: array [0 .. MaxDelphiInstalls - 1] of TPMDelphiInstall;
    FInstallCount: integer;
    FHostName: TPMStr;
    FOsName: TPMStr;
    FOsBuild: TPMStr;
    FCpu: TPMStr;
    procedure DetectHost;
    { Free Pascal alone; runs before DetectLazarus, which may replace it with
      the copy that the IDE ships. }
    procedure DetectFpc;
    procedure DetectLazarus;
    procedure DetectDelphi;
    procedure DetectMsbuild;
    procedure CollectFpcDetails;
    { Appends one installation; silently ignores duplicates and overflow. }
    procedure AddInstall(const verName, idePath: TPMStr);
  public
    procedure Detect;
    function CanBuildLpi: boolean;
    function CanBuildDproj: boolean;
    function InstallCount: integer;
    function Install(index: integer): TPMDelphiInstall;

    property LazBuild: TPMTool read FLazBuild;
    property LazarusIde: TPMTool read FLazarusIde;
    property Fpc: TPMTool read FFpc;
    property DelphiCompiler: TPMTool read FDelphiCompiler;
    property DelphiIde: TPMTool read FDelphiIde;
    property Rsvars: TPMTool read FRsvars;
    property Msbuild: TPMTool read FMsbuild;
    property DelphiVersion: TPMStr read FDelphiVersion;
    property FpcTarget: TPMStr read FFpcTarget;
    property FpcDate: TPMStr read FFpcDate;
    property FpcConfig: TPMStr read FFpcConfig;
    property FpcUnits: TPMStr read FFpcUnits;
    property LazConfig: TPMStr read FLazConfig;
    property LclUnits: TPMStr read FLclUnits;
    property HostName: TPMStr read FHostName;
    property OsName: TPMStr read FOsName;
    property OsBuild: TPMStr read FOsBuild;
    property Cpu: TPMStr read FCpu;
  end;

{ Runs exe with args and returns everything it printed, stdout and stderr
  merged.  False means the process could not be started at all; a tool that
  starts and prints nothing is a success with empty text. }
function RunCapture(const exe: TPMStr; const args: array of TPMStr; out text: TPMStr): boolean;

{ Same as RunCapture plus the process exit code, which is what a build driver
  has to trust: a compiler that only prints a warning exits with 0, and a link
  error can arrive with an empty stdout.  exitCode is -1 when the process could
  not be started at all. }
function RunCaptureEx(const exe: TPMStr; const args: array of TPMStr;
  out text: TPMStr; out exitCode: integer): boolean;

{ First line of s, CR stripped and trimmed. }
function FirstLineOf(const s: TPMStr): TPMStr;

implementation

uses
  PM.Spawn;

const
{$IFDEF MSWINDOWS}
  ScanRoots: array [0 .. 3] of string = ('C:\', 'D:\', 'E:\', 'F:\');
{$ELSE}
  { POSIX has one tree, so one root is enough.  A trailing separator is
    required because the probes append '*'. }
  ScanRoots: array [0 .. 0] of string = ('/');
{$ENDIF}
  { Where a Delphi Studio install always lands; the version folder varies. }
  StudioPattern = 'Program Files (x86)\Embarcadero\Studio\';

{ Forward declarations: the helpers below are used by functions that appear
  earlier in the file, and none of them is worth exporting.

  The trailing "forward;" is mandatory here, not cosmetic.  With the keyword
  omitted, FPC 3.2.2 in Delphi mode accepts the declaration but then misreads
  the next "procedure TSomeClass.Method;" as a plain nested procedure name and
  aborts with Syntax error, ";" expected but "." found - at the dot.  The error
  points at an innocent line, so keep the keyword and stay out of that hole. }
function TrimT(const s: TPMStr): TPMStr; forward;
function LowerT(const s: TPMStr): TPMStr; forward;
function PosT(const sub, s: TPMStr): integer; forward;
function CopyT(const s: TPMStr; index, count: integer): TPMStr; forward;
{ "Compiler date      : 2026/06/06" -> "2026/06/06": the value that follows the
  colon of the first line that starts with key.  Used for the "fpc -i" banner,
  which is the only place the compiler build date is printed. }
{ "x86_64/win64" -> "x86_64-win64": fpc prints the pair with a slash, Lazarus
  and the units folder use a dash.  Empty in, empty out. }
function FpcDirSuffix(const target: TPMStr): TPMStr; forward;

function InfoValue(const text, key: TPMStr): TPMStr; forward;
{ "dccosxarm64.exe" -> "macOS arm64".  Unknown names keep the bare file name so
  a future compiler shows up in the report instead of disappearing silently. }
function DccPlatformOf(const fileName: TPMStr): TPMStr; forward;

function FirstLineOf(const s: TPMStr): TPMStr;
var
  i: integer;
  line: TPMStr;
begin
  { Everything here is a hand written loop on purpose.  FPC declares Pos, Copy
    and LowerCase on AnsiString, so calling them with a UnicodeString silently
    round trips through the system code page and the compiler warns about data
    loss - which is exactly the class of bug that bites on a machine whose
    folders carry Chinese names.  Character loops never convert anything. }
  line := '';
  for i := 1 to Length(s) do
    begin
      if s[i] = #10 then
        break;
      if s[i] <> #13 then
        line := line + s[i];
    end;
  Result := TrimT(line);
end;

function TrimT(const s: TPMStr): TPMStr;
var
  a, b: integer;
begin
  a := 1;
  b := Length(s);
  while (a <= b) and (s[a] in [' ', #9, #13, #10]) do
    inc(a);
  while (b >= a) and (s[b] in [' ', #9, #13, #10]) do
    dec(b);
  Result := '';
  while a <= b do
    begin
      Result := Result + s[a];
      inc(a);
    end;
end;

{ ASCII only lower casing: enough for file names, option words and compiler
  banners, and it leaves every other character bit for bit untouched. }
function LowerT(const s: TPMStr): TPMStr;
var
  i: integer;
  c: WideChar;
begin
  Result := '';
  for i := 1 to Length(s) do
    begin
      c := s[i];
      if (c >= 'A') and (c <= 'Z') then
        c := WideChar(Ord(c) + 32);
      Result := Result + c;
    end;
end;

function PosT(const sub, s: TPMStr): integer;
var
  i, j, n, m: integer;
begin
  Result := 0;
  n := Length(s);
  m := Length(sub);
  if m = 0 then
    exit;
  i := 1;
  while i + m - 1 <= n do
    begin
      j := 1;
      while (j <= m) and (s[i + j - 1] = sub[j]) do
        inc(j);
      if j > m then
        exit(i);
      inc(i);
    end;
end;

function CopyT(const s: TPMStr; index, count: integer): TPMStr;
var
  i, last: integer;
begin
  Result := '';
  if count <= 0 then
    exit;
  last := index + count - 1;
  if last > Length(s) then
    last := Length(s);
  i := index;
  while i <= last do
    begin
      Result := Result + s[i];
      inc(i);
    end;
end;

function FpcDirSuffix(const target: TPMStr): TPMStr;
var
  i: integer;
  c: WideChar;
begin
  Result := '';
  for i := 1 to Length(target) do
    begin
      c := target[i];
      if c = '/' then
        c := '-';
      Result := Result + c;
    end;
end;

function InfoValue(const text, key: TPMStr): TPMStr;
var
  i, n, start: integer;
  line, lowKey: TPMStr;
begin
  Result := '';
  lowKey := LowerT(key);
  n := Length(text);
  i := 1;
  while i <= n do
    begin
      { cut one line }
      line := '';
      while (i <= n) and (text[i] <> #10) do
        begin
          if text[i] <> #13 then
            line := line + text[i];
          inc(i);
        end;
      inc(i);
      if PosT(lowKey, LowerT(line)) = 1 then
        begin
          start := 1;
          while (start <= Length(line)) and (line[start] <> ':') do
            inc(start);
          if start <= Length(line) then
            Result := TrimT(CopyT(line, start + 1, Length(line) - start));
          exit;
        end;
    end;
end;

function DccPlatformOf(const fileName: TPMStr): TPMStr;
var
  n: TPMStr;
begin
  n := LowerT(fileName);
  Result := '';
  if n = 'dcc32.exe' then
    Result := 'Win32'
  else if n = 'dcc64.exe' then
    Result := 'Win64'
  else if n = 'dccosx64.exe' then
    Result := 'macOS x64'
  else if n = 'dccosxarm64.exe' then
    Result := 'macOS arm64'
  else if n = 'dcciosarm64.exe' then
    Result := 'iOS arm64'
  else if n = 'dcciossimarm64.exe' then
    Result := 'iOS sim arm64'
  else if n = 'dccaarm.exe' then
    Result := 'Android arm32'
  else if n = 'dccaarm64.exe' then
    Result := 'Android arm64'
  else if n = 'dcclinux64.exe' then
    Result := 'Linux x64'
  else if n = 'dcclinuxarm64.exe' then
    Result := 'Linux arm64';
  if Result = '' then
    Result := fileName;
end;

{ "37.0" -> 37, "2022" -> 2022, "abc" -> 0.  Used to compare two registry key
  names numerically; comparing the strings would put "9.0" above "37.0". }
function KeyNumOf(const s: TPMStr): integer;
var
  i, v: integer;
begin
  v := 0;
  i := 1;
  while (i <= Length(s)) and (s[i] in ['0' .. '9']) do
    begin
      v := v * 10 + (Ord(s[i]) - Ord('0'));
      inc(i);
    end;
  Result := v;
end;

function StripQuotes(const s: TPMStr): TPMStr;
var
  i: integer;
begin
  Result := '';
  for i := 1 to Length(s) do
    if s[i] <> '"' then
      Result := Result + s[i];
end;

{ "Embarcadero Delphi for Win64 compiler version 37.0" -> "37.0".
  The word is matched case insensitively and the digits are taken verbatim, so
  the same helper works for any compiler that phrases its banner this way. }
function VersionAfterWord(const s, word: TPMStr): TPMStr;
var
  p, i, n: integer;
  lowS, lowW: TPMStr;
begin
  Result := '';
  lowS := LowerT(s);
  lowW := LowerT(word);
  p := PosT(lowW, lowS);
  if p <= 0 then
    exit;
  p := p + Length(lowW);
  n := Length(s);
  while (p <= n) and ((s[p] = ' ') or (s[p] = ':') or (s[p] = #9)) do
    inc(p);
  i := p;
  while (i <= n) and (s[i] in ['0' .. '9', '.']) do
    inc(i);
  Result := CopyT(s, p, i - p);
end;

function RunCaptureEx(const exe: TPMStr; const args: array of TPMStr;
  out text: TPMStr; out exitCode: integer): boolean;
begin
  { The process plumbing lives in PM.Spawn: TProcess on FPC, CreateProcess on
    Delphi.  Everything above this point only knows the two-function contract. }
  Result := SpawnCapture(exe, args, text, exitCode);
end;

function RunCapture(const exe: TPMStr; const args: array of TPMStr; out text: TPMStr): boolean;
var
  code: integer;
begin
  Result := RunCaptureEx(exe, args, text, code);
end;

{ Joins a directory and a file name with the host separator, never doubting the
  trailing one.  Used instead of string concatenation so the POSIX port does not
  need a second copy of every probe. }
function JoinPath(const dir, name: TPMStr): TPMStr;
begin
  if dir = '' then
    exit(name);
  if dir[Length(dir)] = PSep then
    Result := dir + name
  else
    Result := dir + PSep + name;
end;

function OnPath(const exeName: TPMStr): TPMStr;
const
{$IFDEF MSWINDOWS}
  EnvPathSep = ';';
{$ELSE}
  EnvPathSep = ':';
{$ENDIF}
var
  rest, item, cand: TPMStr;
  p, k: integer;
  names: array [0 .. 1] of TPMStr;
begin
  Result := '';
  rest := GetEnvironmentVariable('PATH');
  { Windows separates PATH entries with ';', POSIX with ':'.  FPC's SysUtils
    names that constant PathSeparator, Delphi does not have it, so it is spelled
    out per host here. }
  while rest <> '' do
    begin
      p := Pos(EnvPathSep, rest);
      if p > 0 then
        begin
          item := Copy(rest, 1, p - 1);
          rest := Copy(rest, p + 1, MaxInt);
        end
      else
        begin
          item := rest;
          rest := '';
        end;
      item := Trim(item);
      item := StripQuotes(item);
      { Strip trailing separators, but never the only one: '/' is a legal (if
        unwise) PATH entry and must stay one character. }
      while (Length(item) > 1) and (item[Length(item)] = PSep) do
        SetLength(item, Length(item) - 1);
      if item = '' then
        continue;
      { Both spellings are tried: a caller may pass "fpc" or "fpc.exe" and a
        Windows PATH entry answers only to the latter. }
      names[0] := exeName;
      names[1] := exeName + '.exe';
      for k := low(names) to high(names) do
        begin
          cand := JoinPath(item, names[k]);
          if FileExists(cand) then
            exit(cand);
        end;
    end;
end;

{ <lazDir>/fpc/<ver>/bin/<cpu-os>/fpc - the copy the IDE itself uses, which is
  the one that must match the LCL units we are going to build against. }
function FpcUnderLazarus(const lazDir: TPMStr): TPMStr;
var
  fpcRoot, verDir: TPMStr;
  sr1, sr2: TSearchRec;
begin
  Result := '';
  fpcRoot := JoinPath(lazDir, 'fpc');
  if not DirectoryExists(fpcRoot) then
    exit;
  if FindFirst(JoinPath(fpcRoot, '*'), faDirectory, sr1) <> 0 then
    exit;
  try
    repeat
      if ((sr1.Attr and faDirectory) <> 0) and (sr1.Name <> '.') and (sr1.Name <> '..') then
        begin
          verDir := JoinPath(JoinPath(fpcRoot, sr1.Name), 'bin');
          if DirectoryExists(verDir) and (FindFirst(JoinPath(verDir, '*'), faDirectory, sr2) = 0) then
            try
              repeat
                if ((sr2.Attr and faDirectory) <> 0) and (sr2.Name <> '.') and (sr2.Name <> '..') then
                  if FileExists(JoinPath(JoinPath(verDir, sr2.Name), 'fpc' + ExeSuffix)) then
                    begin
                      Result := JoinPath(JoinPath(verDir, sr2.Name), 'fpc' + ExeSuffix);
                      break;
                    end;
              until (Result <> '') or (FindNext(sr2) <> 0);
            finally
              SysUtils.FindClose(sr2);
            end;
        end;
    until (Result <> '') or (FindNext(sr1) <> 0);
  finally
    SysUtils.FindClose(sr1);
  end;
end;

{ Free Pascal on its own, without any IDE.  This is a separate step because a
  Linux or macOS box very often has fpc and no Lazarus at all, and reporting
  "FPC not found" there would simply be untrue.  Order: FPC_DIR, PATH, the
  platforms' usual prefixes.  A loader under a Lazarus tree is preferred later,
  in DetectLazarus, because that copy is guaranteed to match the LCL units. }
procedure TPMToolchain.DetectFpc;
{ The "const" keyword lives inside the conditional on purpose: Windows has no
  such layout, and an empty const section followed by "var" is a syntax error -
  which is exactly how this file first failed to compile on Windows. }
{$IFNDEF MSWINDOWS}
const
  PosixFpc: array [0 .. 4] of string = ('/usr/bin', '/usr/local/bin',
    '/opt/fpc/bin', '/opt/freepascal/bin', '/usr/lib/fpc/bin');
{$ENDIF}
var
  tmp: TPMStr;
  exe: TPMStr;
{$IFNDEF MSWINDOWS}
  i: integer;
{$ENDIF}
begin
  FFpc.Found := false;
  FFpc.Path := '';
  FFpc.Version := '';
  FFpc.Note := '';
  FFpcTarget := '';
  FFpcDate := '';
  FFpcConfig := '';
  FFpcUnits := '';

  exe := 'fpc' + ExeSuffix;
  tmp := Trim(GetEnvironmentVariable('FPC_DIR'));
  if (tmp <> '') and FileExists(JoinPath(tmp, exe)) then
    FFpc.Path := JoinPath(tmp, exe)
  else
    FFpc.Path := OnPath(exe);
{$IFNDEF MSWINDOWS}
  if FFpc.Path = '' then
    for i := low(PosixFpc) to high(PosixFpc) do
      if FileExists(JoinPath(PosixFpc[i], exe)) then
        begin
          FFpc.Path := JoinPath(PosixFpc[i], exe);
          break;
        end;
{$ENDIF}
  if FFpc.Path = '' then
    exit;

  FFpc.Found := true;
  if RunCapture(FFpc.Path, ['-iV'], tmp) then
    FFpc.Version := FirstLineOf(tmp);
  if RunCapture(FFpc.Path, ['-iTP'], tmp) then
    FFpc.Note := FirstLineOf(tmp);
  if RunCapture(FFpc.Path, ['-iTO'], tmp) then
    begin
      if FFpc.Note <> '' then
        FFpc.Note := FFpc.Note + '/';
      FFpc.Note := FFpc.Note + FirstLineOf(tmp);
    end;
end;

procedure TPMToolchain.DetectLazarus;
var
  lazDir, probe, tmp, exe: TPMStr;
  sr: TSearchRec;
  i: integer;
begin
  FLazBuild.Found := false;
  FLazBuild.Path := '';
  FLazBuild.Version := '';
  FLazarusIde.Found := false;
  FLazarusIde.Path := '';
  FLazConfig := '';
  FLclUnits := '';

  exe := 'lazbuild' + ExeSuffix;
  { 1. environment, 2. PATH, 3. <root>/lazarus, 4. any root folder named like it }
  lazDir := Trim(GetEnvironmentVariable('LAZARUS_DIR'));
  probe := '';
  if lazDir <> '' then
    begin
      if FileExists(JoinPath(lazDir, exe)) then
        probe := JoinPath(lazDir, exe)
      else if FileExists(JoinPath(JoinPath(lazDir, 'lazarus'), exe)) then
        probe := JoinPath(JoinPath(lazDir, 'lazarus'), exe);
    end;
  if probe = '' then
    probe := OnPath(exe);
  if probe = '' then
    for i := low(ScanRoots) to high(ScanRoots) do
      if FileExists(JoinPath(JoinPath(ScanRoots[i], 'lazarus'), exe)) then
        begin
          probe := JoinPath(JoinPath(ScanRoots[i], 'lazarus'), exe);
          break;
        end;
  if probe = '' then
    for i := low(ScanRoots) to high(ScanRoots) do
      begin
        if FindFirst(JoinPath(ScanRoots[i], '*'), faDirectory, sr) <> 0 then
          continue;
        try
          repeat
            if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') and
               (Pos('lazarus', LowerT(sr.Name)) > 0) and
               FileExists(JoinPath(JoinPath(ScanRoots[i], sr.Name), exe)) then
              begin
                probe := JoinPath(JoinPath(ScanRoots[i], sr.Name), exe);
                break;
              end;
          until (probe <> '') or (FindNext(sr) <> 0);
        finally
          SysUtils.FindClose(sr);
        end;
        if probe <> '' then
          break;
      end;

  if probe = '' then
    exit;

  FLazBuild.Found := true;
  FLazBuild.Path := probe;
  if RunCapture(probe, ['--version'], tmp) then
    FLazBuild.Version := FirstLineOf(tmp);

  lazDir := ExtractFileDir(probe);
  if FileExists(JoinPath(lazDir, 'lazarus.exe')) then
    FLazarusIde.Path := JoinPath(lazDir, 'lazarus.exe')
  else if FileExists(JoinPath(lazDir, 'startlazarus.exe')) then
    FLazarusIde.Path := JoinPath(lazDir, 'startlazarus.exe');
  FLazarusIde.Found := FLazarusIde.Path <> '';
  if FLazarusIde.Found then
    FLazarusIde.Note := 'ide';
  if FLazBuild.Version <> '' then
    FLazBuild.Note := 'lazbuild';

  { The IDE ships its own compiler; it must win over whatever DetectFpc found,
    because only that copy is guaranteed to see the LCL units we link against. }
  tmp := FpcUnderLazarus(lazDir);
  if (tmp <> '') and DirectoryExists(lazDir) then
    begin
      FFpc.Path := tmp;
      FFpc.Found := true;
      FFpc.Version := '';
      if RunCapture(tmp, ['-iV'], probe) then
        FFpc.Version := FirstLineOf(probe);
    end;

  { <lazDir>/lcl/units/<cpu-os> is where the IDE keeps the compiled LCL; its
    presence is what tells a user whether a GUI project can even link.  The
    folder uses a dash, the compiler prints the pair with a slash. }
  tmp := FpcDirSuffix(FFpc.Note);
  if tmp <> '' then
    begin
      tmp := JoinPath(JoinPath(JoinPath(ExtractFileDir(FLazBuild.Path), 'lcl'), 'units'), tmp);
      if DirectoryExists(tmp) then
        FLclUnits := tmp;
    end;

  tmp := Trim(GetEnvironmentVariable('LOCALAPPDATA'));
  if (tmp <> '') and DirectoryExists(JoinPath(tmp, 'lazarus')) then
    FLazConfig := JoinPath(tmp, 'lazarus');
end;


{ Everything "fpc -i" and the folder layout can tell about the compiler itself;
  the report prints it verbatim so a forum reader can compare versions without
  asking a second question. }
procedure TPMToolchain.CollectFpcDetails;
var
  text, base, cfg, unitsDir, target: TPMStr;
begin
  if not FFpc.Found then
    exit;
  FFpcTarget := FFpc.Note;
  if RunCapture(FFpc.Path, ['-i'], text) then
    FFpcDate := InfoValue(text, 'compiler date');
  target := FFpcTarget;
  if (target = '') and RunCapture(FFpc.Path, ['-iTP'], text) then
    begin
      target := FirstLineOf(text);
      FFpcTarget := target;
    end;
  cfg := JoinPath(ExtractFileDir(FFpc.Path), 'fpc.cfg');
  if not FileExists(cfg) then
    begin
      { <fpc root>\bin\<cpu-os>\fpc.cfg is the normal place; older layouts keep a
        single copy in \bin. }
      base := ExtractFileDir(ExtractFileDir(FFpc.Path));
      if FileExists(JoinPath(base, 'fpc.cfg')) then
        cfg := JoinPath(base, 'fpc.cfg');
    end;
{$IFNDEF MSWINDOWS}
  if not FileExists(cfg) then
    begin
      { A distro packaged FPC keeps the single global config here and the
        compiler finds the units through it; the report has to name the same
        file or a user cannot compare two machines. }
      if FileExists('/etc/fpc.cfg') then
        cfg := '/etc/fpc.cfg';
    end;
{$ENDIF}
  if FileExists(cfg) then
    FFpcConfig := cfg;
  base := ExtractFileDir(ExtractFileDir(ExtractFileDir(FFpc.Path)));
  if target <> '' then
    begin
      unitsDir := JoinPath(JoinPath(base, 'units'), FpcDirSuffix(target));
      if DirectoryExists(unitsDir) then
        FFpcUnits := unitsDir;
    end;
end;

{$IFDEF MSWINDOWS}
{ Collects every BDS sub-key under one hive as "version=appPath" lines.  Both
  the 64 bit view and the redirected WOW6432Node view are probed: a 64 bit
  process sees the second one only through its explicit name, and which view a
  Studio registers in depends on how it was installed. }
procedure DelphiAppListUnderRoot(root: HKEY; list: TStringList);
const
  Paths: array [0 .. 1] of string = ('SOFTWARE\Embarcadero\BDS',
    'SOFTWARE\WOW6432Node\Embarcadero\BDS');
var
  reg: TRegistry;
  names: TStringList;
  j, k: integer;
begin
  reg := TRegistry.Create(KEY_READ);
  try
    reg.RootKey := root;
    for k := low(Paths) to high(Paths) do
      begin
        if not reg.OpenKeyReadOnly(Paths[k]) then
          continue;
        names := TStringList.Create;
        try
          reg.GetKeyNames(names);
          for j := 0 to names.Count - 1 do
            if reg.OpenKeyReadOnly(Paths[k] + '\' + names[j]) then
              begin
                if reg.ValueExists('App') then
                  list.Add(names[j] + '=' + reg.ReadString('App'));
                reg.CloseKey;
              end;
        finally
          DisposeObject(names);
        end;
        reg.CloseKey;
      end;
  finally
    DisposeObject(reg);
  end;
end;
{$ENDIF}

{ Adds one installation: folder layout, rsvars, and one probe per dcc*.exe.
  Probing nine compilers costs about a second once per process; that is the
  price of printing "dccosx64 37.0 macOS x64" instead of a guess. }
procedure TPMToolchain.AddInstall(const verName, idePath: TPMStr);
var
  inst: ^TPMDelphiInstall;
  binDir, exe, text, ver: TPMStr;
  sr: TSearchRec;
  i: integer;
begin
  if (idePath = '') or (FInstallCount >= MaxDelphiInstalls) then
    exit;
  binDir := ExtractFileDir(idePath);
  if not DirectoryExists(binDir) then
    exit;
  for i := 0 to FInstallCount - 1 do
    if (verName <> '') and (LowerT(FInstalls[i].Version) = LowerT(verName)) then
      exit;
  inst := @FInstalls[FInstallCount];
  inst^.Version := verName;
  inst^.BinDir := binDir;
  inst^.RootDir := ExtractFileDir(binDir);
  inst^.IdePath := idePath;
  inst^.Rsvars := '';
  if FileExists(binDir + '\rsvars.bat') then
    inst^.Rsvars := binDir + '\rsvars.bat';
  inst^.DccCount := 0;
  if FindFirst(binDir + '\dcc*.exe', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Attr and faDirectory) = 0 then
          begin
            if inst^.DccCount >= MaxDccPerInstall then
              break;
            exe := binDir + '\' + sr.Name;
            inst^.Dcc[inst^.DccCount].FileName := sr.Name;
            inst^.Dcc[inst^.DccCount].Path := exe;
            inst^.Dcc[inst^.DccCount].Platform := DccPlatformOf(sr.Name);
            ver := '';
            if RunCapture(exe, [], text) then
              begin
                ver := VersionAfterWord(text, 'compiler version');
                if ver = '' then
                  ver := VersionAfterWord(text, 'version');
              end;
            inst^.Dcc[inst^.DccCount].Version := ver;
            inc(inst^.DccCount);
          end;
      until FindNext(sr) <> 0;
    finally
      SysUtils.FindClose(sr);
    end;
  inc(FInstallCount);
end;

procedure TPMToolchain.DetectDelphi;
var
  appPath, binDir, text, ver: TPMStr;
  sr: TSearchRec;
  i, best, bestNum: integer;
  apps: TStringList;
  line: TPMStr;
  p: integer;
begin
  FDelphiCompiler.Found := false;
  FDelphiCompiler.Path := '';
  FDelphiCompiler.Version := '';
  FDelphiIde.Found := false;
  FDelphiIde.Path := '';
  FRsvars.Found := false;
  FRsvars.Path := '';
  FDelphiVersion := '';
  FInstallCount := 0;

  {$IFDEF MSWINDOWS}
  apps := TStringList.Create;
  try
    DelphiAppListUnderRoot(HKEY_LOCAL_MACHINE, apps);
    DelphiAppListUnderRoot(HKEY_CURRENT_USER, apps);
    for i := 0 to apps.Count - 1 do
      begin
        line := TPMStr(apps[i]);
        p := Pos('=', line);
        if p > 1 then
          AddInstall(CopyT(line, 1, p - 1), CopyT(line, p + 1, Length(line) - p));
      end;
  finally
    DisposeObject(apps);
  end;
  {$ENDIF}

  { No registry (a copied install, a machine where the IDE was never started):
    fall back to the well known Studio folder. }
  if FInstallCount = 0 then
    for i := low(ScanRoots) to high(ScanRoots) do
      begin
        if FindFirst(ScanRoots[i] + StudioPattern + '*', faDirectory, sr) <> 0 then
          continue;
        try
          repeat
            if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') and
               FileExists(ScanRoots[i] + StudioPattern + sr.Name + '\bin\bds.exe') then
              AddInstall(sr.Name, ScanRoots[i] + StudioPattern + sr.Name + '\bin\bds.exe')
          until FindNext(sr) <> 0;
        finally
          SysUtils.FindClose(sr);
        end;
        if FInstallCount > 0 then
          break;
      end;

  { Only a command line compiler on PATH: accept it, the IDE is optional. }
  if FInstallCount = 0 then
    begin
      binDir := ExtractFileDir(OnPath('dcc64.exe'));
      if binDir = '' then
        exit;
      AddInstall('', binDir + '\dcc64.exe');
      if FInstallCount = 0 then
        exit;
    end;

  { The newest installation is what a plain "pmmake --build" uses, which is the
    same choice the IDE launcher makes. }
  best := 0;
  bestNum := -1;
  for i := 0 to FInstallCount - 1 do
    begin
      if (FInstalls[i].Version = '') then
        begin
          if bestNum < 0 then
            best := i;
          continue;
        end;
      if KeyNumOf(FInstalls[i].Version) > bestNum then
        begin
          bestNum := KeyNumOf(FInstalls[i].Version);
          best := i;
        end;
    end;

  FDelphiVersion := FInstalls[best].Version;
  FDelphiIde.Path := FInstalls[best].IdePath;
  FDelphiIde.Found := FileExists(FDelphiIde.Path);
  if FDelphiIde.Found then
    FDelphiIde.Note := 'ide';
  FRsvars.Path := FInstalls[best].Rsvars;
  FRsvars.Found := FRsvars.Path <> '';
  if FRsvars.Found then
    FRsvars.Note := 'vs env';

  { dcc64 is the Windows 64 bit compiler the build driver defaults to; dcc32 is
    the fallback for a machine that only installed the 32 bit personality. }
  appPath := '';
  for i := 0 to FInstalls[best].DccCount - 1 do
    if LowerT(FInstalls[best].Dcc[i].FileName) = 'dcc64.exe' then
      begin
        appPath := FInstalls[best].Dcc[i].Path;
        ver := FInstalls[best].Dcc[i].Version;
        break;
      end;
  if appPath = '' then
    for i := 0 to FInstalls[best].DccCount - 1 do
      if LowerT(FInstalls[best].Dcc[i].FileName) = 'dcc32.exe' then
        begin
          appPath := FInstalls[best].Dcc[i].Path;
          ver := FInstalls[best].Dcc[i].Version;
          break;
        end;
  if appPath = '' then
    exit;
  FDelphiCompiler.Found := true;
  FDelphiCompiler.Path := appPath;
  FDelphiCompiler.Version := ver;
  FDelphiCompiler.Note := FDelphiVersion;
  if ver = '' then
    if RunCapture(appPath, [], text) then
      begin
        ver := VersionAfterWord(text, 'compiler version');
        if ver = '' then
          ver := VersionAfterWord(text, 'version');
        FDelphiCompiler.Version := ver;
      end;
end;

function TPMToolchain.InstallCount: integer;
begin
  Result := FInstallCount;
end;

function TPMToolchain.Install(index: integer): TPMDelphiInstall;
begin
  if (index >= 0) and (index < FInstallCount) then
    Result := FInstalls[index]
  else
    begin
      Result.Version := '';
      Result.RootDir := '';
      Result.IdePath := '';
      Result.BinDir := '';
      Result.Rsvars := '';
      Result.DccCount := 0;
    end;
end;

{ Host identity.  The report is meant to be pasted into a forum thread, so it has
  to say which Windows build and which CPU it was produced on. }
{$IFNDEF MSWINDOWS}
{ Reads one KEY=value line out of /etc/os-release.  Kept tiny on purpose: the
  report needs the distribution name and nothing else, and a full parser here
  would be more code than the whole host section. }
function OsReleaseValue(const key: TPMStr): TPMStr;
var
  lines: TStringList;
  i, p: integer;
  line, k: TPMStr;
begin
  Result := '';
  if not FileExists('/etc/os-release') then
    exit;
  lines := TStringList.Create;
  try
    try
      lines.LoadFromFile('/etc/os-release');
    except
      exit;
    end;
    for i := 0 to lines.Count - 1 do
      begin
        line := TPMStr(lines[i]);
        p := Pos('=', line);
        if p <= 1 then
          continue;
        k := Copy(line, 1, p - 1);
        if k <> key then
          continue;
        line := Copy(line, p + 1, Length(line) - p);
        line := Trim(line);
        if (line <> '') and (line[1] = '"') then
          line := Copy(line, 2, Length(line) - 2);
        exit(line);
      end;
  finally
    DisposeObject(lines);
  end;
end;
{$ENDIF}

procedure TPMToolchain.DetectHost;
{$IFDEF MSWINDOWS}
var
  reg: TRegistry;
  product, displ, build: TPMStr;
{$ELSE}
var
  lsb: TPMStr;
{$ENDIF}
begin
  FHostName := Trim(GetEnvironmentVariable('COMPUTERNAME'));
  FCpu := Trim(GetEnvironmentVariable('PROCESSOR_ARCHITECTURE'));
  if FCpu = 'AMD64' then
    FCpu := 'x86_64'
  else if FCpu = 'x86' then
    FCpu := 'i386';
  FOsName := '';
  FOsBuild := '';
  {$IFDEF MSWINDOWS}
  reg := TRegistry.Create(KEY_READ);
  try
    reg.RootKey := HKEY_LOCAL_MACHINE;
    if reg.OpenKeyReadOnly('SOFTWARE\Microsoft\Windows NT\CurrentVersion') then
      begin
        product := '';
        displ := '';
        build := '';
        if reg.ValueExists('ProductName') then
          product := reg.ReadString('ProductName');
        if reg.ValueExists('DisplayVersion') then
          displ := reg.ReadString('DisplayVersion');
        if reg.ValueExists('CurrentBuildNumber') then
          build := reg.ReadString('CurrentBuildNumber');
        FOsName := product;
        if displ <> '' then
          FOsName := FOsName + ' ' + displ;
        FOsBuild := build;
        reg.CloseKey;
      end;
  finally
    DisposeObject(reg);
  end;
  {$ELSE}
  { /etc/os-release is the one file every modern Linux distribution agrees on.
    PRETTY_NAME is quoted, so the quotes are stripped; the kernel release goes
    into the build line, exactly where a Windows build number would sit. }
  FOsName := OsReleaseValue('PRETTY_NAME');
  if FOsName = '' then
    FOsName := 'POSIX host';
  lsb := '';
  if RunCapture('uname', ['-r'], lsb) then
    FOsBuild := FirstLineOf(lsb);
  if RunCapture('uname', ['-m'], lsb) then
    begin
      lsb := FirstLineOf(lsb);
      if lsb <> '' then
        FCpu := lsb;
    end;
  {$ENDIF}
end;

procedure TPMToolchain.DetectMsbuild;
var
  root, edition: TPMStr;
  sr: TSearchRec;
begin
  FMsbuild.Found := false;
  FMsbuild.Path := '';
  FMsbuild.Version := '';
  FMsbuild.Note := '';

  root := OnPath('msbuild.exe');
  if root = '' then
    begin
      edition := 'C:\Program Files\Microsoft Visual Studio\2022';
      if DirectoryExists(edition) and (FindFirst(edition + '\*', faDirectory, sr) = 0) then
        try
          repeat
            if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
              if FileExists(edition + '\' + sr.Name + '\MSBuild\Current\Bin\MSBuild.exe') then
                begin
                  root := edition + '\' + sr.Name + '\MSBuild\Current\Bin\MSBuild.exe';
                  break;
                end;
          until FindNext(sr) <> 0;
        finally
          SysUtils.FindClose(sr);
        end;
    end;
  if root = '' then
    exit;

  FMsbuild.Found := true;
  FMsbuild.Path := root;
  if RunCapture(root, ['-version', '-nologo'], edition) then
    FMsbuild.Version := FirstLineOf(edition);
end;

procedure TPMToolchain.Detect;
begin
  DetectHost;
  DetectFpc;
  DetectLazarus;
  DetectDelphi;
  DetectMsbuild;
  { Runs last: DetectLazarus may have swapped in the IDE's own compiler, and the
    details belong to whichever path ends up being used for a build. }
  CollectFpcDetails;
end;

function TPMToolchain.CanBuildLpi: boolean;
begin
  Result := FLazBuild.Found and FFpc.Found;
end;

function TPMToolchain.CanBuildDproj: boolean;
begin
  Result := FDelphiCompiler.Found and FRsvars.Found;
end;

end.
