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
unit PM.EnvReport;

{ ============================================================================
  pascal_make_tool - the environment report.

  Why this is a separate unit
  ---------------------------
  Detecting a toolchain (PM.Toolchain) and describing one (here) are different
  jobs with different lifetimes: detection knows about the registry, PATH and
  folder layouts, the report knows about wording, alignment and what a person
  pasting it into a forum thread needs to see.  Keeping them apart means the
  report can be reshaped without touching a single probing rule.

  What the report is for
  ----------------------
  A user with a broken build posts it somewhere and someone else reads it.  So:
    * plain ASCII text, CR+LF, no escape codes, no box drawing;
    * every version number a reader would ask for is present, not summarised;
    * the verdict states which project type can be built right now;
    * a hint section says what to install or set when something is missing.
  It is also the gate: BuildEnvReport ends with a PASS/FAIL verdict that the
  engine uses to refuse generating a project nobody could compile.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils,
  PM.Common, PM.Toolchain;

type
  { Which project file the caller is about to produce; used by the gate so a
    Lazarus-only machine is not blamed for a missing Delphi. }
  TPMEnvNeed = (enAny, enLpi, enDproj);

const
  { Bumped by hand when the report layout changes, so a screenshot in a forum
    thread can be matched to a version of this tool. }
  PMVersion = '1.1';

{ Full report, ready to print or to paste.  pmVersion is the tool's own version
  string and appears in the header. }
function BuildEnvReport(tc: TPMToolchain; const pmVersion: TPMStr): TPMStr;

{ True when the environment can build what "need" asks for.  enAny is satisfied
  by either toolchain, which is what --doctor uses. }
function EnvReady(tc: TPMToolchain; need: TPMEnvNeed): boolean;

{ One line suitable for a status bar: "lpi ready, dproj ready" and friends. }
function EnvShortVerdict(tc: TPMToolchain): TPMStr;

{ Short reason why "need" cannot be built, empty when it can.  The text names
  the concrete missing file, because "environment not ready" alone sends people
  nowhere. }
function EnvMissingReason(tc: TPMToolchain; need: TPMEnvNeed): TPMStr;

{ Writes the report through the CR+LF writer of PM.Common. }
function SaveEnvReport(tc: TPMToolchain; const pmVersion, fileName: TPMStr): boolean;

implementation

const
  { One sentence appended to the verdict so the reader knows what a missing
    piece actually costs on this host. }
{$IFDEF MSWINDOWS}
  FpcOnlyNote = 'console projects build, LCL ones do not';
  HostDelphiNote = '';
{$ELSE}
  FpcOnlyNote = 'console projects build, LCL ones need Lazarus';
  HostDelphiNote = ' (Delphi is Windows only)';
{$ENDIF}

{ Two digit zero padding without Format(): Format returns AnsiString and every
  call site would then warn about a possible data loss on FPC. }
function Num2(v: integer): TPMStr;
begin
  if v < 10 then
    Result := '0' + TPMStr(Chr(Ord('0') + v))
  else
    Result := TPMStr(Chr(Ord('0') + (v div 10))) + TPMStr(Chr(Ord('0') + (v mod 10)));
end;

function Num4(v: integer): TPMStr;
begin
  Result := Num2(v div 100) + Num2(v mod 100);
end;

function StampNow: TPMStr;
var
  y, m, d: word;
  h, mi, s: integer;
  t, rest: double;
begin
  t := Now;
  DecodeDate(t, y, m, d);
  { The time part is split by hand: FPC declares DecodeTime with four out
    parameters and Delphi with three, so the same call cannot compile on both. }
  rest := Frac(t) * 24;
  h := Trunc(rest);
  rest := (rest - h) * 60;
  mi := Trunc(rest);
  rest := (rest - mi) * 60;
  s := Trunc(rest);
  Result := Num4(y) + '-' + Num2(m) + '-' + Num2(d) + ' ' +
    Num2(h) + ':' + Num2(mi) + ':' + Num2(s);
end;

{ Pads a label to a fixed column so pasted reports stay readable in a
  proportional font as long as the reader keeps the text as is. }
function PadLabel(const label_: TPMStr; col: integer): TPMStr;
begin
  Result := '  ' + label_;
  while Length(Result) < col do
    Result := Result + ' ';
end;

function BuildEnvReport(tc: TPMToolchain; const pmVersion: TPMStr): TPMStr;
var
  i, j: integer;
  inst: TPMDelphiInstall;
  osLine, s: TPMStr;

  { A plain string accumulator, not TStringBuilder: appending a UnicodeString to
    the builder converts it to RawByteString on FPC and warns on every line. }
  procedure L(const text: TPMStr);
  begin
    Result := Result + text + #13#10;
  end;

  procedure KV(const label_, value: TPMStr);
  begin
    if value <> '' then
      L(PadLabel(label_, 14) + value);
  end;

  { "<label> NOT FOUND" is information, not an error: the report has to be
    readable on a machine that only has one of the two toolchains. }
  procedure KVMissing(const label_: TPMStr);
  begin
    L(PadLabel(label_, 14) + 'NOT FOUND');
  end;

begin
  Result := '';
  L('pmmake environment report');
  L(PadLabel('generated', 14) + StampNow);
  KV('host', tc.HostName);
  osLine := tc.OsName;
  if tc.OsBuild <> '' then
    osLine := osLine + ' (build ' + tc.OsBuild + ')';
  if tc.Cpu <> '' then
    osLine := osLine + ' ' + tc.Cpu;
  KV('os', osLine);
  L(PadLabel('tool', 14) + 'pmmake ' + pmVersion);
  L('');
  L('FPC');
  if tc.Fpc.Found then
    begin
      KV('compiler', tc.Fpc.Path);
      KV('version', tc.Fpc.Version);
      KV('target', tc.FpcTarget);
      KV('built', tc.FpcDate);
      if tc.FpcConfig <> '' then
        KV('config', tc.FpcConfig);
      if tc.FpcUnits <> '' then
        KV('units', tc.FpcUnits);
    end
  else
    KVMissing('compiler');
  L('');
  L('Lazarus');
  if tc.LazBuild.Found then
    begin
      KV('lazbuild', tc.LazBuild.Path + '  ' + tc.LazBuild.Version);
      if tc.LazarusIde.Found then
        KV('ide', tc.LazarusIde.Path);
      if tc.LazConfig <> '' then
        KV('config', tc.LazConfig);
      if tc.LclUnits <> '' then
        KV('lcl units', tc.LclUnits);
    end
  else
    KVMissing('lazbuild');
  L('');
  L('Delphi');
  if tc.InstallCount > 0 then
    for i := 0 to tc.InstallCount - 1 do
      begin
        inst := tc.Install(i);
        s := inst.Version;
        if s = '' then
          s := 'unversioned';
        L(PadLabel('studio', 14) + s + '  ' + inst.RootDir);
        if inst.IdePath <> '' then
          L(PadLabel('', 14) + 'ide  ' + inst.IdePath);
        if inst.DccCount = 0 then
          L(PadLabel('', 14) + 'no dcc*.exe in ' + inst.BinDir)
        else
          for j := 0 to inst.DccCount - 1 do
            begin
              s := inst.Dcc[j].FileName;
              { 20 covers "dcciossimarm64.exe", the longest name Delphi ships. }
              while Length(s) < 20 do
                s := s + ' ';
              L(PadLabel('', 14) + s + inst.Dcc[j].Version + '  ' + inst.Dcc[j].Platform);
            end;
        if inst.Rsvars <> '' then
          L(PadLabel('', 14) + 'rsvars ' + inst.Rsvars);
      end
  else
    KVMissing('studio');
  if tc.Msbuild.Found then
    KV('msbuild', tc.Msbuild.Path + '  ' + tc.Msbuild.Version)
  else
    KVMissing('msbuild');
  L('');
  L('Verdict');
  if tc.CanBuildLpi then
    L(PadLabel('lpi', 14) + 'READY    lazbuild ' + tc.LazBuild.Version + ' + fpc ' + tc.Fpc.Version)
  else if tc.Fpc.Found then
    { fpc without the IDE is a normal Linux setup: console projects build, an
      LCL project cannot.  Saying NOT READY here would hide the compiler. }
    L(PadLabel('lpi', 14) + 'PARTIAL  fpc ' + tc.Fpc.Version + ', lazbuild missing (' +
      FpcOnlyNote + ')')
  else
    L(PadLabel('lpi', 14) + 'NOT READY  needs lazbuild' + ExeSuffix + ' and fpc' + ExeSuffix);
  if tc.CanBuildDproj then
    L(PadLabel('dproj', 14) + 'READY    dcc ' + tc.DelphiCompiler.Version + ' + rsvars.bat')
  else
    L(PadLabel('dproj', 14) + 'NOT READY  needs dcc32/dcc64 plus rsvars.bat' + HostDelphiNote);
  if tc.CanBuildLpi or tc.CanBuildDproj then
    L(PadLabel('overall', 14) + 'PASS')
  else if tc.Fpc.Found then
    { fpc alone is a usable setup for this tool: it generates the project and
      builds the console ones.  Reporting FAIL would send a user hunting for a
      problem that is not there. }
    L(PadLabel('overall', 14) + 'PASS  (lpi via fpc, no IDE)')
  else
    L(PadLabel('overall', 14) + 'FAIL');
  L('');
  L('Hints');
  if not tc.CanBuildLpi then
    begin
{$IFDEF MSWINDOWS}
      L('  * install Lazarus (https://www.lazarus-ide.org) - lazbuild.exe and');
      L('    fpc.exe come with it; set LAZARUS_DIR if it is not on PATH or in');
      L('    a folder named lazarus on a drive root.');
{$ELSE}
      L('  * install Lazarus (https://www.lazarus-ide.org) - it brings lazbuild');
      L('    and the LCL units a GUI project links against; set LAZARUS_DIR if');
      L('    the binaries are not on PATH (/usr/bin, /usr/local/bin, /opt).');
      L('  * only fpc is present: console projects are fine, but pmmake refuses');
      L('    an LCL project instead of failing later in the linker.');
{$ENDIF}
    end;
  if not tc.CanBuildDproj then
    begin
{$IFDEF MSWINDOWS}
      L('  * install Delphi; the report needs the Embarcadero\BDS registry key');
      L('    (it is written by the IDE installer) or dcc64.exe on PATH.');
      L('  * rsvars.bat must sit next to dcc*.exe - without it msbuild has no');
      L('    library path and every project fails with "unit not found".');
{$ELSE}
      L('  * Delphi has no POSIX build: .dproj files are still generated here,');
      L('    and they are meant to be built on Windows by the same script.');
      L('    dcc32/dcc64 plus rsvars.bat are what that machine has to provide.');
{$ENDIF}
    end;
  if tc.CanBuildDproj and (not tc.Msbuild.Found) then
    L('  * msbuild was not found: .dproj builds need it (Visual Studio Build Tools).');
  if (not tc.CanBuildLpi) and (not tc.CanBuildDproj) and (not tc.Fpc.Found) then
    begin
{$IFDEF MSWINDOWS}
      L('  * nothing was found at all: check that this is a Windows machine and');
      L('    that the tool folders are reachable from this account.');
{$ELSE}
      L('  * nothing was found at all: check that fpc is on PATH (or FPC_DIR is');
      L('    set) and that this account may read its folder.');
{$ENDIF}
    end;
  if tc.CanBuildLpi and tc.CanBuildDproj and tc.Msbuild.Found then
    L('  nothing to fix - both project types can be generated and built here.');
end;

function EnvReady(tc: TPMToolchain; need: TPMEnvNeed): boolean;
begin
  case need of
    enLpi:
      { fpc alone can build a console .lpi, and the builder says so before it
        refuses an LCL one; blocking generation here would be too strict. }
      Result := tc.CanBuildLpi or tc.Fpc.Found;
    enDproj:
      Result := tc.CanBuildDproj;
  else
    Result := tc.CanBuildLpi or tc.CanBuildDproj;
  end;
end;

function EnvShortVerdict(tc: TPMToolchain): TPMStr;
begin
  if tc.CanBuildLpi and tc.CanBuildDproj then
    Result := 'lpi ready, dproj ready'
  else if tc.CanBuildLpi then
    Result := 'lpi ready, dproj MISSING'
  else if tc.CanBuildDproj then
    Result := 'lpi MISSING, dproj ready'
  else
    Result := 'nothing found - install Lazarus/FPC or Delphi';
end;

function EnvMissingReason(tc: TPMToolchain; need: TPMEnvNeed): TPMStr;
begin
  Result := '';
  case need of
    enLpi:
      if not (tc.CanBuildLpi or tc.Fpc.Found) then
        Result := 'lazbuild' + ExeSuffix + ' and fpc' + ExeSuffix + ' were not found';
    enDproj:
      if not tc.CanBuildDproj then
        Result := 'dcc32/dcc64 and rsvars.bat were not found';
  else
    if not (tc.CanBuildLpi or tc.CanBuildDproj) then
      Result := 'neither lazbuild+fpc nor dcc+rsvars were found';
  end;
end;

function SaveEnvReport(tc: TPMToolchain; const pmVersion, fileName: TPMStr): boolean;
begin
  Result := WriteTextFile(fileName, BuildEnvReport(tc, pmVersion));
end;

end.
