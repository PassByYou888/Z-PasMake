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
unit PM.Tree;

{ ============================================================================
  pascal_make_tool - build every project file under a directory, in parallel.

  This is the answer to "the tree is already there, just compile it": no script,
  no generation, one command that walks a directory, finds every .lpi and
  .dproj and starts the compilers side by side.

    pmmake --build-tree=D:\work --jobs=8 --mode=Release

  What the unit has to get right, and why:

    * The command line for a project file must be the same one the script
      driven path produces.  Both come from PM.Build (LazBuildCommand /
      MsBuildCommand); a tree build that drifted from "--build" would be a
      second, quietly different make.
    * A .lpi or .dproj already knows its own defaults.  The requested mode is
      checked against what the file declares, because lazbuild silently builds
      the default mode when the name is unknown and msbuild fails with a
      message about $(Config) that reads like a corrupted project.  When the
      requested mode is absent the file's own default is used and a warning is
      printed - the same policy PM.Build.ResolveMode applies to a model.
    * Platform is taken from the .dproj as well: a project that only targets
      Win32 must not be handed /p:Platform=Win64.
    * Nothing is written except, on request, one log file per job.  The bulk
      build must not leave scratch state in the user's tree.

  The directory walk skips the same names PM.Parser skips for 'discover'
  (.git, __history, dcu, build, bin ...): output folders hold no project file
  anyone wants twice.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Toolchain, PM.Build, PM.Jobs;

type
  TPMTreeOptions = record
    Root: TPMStr;
    { Empty means "whatever each project file declares as its default". }
    Mode: TPMStr;
    Rebuild: boolean;
    MaxJobs: integer;
    { Empty means: keep no log files at all. }
    LogDir: TPMStr;
    WantLpi: boolean;
    WantDproj: boolean;
    { 0 = unlimited, 1 = only the root folder, 2 = one level below it ... }
    Depth: integer;
    { Lists the planned command lines and starts nothing. }
    DryRun: boolean;
  end;

  TPMTreeResult = record
    Found: integer;
    Built: integer;
    Failed: integer;
    Skipped: integer;
    Jobs: integer;
    Milliseconds: Int64;
  end;

procedure DefaultTreeOptions(out opt: TPMTreeOptions);

{ Walks opt.Root, plans one job per project file and runs them.  All progress
  goes through log; the returned record is what the CLI prints as a summary. }
function BuildTree(const opt: TPMTreeOptions; tools: TPMToolchain;
  log: TPMLogger): TPMTreeResult;

implementation

type
  TPMStrArray = array of TPMStr;

  { ---- tiny text helpers ---------------------------------------------------
    Everything is a hand written loop: TPMStr is UnicodeString, and the RTL
    helpers that take AnsiString would round trip through the system code page.
    Project files live in folders with Chinese names on this machine, so that
    is not a theoretical concern. }

function AsciiLowerT(const s: TPMStr): TPMStr;
var
  i: integer;
begin
  Result := s;
  for i := 1 to Length(Result) do
    if (Result[i] >= 'A') and (Result[i] <= 'Z') then
      Result[i] := Chr(Ord(Result[i]) + 32);
end;

function PosFold(const sub, s: TPMStr; startAt: integer): integer;
var
  i, j, n, m: integer;
  a, b: TPMStr;
begin
  Result := 0;
  a := AsciiLowerT(s);
  b := AsciiLowerT(sub);
  n := Length(a);
  m := Length(b);
  if (m = 0) or (startAt < 1) then
    exit;
  i := startAt;
  while i + m - 1 <= n do
    begin
      j := 1;
      while (j <= m) and (a[i + j - 1] = b[j]) do
        inc(j);
      if j > m then
        exit(i);
      inc(i);
    end;
end;

function CompareFold(const a, b: TPMStr): integer;
var
  i, n: integer;
  ca, cb: WideChar;
begin
  n := Length(a);
  if Length(b) < n then
    n := Length(b);
  for i := 1 to n do
    begin
      ca := a[i];
      cb := b[i];
      if (ca >= 'A') and (ca <= 'Z') then
        ca := Chr(Ord(ca) + 32);
      if (cb >= 'A') and (cb <= 'Z') then
        cb := Chr(Ord(cb) + 32);
      if ca <> cb then
        begin
          if ca < cb then
            exit(-1)
          else
            exit(1);
        end;
    end;
  Result := Length(a) - Length(b);
end;

function ContainsFold(const text, sub: TPMStr): boolean;
begin
  Result := PosFold(sub, text, 1) > 0;
end;

{ Body of the first <tag ...>...</tag>.  Empty when the element is missing, so
  a caller can treat "not declared" and "empty" the same way. }
function BlockOf(const text, tag: TPMStr): TPMStr;
var
  p, q, i, n: integer;
  lower: TPMStr;
  quote: WideChar;
begin
  Result := '';
  lower := AsciiLowerT(text);
  p := PosFold('<' + tag, lower, 1);
  if p = 0 then
    exit;
  { Skip the opening tag, honouring quoted attribute values so a '>' inside an
    attribute cannot end it early. }
  quote := #0;
  i := p + Length(tag) + 1;
  n := Length(text);
  while i <= n do
    begin
      if quote <> #0 then
        begin
          if text[i] = quote then
            quote := #0;
        end
      else if (text[i] = '"') or (text[i] = '''') then
        quote := text[i]
      else if text[i] = '>' then
        break;
      inc(i);
    end;
  if i > n then
    exit;
  q := PosFold('</' + tag + '>', lower, i + 1);
  if q = 0 then
    exit;
  Result := Copy(text, i + 1, q - i - 1);
end;

{ Every value of attr="..." inside s, in file order. }
function AttrValues(const s, attr: TPMStr): TPMStrArray;
var
  p, q, startAt: integer;
  put: integer;
begin
  SetLength(Result, 0);
  startAt := 1;
  repeat
    p := PosFold(attr + '="', s, startAt);
    if p = 0 then
      break;
    p := p + Length(attr) + 2;
    q := p;
    while (q <= Length(s)) and (s[q] <> '"') do
      inc(q);
    if q > Length(s) then
      break;
    put := Length(Result);
    SetLength(Result, put + 1);
    Result[put] := Copy(s, p, q - p);
    startAt := q + 1;
  until false;
end;

{ Text of the leaf element that follows marker, i.e. of
  <Config Condition="'$(Config)'==''">Release</Config> when marker is the
  condition.  Used to read the defaults a project file already declares. }
function LeafAfter(const text, marker: TPMStr): TPMStr;
var
  p, i, n: integer;
begin
  Result := '';
  p := PosFold(marker, text, 1);
  if p = 0 then
    exit;
  n := Length(text);
  i := p;
  while (i <= n) and (text[i] <> '>') do
    inc(i);
  inc(i);
  p := i;
  while (i <= n) and (text[i] <> '<') do
    inc(i);
  Result := Trim(Copy(text, p, i - p));
end;

{ ASCII folded equality.  SameText would pick the AnsiString overload and
  round trip both sides through the system code page, which is exactly how a
  folder named in Chinese stops being recognised. }
function EqName(const a, b: TPMStr): boolean;
begin
  Result := CompareFold(a, b) = 0;
end;

function ArrayHas(const arr: TPMStrArray; const v: TPMStr): boolean;
var
  i: integer;
begin
  Result := false;
  for i := 0 to High(arr) do
    if EqName(arr[i], v) then
      exit(true);
end;

function JoinArray(const arr: TPMStrArray): TPMStr;
var
  i: integer;
begin
  Result := '';
  for i := 0 to High(arr) do
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + arr[i];
    end;
end;

{ Modes a .lpi declares:
    <BuildModes Count="2">
      <Item1 Name="Debug" Default="True"> ... }
function LpiModes(const text: TPMStr): TPMStrArray;
begin
  Result := AttrValues(BlockOf(text, 'BuildModes'), 'Name');
end;

function LpiDefaultMode(const text: TPMStr): TPMStr;
var
  block: TPMStr;
  p, i: integer;
  all: TPMStrArray;
begin
  Result := '';
  block := BlockOf(text, 'BuildModes');
  if block = '' then
    exit;
  p := PosFold('Default="True"', block, 1);
  if p > 0 then
    begin
      { The name belongs to the same <Item> tag, so the last Name= before the
        flag is the one that carries it. }
      all := AttrValues(Copy(block, 1, p), 'Name');
      if Length(all) > 0 then
        exit(all[High(all)]);
    end;
  { No Default flag at all: lazbuild falls back to the first mode it reads. }
  all := AttrValues(block, 'Name');
  for i := 0 to High(all) do
    begin
      if all[i] <> '' then
        exit(all[i]);
    end;
end;

{ MSBuild writes conditions as Condition="'$(Config)'=='Debug'".  Building that
  prefix by hand keeps the quote characters out of the source: a literal with
  four consecutive apostrophes is unreadable and easy to miscount. }
function CondMacro(const name: TPMStr): TPMStr;
begin
  Result := #39 + '$(' + name + ')' + #39 + '==';
end;

{ Configurations a .dproj declares.  They appear in the Condition of every
  property group, which is also how PM.Correct identifies a group.  The empty
  form '$(Config)'=='' is the default assignment, not a configuration, and is
  skipped by the emptiness test below. }
function DprojConfigs(const text: TPMStr): TPMStrArray;
var
  marker, name: TPMStr;
  p, q: integer;
begin
  SetLength(Result, 0);
  marker := CondMacro('Config') + #39;
  p := 1;
  repeat
    p := PosFold(marker, text, p);
    if p = 0 then
      break;
    p := p + Length(marker);
    q := p;
    while (q <= Length(text)) and (text[q] <> #39) do
      inc(q);
    if q > Length(text) then
      break;
    name := Copy(text, p, q - p);
    p := q + 1;
    if (name <> '') and (not ArrayHas(Result, name)) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := name;
      end;
  until false;
end;

function DprojDefaultConfig(const text: TPMStr): TPMStr;
begin
  Result := LeafAfter(text, CondMacro('Config') + #39#39);
  if Result = '' then
    begin
      { Some hand written project files leave the default out; Release is what
        the IDE writes and what this tool generates. }
      Result := 'Release';
    end;
end;

function DprojPlatform(const text: TPMStr): TPMStr;
begin
  Result := LeafAfter(text, CondMacro('Platform') + #39#39);
  if Result = '' then
    begin
      if ContainsFold(text, CondMacro('Platform') + #39 + 'Win64' + #39) or
        ContainsFold(text, 'targetplatformwin64') then
        Result := 'Win64'
      else
        Result := 'Win32';
    end;
end;

{ ---- directory scan ------------------------------------------------------ }

function SkipDirName(const name: TPMStr): boolean;
begin
  Result := EqName(name, '.git') or EqName(name, '.svn') or
    EqName(name, '.hg') or EqName(name, '__history') or
    EqName(name, '__recovery') or EqName(name, 'dcu') or
    EqName(name, 'build') or EqName(name, 'bin') or
    EqName(name, 'backup') or EqName(name, '.idea') or
    EqName(name, 'node_modules');
end;

type
  TPMTreeScan = class(TObject)
  private
    FFiles: TPMStrArray;
    FTargets: array of TPMOutTarget;
    FDepth: integer;
    FWantLpi: boolean;
    FWantDproj: boolean;
    procedure AddFile(const fn: TPMStr; t: TPMOutTarget);
    procedure Walk(const dir: TPMStr; level: integer);
    procedure SortItems;
  public
    constructor Create(depth: integer; wantLpi, wantDproj: boolean);
    function Count: integer;
    function FileAt(i: integer): TPMStr;
    function TargetAt(i: integer): TPMOutTarget;
  end;

constructor TPMTreeScan.Create(depth: integer; wantLpi, wantDproj: boolean);
begin
  inherited Create;
  SetLength(FFiles, 0);
  SetLength(FTargets, 0);
  FDepth := depth;
  FWantLpi := wantLpi;
  FWantDproj := wantDproj;
end;

procedure TPMTreeScan.AddFile(const fn: TPMStr; t: TPMOutTarget);
var
  n: integer;
begin
  n := Length(FFiles);
  SetLength(FFiles, n + 1);
  SetLength(FTargets, n + 1);
  FFiles[n] := fn;
  FTargets[n] := t;
end;

procedure TPMTreeScan.Walk(const dir: TPMStr; level: integer);
var
  sr: TSearchRec;
  subs: TPMStrArray;
  i, j, n: integer;
  name, one: TPMStr;
begin
  SetLength(subs, 0);
  if FindFirst(PCombine(dir, '*'), faAnyFile, sr) = 0 then
    try
      repeat
        name := sr.Name;
        if (name = '.') or (name = '..') then
          continue;
        if (sr.Attr and faDirectory) <> 0 then
          begin
            if not SkipDirName(name) then
              begin
                n := Length(subs);
                SetLength(subs, n + 1);
                subs[n] := name;
              end;
          end
        else if EqName(ExtractFileExt(name), '.lpi') then
          begin
            if FWantLpi then
              AddFile(PCombine(dir, name), potLazarus);
          end
        else if EqName(ExtractFileExt(name), '.dproj') then
          begin
            if FWantDproj then
              AddFile(PCombine(dir, name), potDelphi);
          end;
      until FindNext(sr) <> 0;
    finally
      FindClose(sr);
    end;

  if (FDepth > 0) and (level >= FDepth) then
    exit;

  { Sorted, so a batch is reproducible and the summary reads alphabetically. }
  for i := 1 to High(subs) do
    begin
      one := subs[i];
      j := i - 1;
      while (j >= 0) and (CompareFold(subs[j], one) > 0) do
        begin
          subs[j + 1] := subs[j];
          dec(j);
        end;
      subs[j + 1] := one;
    end;
  for i := 0 to High(subs) do
    Walk(PCombine(dir, subs[i]), level + 1);
end;

procedure TPMTreeScan.SortItems;
var
  i, j: integer;
  oneFile: TPMStr;
  oneTarget: TPMOutTarget;
begin
  for i := 1 to High(FFiles) do
    begin
      oneFile := FFiles[i];
      oneTarget := FTargets[i];
      j := i - 1;
      while (j >= 0) and (CompareFold(FFiles[j], oneFile) > 0) do
        begin
          FFiles[j + 1] := FFiles[j];
          FTargets[j + 1] := FTargets[j];
          dec(j);
        end;
      FFiles[j + 1] := oneFile;
      FTargets[j + 1] := oneTarget;
    end;
end;

function TPMTreeScan.Count: integer;
begin
  Result := Length(FFiles);
end;

function TPMTreeScan.FileAt(i: integer): TPMStr;
begin
  if (i >= 0) and (i < Length(FFiles)) then
    Result := FFiles[i]
  else
    Result := '';
end;

function TPMTreeScan.TargetAt(i: integer): TPMOutTarget;
begin
  if (i >= 0) and (i < Length(FTargets)) then
    Result := FTargets[i]
  else
    Result := potLazarus;
end;

{ ---- reporting ----------------------------------------------------------- }

type
  TPMTreeRun = class(TObject)
  private
    FLog: TPMLogger;
    FRunner: TPMJobRunner;
    FCaptions: TPMStrArray;
    FLogFiles: TPMStrArray;
    FFailed: integer;
    function LogName(const caption: TPMStr; index: integer): TPMStr;
  public
    procedure JobDone(index: integer);
    property Failed: integer read FFailed;
  end;

function TPMTreeRun.LogName(const caption: TPMStr; index: integer): TPMStr;
var
  i: integer;
  flat: TPMStr;
begin
  flat := '';
  for i := 1 to Length(caption) do
    begin
      if (caption[i] = PSep) or (caption[i] = '/') or (caption[i] = '\') then
        flat := flat + '_'
      else
        flat := flat + caption[i];
    end;
  Result := IntToStr(index + 1) + '_' + flat + '.log';
end;

procedure TPMTreeRun.JobDone(index: integer);
var
  o: TPMJobOutcome;
  caption, secs, line, body: TPMStr;
begin
  o := FRunner.OutcomeOf(index);
  caption := FCaptions[index];
  { Format is used for the number only: passing a path through a 'string'
    format string would go through the Ansi code page. }
  secs := Format('%5.1f', [o.Milliseconds / 1000]);

  if o.State = jstOk then
    FLog.Info('build ok    ' + secs + 's  ' + caption)
  else
    begin
      inc(FFailed);
      FLog.Error('build fail  ' + secs + 's  ' + caption + ' (exit=' +
        IntToStr(o.ExitCode) + ')');
      FLog.Warn('compiler output (last 40 lines):');
      FLog.Warn(TailOfText(o.Text, 40));
    end;

  if FLogFiles[index] <> '' then
    begin
      body := 'file: ' + FCaptions[index] + #13#10 + 'exit: ' +
        IntToStr(o.ExitCode) + #13#10 + 'time: ' + secs + 's' + #13#10#13#10 +
        o.Text;
      if WriteTextFile(FLogFiles[index], body) then
        FLog.Detail('log: ' + PDisplay(FLogFiles[index]));
    end;

  line := FCaptions[index];
  FLog.Detail('done: ' + line);
end;

{ ---- driver -------------------------------------------------------------- }

procedure DefaultTreeOptions(out opt: TPMTreeOptions);
begin
  opt.Root := '';
  opt.Mode := '';
  opt.Rebuild := false;
  opt.MaxJobs := DefaultParallelism;
  opt.LogDir := '';
  opt.WantLpi := true;
  opt.WantDproj := true;
  opt.Depth := 0;
  opt.DryRun := false;
end;

function BuildTree(const opt: TPMTreeOptions; tools: TPMToolchain;
  log: TPMLogger): TPMTreeResult;
var
  scan: TPMTreeScan;
  runner: TPMJobRunner;
  run: TPMTreeRun;
  started: Int64;
  i, slots, skipped, canLpi, canDproj: integer;
  root, caption, text, mode, platform, cmd, rel: TPMStr;
  t: TPMOutTarget;
  modes: TPMStrArray;
  runnerIndex: integer;
begin
  Result.Found := 0;
  Result.Built := 0;
  Result.Failed := 0;
  Result.Skipped := 0;
  Result.Jobs := 0;
  Result.Milliseconds := 0;

  root := PAbsolute(opt.Root);
  if (root = '') or (not DirectoryExists(root)) then
    begin
      log.Error('build tree: directory not found: ' + opt.Root);
      exit;
    end;

  started := TickMs;
  scan := TPMTreeScan.Create(opt.Depth, opt.WantLpi, opt.WantDproj);
  try
    scan.Walk(root, 0);
    scan.SortItems;
    Result.Found := scan.Count;
    if Result.Found = 0 then
      begin
        log.Warn('build tree: no .lpi or .dproj found under ' + PDisplay(root));
        Result.Milliseconds := Int64(TickMs - started);
        exit;
      end;

    slots := opt.MaxJobs;
    if slots < 1 then
      slots := 1;
    if slots > Result.Found then
      slots := Result.Found;
    Result.Jobs := slots;

    log.Info('tree: ' + PDisplay(root) + ' (' + IntToStr(Result.Found) +
      ' project file(s), jobs=' + IntToStr(slots) + ')');

    canLpi := 1;
    if (tools = nil) or ((not tools.CanBuildLpi) and (not tools.Fpc.Found)) then
      canLpi := 0;
    canDproj := 0;
    if (tools <> nil) and tools.CanBuildDproj then
      canDproj := 1;

    runner := TPMJobRunner.Create;
    run := TPMTreeRun.Create;
    try
      run.FLog := log;
      run.FRunner := runner;
      runner.OnFinished := run.JobDone;

      skipped := 0;
      for i := 0 to scan.Count - 1 do
        begin
          t := scan.TargetAt(i);
          caption := PRelative(root, scan.FileAt(i));
          if caption = '' then
            caption := scan.FileAt(i);

          if (t = potLazarus) and (canLpi = 0) then
            begin
              log.Error('skip ' + caption + ': lazbuild and fpc are both missing');
              inc(skipped);
              continue;
            end;
          if (t = potDelphi) and (canDproj = 0) then
            begin
              log.Error('skip ' + caption + ': rsvars.bat or msbuild is missing');
              inc(skipped);
              continue;
            end;

          text := ReadTextFile(scan.FileAt(i));
          if t = potLazarus then
            begin
              modes := LpiModes(text);
              mode := opt.Mode;
              if mode <> '' then
                begin
                  if (Length(modes) > 0) and (not ArrayHas(modes, mode)) then
                    begin
                      log.Warn('mode "' + mode + '" is not declared in ' + caption +
                        ' (has: ' + JoinArray(modes) + '), using its default "' +
                        LpiDefaultMode(text) + '"');
                      mode := LpiDefaultMode(text);
                    end;
                end;
              cmd := LazBuildCommand(tools.LazBuild.Path, scan.FileAt(i), mode,
                opt.Rebuild);
            end
          else
            begin
              modes := DprojConfigs(text);
              platform := DprojPlatform(text);
              mode := opt.Mode;
              if mode <> '' then
                begin
                  if (Length(modes) > 0) and (not ArrayHas(modes, mode)) then
                    begin
                      log.Warn('config "' + mode + '" is not declared in ' + caption +
                        ' (has: ' + JoinArray(modes) + '), using "' +
                        DprojDefaultConfig(text) + '"');
                      mode := DprojDefaultConfig(text);
                    end;
                end
              else
                mode := DprojDefaultConfig(text);
              cmd := MsBuildCommand(tools.Rsvars.Path, tools.Msbuild.Path,
                scan.FileAt(i), mode, platform);
            end;

          if opt.DryRun then
            begin
              log.Info('would build ' + caption);
              log.Detail('command: ' + cmd);
              continue;
            end;

          log.Detail('command: ' + cmd);
          runnerIndex := runner.Add(caption, PParentDir(scan.FileAt(i)), cmd);
          if runnerIndex >= Length(run.FCaptions) then
            begin
              SetLength(run.FCaptions, runnerIndex + 1);
              SetLength(run.FLogFiles, runnerIndex + 1);
            end;
          run.FCaptions[runnerIndex] := caption;
          if opt.LogDir <> '' then
            run.FLogFiles[runnerIndex] := PCombine(opt.LogDir, run.LogName(caption,
              runnerIndex))
          else
            run.FLogFiles[runnerIndex] := '';
        end;

      Result.Skipped := skipped;
      if runner.Count > 0 then
        begin
          rel := '';
          Result.Failed := runner.Run(slots);
        end;
    finally
      run.Free;
      runner.Free;
    end;

    if opt.DryRun then
      Result.Built := 0
    else
      Result.Built := Result.Found - Result.Skipped - Result.Failed;
    Result.Milliseconds := Int64(TickMs - started);
  finally
    scan.Free;
  end;
end;

end.
