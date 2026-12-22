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
unit PM.Engine;

{ ============================================================================
  pascal_make_tool - the operation the CLI and the GUI both perform.

  Run() is deliberately the only entry point: it parses one script and writes
  every project file that script describes, reporting progress through the
  logger.  Keeping the whole flow in one place means a GUI run and a command
  line run cannot drift apart.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Parser, PM.Gen.DProj, PM.Gen.LPi, PM.Correct, PM.Toolchain,
  PM.Build, PM.EnvReport, PM.Tester;

type
  TPMMakeResult = record
    Projects: integer;
    DProjFiles: integer;
    LPiFiles: integer;
    Failed: integer;
    { Only filled when Build=true: how many project files really compiled. }
    Builds: integer;
    BuildFailed: integer;
    { 'discover' only: existing files rewritten because they were out of date,
      and existing files left untouched (correct already, or existing = keep). }
    Corrected: integer;
    Kept: integer;
    { Compile-only testers: generated tester files, then separately counted
      tester builds so a project build and a tester build never look alike. }
    Testers: integer;
    TesterBuilds: integer;
    TesterBuildFailed: integer;
  end;

  TPMMakeEngine = class(TCore_Object)
  private
    FLog: TPMLogger;
    FDryRun: boolean;
    FDProj: TPMDProjWriter;
    FLPi: TPMLPiWriter;
    FBuilder: TPMBuilder;
    FTools: TPMToolchain;
    FBuild: boolean;
    FBuildMode: TPMStr;
    FRebuild: boolean;
    FBuilds: integer;
    FBuildFailed: integer;
    FIgnoreEnv: boolean;
    FCorrected: integer;
    FKept: integer;
    FTesters: integer;
    FTesterBuilds: integer;
    FTesterBuildFailed: integer;
    function LoadScript(const scriptFile: TPMStr): TPMScript;
    function Tools: TPMToolchain;
    function NeedOf(target: TPMOutTarget): TPMEnvNeed;
    function GenerateProject(p: TPMProject; var wroteDProj, wroteLPi: boolean): boolean;
    procedure BuildOne(p: TPMProject; const projFile: TPMStr; target: TPMOutTarget);
    procedure BuildTesterOne(p: TPMProject; const sourceFile, projFile: TPMStr; target: TPMOutTarget);
    function DoRun(const scriptFile: TPMStr; dry: boolean): TPMMakeResult;
  public
    constructor Create;
    destructor Destroy; override;
    { Parses scriptFile and writes all project files.  Every message goes to
      Log; the returned record is what the CLI prints as a summary. }
    function Run(const scriptFile: TPMStr): TPMMakeResult;
    { Parses but writes nothing: used by the GUI preview and by --dump. }
    function DryRun(const scriptFile: TPMStr): TPMMakeResult;
    function Describe(script: TPMScript): TPMStr;
    property Log: TPMLogger read FLog write FLog;
    { When true, every generated project file is compiled right after it is
      written: the "one line build" of this tool. }
    property Build: boolean read FBuild write FBuild;
    property Rebuild: boolean read FRebuild write FRebuild;
    { Empty means "the project default mode"; otherwise Debug, Release or any
      mode the script declared. }
    property BuildMode: TPMStr read FBuildMode write FBuildMode;
    { The environment check runs before anything is written: a project file is
      only produced for a target this machine can actually compile.  True here
      disables that gate, which is what --ignore-env is for. }
    property IgnoreEnv: boolean read FIgnoreEnv write FIgnoreEnv;
    property Toolchain: TPMToolchain read FTools write FTools;
  end;

implementation

constructor TPMMakeEngine.Create;
begin
  inherited Create;
  FLog := nil;
  FDryRun := false;
  FDProj := TPMDProjWriter.Create;
  FLPi := TPMLPiWriter.Create;
  FBuilder := TPMBuilder.Create;
  FTools := nil;
  FBuild := false;
  FBuildMode := '';
  FRebuild := false;
  FBuilds := 0;
  FBuildFailed := 0;
  FIgnoreEnv := false;
  FCorrected := 0;
  FKept := 0;
  FTesters := 0;
  FTesterBuilds := 0;
  FTesterBuildFailed := 0;
end;

destructor TPMMakeEngine.Destroy;
begin
  DisposeObject(FBuilder);
  DisposeObject(FDProj);
  DisposeObject(FLPi);
  inherited Destroy;
end;

function TPMMakeEngine.LoadScript(const scriptFile: TPMStr): TPMScript;
var
  parser: TPMScriptParser;
begin
  parser := TPMScriptParser.Create;
  try
    parser.Log := FLog;
    Result := parser.Load(scriptFile);
  finally
    DisposeObject(parser);
  end;
end;

{ Detection costs a fraction of a second and one batch may hold a dozen
  projects, so it happens once per engine instance. }
function TPMMakeEngine.Tools: TPMToolchain;
begin
  if FTools = nil then
    begin
      FTools := TPMToolchain.Create;
      FTools.Detect;
    end;
  Result := FTools;
end;

function TPMMakeEngine.NeedOf(target: TPMOutTarget): TPMEnvNeed;
begin
  if target = potDelphi then
    Result := enDproj
  else
    Result := enLpi;
end;

function TPMMakeEngine.GenerateProject(p: TPMProject; var wroteDProj, wroteLPi: boolean): boolean;
var
  src, proj, ext, existingText, desiredText, patched: TPMStr;
  t: TPMOutTarget;
  written, onDisk, okToBuild: boolean;
  reason: TPMStr;
  edits: integer;
  tres: TPMTesterResult;
begin
  Result := true;
  wroteDProj := false;
  wroteLPi := false;
  okToBuild := false;
  for t := Low(TPMOutTarget) to High(TPMOutTarget) do
    begin
      okToBuild := false;
      src := p.SourceOf(t);
      if src = '' then
        continue;
      if t = potDelphi then
        begin
          ext := 'dproj';
          proj := PSwapExt(src, '.dproj');
        end
      else
        begin
          ext := 'lpi';
          proj := PSwapExt(src, '.lpi');
        end;

      { A project that came from 'discover' follows the script: a file already
        on disk can be corrected, kept or replaced, and a missing one is only
        generated when the script asked for that.  A plain project statement
        always writes, exactly as before. }
      onDisk := SysUtils.FileExists(proj);
      if p.Adopt then
        begin
          if (not onDisk) and (not p.AdoptGenerate) then
            begin
              FLog.Detail('skip ' + ext + ': ' + PDisplay(proj) + ' (missing, missing = skip)');
              continue;
            end;
          if onDisk and (p.AdoptExisting = aexKeep) then
            begin
              FLog.Detail('keep ' + ext + ': ' + PDisplay(proj) + ' (existing = keep)');
              inc(FKept);
              { Kept is not skipped: --build was asked for and this file is the
                one the user wants compiled. }
              okToBuild := not FDryRun;
              if okToBuild and FBuild then
                BuildOne(p, proj, t);
              continue;
            end;
        end;

      { Environment gate.  Generating a .dproj on a machine without Delphi
        produces a file nobody can open, and the user only finds out later; the
        report is what they need instead.  A dry run is exempt because it writes
        nothing. }
      if (not FDryRun) and (not FIgnoreEnv) and (not EnvReady(Tools, NeedOf(t))) then
        begin
          reason := EnvMissingReason(Tools, NeedOf(t));
          FLog.Error('environment check failed for .' + ext + ' (' + p.Name + '): ' + reason);
          FLog.Detail('run "pmmake --doctor" for the full report, or --ignore-env to generate anyway');
          Result := false;
          continue;
        end;

      if t = potDelphi then
        FDProj.Log := FLog
      else
        FLPi.Log := FLog;

      written := false;
      if FDryRun then
        begin
          FLog.Info('would write ' + ext + ': ' + PDisplay(proj));
          written := true;
        end
      else
        begin
          { The corrected variant keeps everything the script does not own:
            icons, version info, packages, units, property groups.  Only the
            owned parts are replaced, and only when they differ. }
          if onDisk and p.Adopt and (p.AdoptExisting = aexCorrect) then
            begin
              existingText := ReadTextFile(proj);
              if existingText <> '' then
                begin
                  if t = potDelphi then
                    desiredText := FDProj.TextOf(p)
                  else
                    desiredText := FLPi.TextOf(p);
                  if t = potDelphi then
                    patched := CorrectDProjText(ForceCRLF(existingText), desiredText, edits)
                  else
                    patched := CorrectLpiText(ForceCRLF(existingText), desiredText, edits);
                  if edits = 0 then
                    begin
                      FLog.Detail(ext + ' already correct: ' + PDisplay(proj));
                      inc(FKept);
                      okToBuild := true;
                    end
                  else if WriteTextFile(proj, patched) then
                    begin
                      FLog.Info('corrected ' + ext + ': ' + PDisplay(proj) + ' (' +
                        IntToStr(edits) + ' edits)');
                      inc(FCorrected);
                      written := true;
                    end
                  else
                    begin
                      FLog.Error('cannot write ' + PDisplay(proj));
                      Result := false;
                    end;
                end
              else
                begin
                  { Unreadable means the correction has nothing to build on, and
                    writing a fresh file is still better than failing outright. }
                  FLog.Warn('cannot read ' + PDisplay(proj) + ', generating it from scratch');
                  if t = potDelphi then
                    written := FDProj.Write(p, proj)
                  else
                    written := FLPi.Write(p, proj);
                  if not written then
                    Result := false;
                end;
            end
          else
            begin
              if t = potDelphi then
                written := FDProj.Write(p, proj)
              else
                written := FLPi.Write(p, proj);
              if not written then
                Result := false;
            end;
          if written then
            FLog.Detail(ext + ' ok');
        end;

      if written then
        begin
          if t = potDelphi then
            wroteDProj := true
          else
            wroteLPi := true;
        end;

      { A build is only attempted for a file that was really written or really
        corrected: compiling a stale project file after a failed write would
        report a result for something the user never got. }
      if written then
        okToBuild := true;
      if okToBuild and FBuild and (not FDryRun) then
        BuildOne(p, proj, t);
    end;

  { Testers are generated after the normal project files.  A unit-only project
    has no normal targets at all, so this loop is its whole output. }
  for t := Low(TPMOutTarget) to High(TPMOutTarget) do
    begin
      if not (t in p.TesterTargets) then
        continue;
      if t = potDelphi then
        ext := 'dproj'
      else
        ext := 'lpi';
      if (not FDryRun) and (not FIgnoreEnv) and (not EnvReady(Tools, NeedOf(t))) then
        begin
          reason := EnvMissingReason(Tools, NeedOf(t));
          FLog.Error('environment check failed for tester (.' + ext + ') (' +
            p.Name + '): ' + reason);
          FLog.Detail('run "pmmake --doctor" for the full report, or --ignore-env to generate anyway');
          Result := false;
          continue;
        end;
      if not GenerateTesterFiles(p, t, FLog, FDryRun, tres) then
        begin
          Result := false;
          continue;
        end;
      inc(FTesters);
      if FBuild and (not FDryRun) then
        BuildTesterOne(p, tres.SourceFile, tres.ProjectFile, t);
    end;
end;

procedure TPMMakeEngine.BuildOne(p: TPMProject; const projFile: TPMStr; target: TPMOutTarget);
var
  r: TPMBuildResult;
begin
  FBuilder.Toolchain := Tools;
  FBuilder.Log := FLog;
  FBuilder.Rebuild := FRebuild;
  r := FBuilder.BuildProject(p, projFile, target, FBuildMode);
  if r.Ok then
    inc(FBuilds)
  else
    begin
      inc(FBuildFailed);
      if FLog <> nil then
        FLog.Error('build failed: ' + p.Name + ' (' + PDisplay(projFile) + ')');
    end;
end;

procedure TPMMakeEngine.BuildTesterOne(p: TPMProject; const sourceFile, projFile: TPMStr;
  target: TPMOutTarget);
var
  r: TPMBuildResult;
begin
  FBuilder.Toolchain := Tools;
  FBuilder.Log := FLog;
  FBuilder.Rebuild := FRebuild;
  r := BuildGeneratedTester(FBuilder, p, target, sourceFile, projFile,
    'build' + PSep + 'tester', FBuildMode, FLog);
  if r.Ok then
    inc(FTesterBuilds)
  else
    begin
      inc(FTesterBuildFailed);
      if FLog <> nil then
        FLog.Error('tester build failed: ' + p.Name + ' (' + PDisplay(projFile) + ')');
    end;
end;

function TPMMakeEngine.DoRun(const scriptFile: TPMStr; dry: boolean): TPMMakeResult;
var
  script: TPMScript;
  i: integer;
  ok, wroteDProj, wroteLPi: boolean;
begin
  Result.Projects := 0;
  Result.DProjFiles := 0;
  Result.LPiFiles := 0;
  Result.Failed := 0;
  Result.Builds := 0;
  Result.BuildFailed := 0;
  Result.Corrected := 0;
  Result.Kept := 0;
  Result.Testers := 0;
  Result.TesterBuilds := 0;
  Result.TesterBuildFailed := 0;
  FCorrected := 0;
  FKept := 0;
  FBuilds := 0;
  FBuildFailed := 0;
  FTesters := 0;
  FTesterBuilds := 0;
  FTesterBuildFailed := 0;
  FDryRun := dry;

  FLog.Info('script: ' + scriptFile);
  script := nil;
  try
    try
      script := LoadScript(scriptFile);
    except
      on e: EPMScript do
        begin
          FLog.Error('parse error at line ' + IntToStr(e.LineNo) + ': ' + string(e.Message));
          Result.Failed := 1;
          exit;
        end;
      on e: Exception do
        begin
          FLog.Error('parse error: ' + string(e.Message));
          Result.Failed := 1;
          exit;
        end;
    end;

    if script.Count = 0 then
      begin
        FLog.Warn('the script describes no project');
        exit;
      end;

    { One line, always: the gate below refuses targets this machine cannot
      build, and a reader must be able to see why without running --doctor. }
    FLog.Detail('environment: ' + EnvShortVerdict(Tools));

    for i := 0 to script.Count - 1 do
      begin
        { Count only what really landed on disk, so the final summary can be
          trusted when one project of a batch fails. }
        ok := GenerateProject(script[i], wroteDProj, wroteLPi);
        inc(Result.Projects);
        if wroteDProj then
          inc(Result.DProjFiles);
        if wroteLPi then
          inc(Result.LPiFiles);
        if not ok then
          inc(Result.Failed);
      end;
    Result.Builds := FBuilds;
    Result.BuildFailed := FBuildFailed;
    Result.Testers := FTesters;
    Result.TesterBuilds := FTesterBuilds;
    Result.TesterBuildFailed := FTesterBuildFailed;
    Result.Corrected := FCorrected;
    Result.Kept := FKept;
  finally
    if script <> nil then
      DisposeObject(script);
  end;
end;

function TPMMakeEngine.Run(const scriptFile: TPMStr): TPMMakeResult;
begin
  Result := DoRun(scriptFile, false);
end;

function TPMMakeEngine.DryRun(const scriptFile: TPMStr): TPMMakeResult;
begin
  Result := DoRun(scriptFile, true);
end;

function ModesText(p: TPMProject): TPMStr;
var
  i: integer;
begin
  Result := '';
  for i := 0 to p.ModeCount - 1 do
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + p.Modes[i];
      if p.IsDefaultMode(p.Modes[i]) then
        Result := Result + ' (default)';
    end;
end;

function TPMMakeEngine.Describe(script: TPMScript): TPMStr;
var
  i, j: integer;
  p: TPMProject;
  ot: TPMOutTarget;
  sb: TStringBuilder;

  procedure L(const s: TPMStr);
  begin
    sb.Append(s);
    sb.Append(#13#10);
  end;

begin
  sb := TStringBuilder.Create;
  try
    for i := 0 to script.Count - 1 do
      begin
        p := script[i];
        L('project ' + p.Name + '  (kind=' + ProjectKindNames[p.Kind] + ')');
        if p.DelphiSource <> '' then
          L('  delphi  -> ' + PDisplay(PSwapExt(p.DelphiSource, '.dproj')));
        if p.LazarusSource <> '' then
          L('  lazarus -> ' + PDisplay(PSwapExt(p.LazarusSource, '.lpi')));
        for ot := Low(TPMOutTarget) to High(TPMOutTarget) do
          if ot in p.TesterTargets then
            L('  tester   -> ' + PDisplay(p.TesterSourceFor(ot)) + ' + ' +
              PDisplay(p.TesterProjectFor(ot)));
        if p.OutputDir <> '' then
          L('  output   = ' + PDisplay(p.OutputDir));
        if p.IntDir <> '' then
          L('  intdir   = ' + PDisplay(p.IntDir));
        L('  modes    = ' + ModesText(p));
        if p.Scan then
          L('  scan     = on, depth=' + IntToStr(p.ScanDepth));
        for j := 0 to p.UnitPathCount - 1 do
          L('  unitpath = ' + PDisplay(p.UnitPaths[j]));
        for j := 0 to p.UnitCount - 1 do
          L('  unit     = ' + PDisplay(p.Units[j]));
        for j := 0 to p.DefineCount - 1 do
          L('  define   = ' + p.Defines[j]);
        for j := 0 to p.RequireCount - 1 do
          L('  require  = ' + p.Requires[j]);
      end;
    Result := sb.ToString;
  finally
    DisposeObject(sb);
  end;
end;

end.
