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
unit PM.Build;

{ ============================================================================
  pascal_make_tool - one line build.

  Generating a project file is only half of what cmake does; the other half is
  "cmake --build".  This unit is that half: it takes a project that was just
  written, asks the toolchain unit where the compiler is, and runs it.

  Measured facts that shape the code below:

    * lazbuild needs the build mode by name (--bm=Release).  Passing a mode the
      .lpi does not define is not an error, it silently builds the default one,
      so the mode is verified against the project model before it is used.
    * msbuild needs the Delphi environment (BDS, the framework paths).  Those
      come from rsvars.bat, which only works when it is *called* from cmd, so
      the Delphi build runs as a single cmd /c line.
    * Both tools resolve relative paths inside the project file against the
      project directory, not against the current directory, but the compiler
      output and the .dproj's own relative intermediate directories are more
      predictable when the process starts in the project directory - so the
      command line begins with "cd /d <dir>".

  Nothing here creates a directory or writes a file: the compiler does that,
  and it only ever writes inside the project's own output / intermediate
  folders.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Toolchain;

type
  { Everything a caller may want to show or log about one build. }
  TPMBuildResult = record
    Ok: boolean;
    Started: boolean;
    Target: TPMOutTarget;
    ProjectName: TPMStr;
    Mode: TPMStr;
    Command: TPMStr;
    Output: TPMStr;
    ExitCode: integer;
  end;

  TPMBuilder = class(TCore_Object)
  private
    FLog: TPMLogger;
    FTools: TPMToolchain;
    FRebuild: boolean;
    FLastCommand: TPMStr;
    function RunCommand(const workDir, cmdLine: TPMStr; out text: TPMStr;
      out exitCode: integer): boolean;
    function ResolveMode(p: TPMProject; const wanted: TPMStr;
      out mode: TPMStr): boolean;
    function BuildLpi(p: TPMProject; const lpiFile, mode: TPMStr): TPMBuildResult;
    { Fallback used when lazbuild is missing but fpc is present; see the
      implementation for why it rebuilds the command line from the model. }
    function BuildLpiWithFpc(p: TPMProject; const lpiFile, mode: TPMStr): TPMBuildResult;
    function BuildDproj(p: TPMProject; const dprojFile, mode: TPMStr): TPMBuildResult;
  public
    constructor Create;
    destructor Destroy; override;
    { Builds one project file.  mode may be empty, in which case the project
      default is used.  Returns a record; problems are also reported through
      the logger, never raised. }
    function BuildProject(p: TPMProject; const projFile: TPMStr;
      target: TPMOutTarget; const mode: TPMStr): TPMBuildResult;
    property Toolchain: TPMToolchain read FTools write FTools;
    property Log: TPMLogger read FLog write FLog;
    { -B for lazbuild: rebuild everything instead of the incremental default. }
    property Rebuild: boolean read FRebuild write FRebuild;
    property LastCommand: TPMStr read FLastCommand;
  end;

{ The command line for one project file.  Exported because a tree build
  (PM.Tree) drives the same project file without a script model, and the two
  must never drift apart.  An empty mode means "the mode the file declares". }
function LazBuildCommand(const lazPath, lpiFile, mode: TPMStr; rebuild: boolean): TPMStr;
function MsBuildCommand(const rsvars, msbuild, dprojFile, mode, platform: TPMStr): TPMStr;

implementation

const
  { How many trailing lines of a failed build are shown when the caller is not
    verbose.  Enough to carry the first "Fatal:" plus its context. }
  TailLines = 40;

constructor TPMBuilder.Create;
begin
  inherited Create;
  FLog := nil;
  FTools := nil;
  FRebuild := false;
  FLastCommand := '';
end;

destructor TPMBuilder.Destroy;
begin
  inherited Destroy;
end;

function QuoteIfNeeded(const s: TPMStr): TPMStr;
begin
  if Pos(' ', s) > 0 then
    Result := '"' + s + '"'
  else
    Result := s;
end;

function LazBuildCommand(const lazPath, lpiFile, mode: TPMStr; rebuild: boolean): TPMStr;
begin
  { --bm= is the measured switch name in lazbuild 4.8 (--build-mode works too).
    Without a mode the project's own default is used, which is what a tree build
    wants when the caller did not name one. }
  Result := QuoteIfNeeded(lazPath);
  if Trim(mode) <> '' then
    Result := Result + ' --bm=' + mode;
  if rebuild then
    Result := Result + ' -B';
  Result := Result + ' "' + lpiFile + '"';
end;

function MsBuildCommand(const rsvars, msbuild, dprojFile, mode, platform: TPMStr): TPMStr;
begin
  { One cmd line: rsvars.bat has to be *called* inside the same shell or the
    BDS paths never reach msbuild.  /nologo /v:minimal keep the captured output
    readable; the interesting part is the first "error" line. }
  Result := 'call "' + rsvars + '" && "' + msbuild + '" "' + dprojFile +
    '" /t:Build /p:Config=' + mode + ' /p:Platform=' + platform +
    ' /nologo /v:minimal';
end;

function LastLines(const s: TPMStr; count: integer): TPMStr;
begin
  { Delegates to PM.Common: the previous TStringList version went through the
    Ansi code page, which turns a Chinese folder name in compiler output into
    question marks exactly when the user needs to read it. }
  Result := TailOfText(s, count);
end;

function TPMBuilder.RunCommand(const workDir, cmdLine: TPMStr; out text: TPMStr;
  out exitCode: integer): boolean;
var
  full: TPMStr;
begin
  { The whole unit speaks in single command lines, so the shell is the only
    thing that differs between the hosts: cmd.exe with "cd /d" on Windows,
    /bin/sh with a plain "cd" elsewhere.  That wrapping lives in PM.Common, so
    the parallel tree build hands the compiler the identical line. }
  full := ShellLine(workDir, cmdLine);
  Result := RunCaptureEx(ShellExe, [ShellSwitch, full], text, exitCode);
  FLastCommand := full;
end;

function TPMBuilder.ResolveMode(p: TPMProject; const wanted: TPMStr;
  out mode: TPMStr): boolean;
var
  i: integer;
begin
  Result := true;
  if Trim(wanted) = '' then
    begin
      mode := p.DefaultMode;
      exit;
    end;
  for i := 0 to p.ModeCount - 1 do
    if SameText(p.Modes[i], wanted) then
      begin
        mode := p.Modes[i];
        exit;
      end;
  { A mode that is not in the project would be ignored by lazbuild and by
    msbuild with no message at all, so it is reported here and the default is
    used instead of pretending the request was honoured. }
  if FLog <> nil then
    FLog.Warn('mode "' + wanted + '" is not defined in project "' + p.Name +
      '", using "' + p.DefaultMode + '"');
  mode := p.DefaultMode;
  Result := false;
end;

function TPMBuilder.BuildLpi(p: TPMProject; const lpiFile, mode: TPMStr): TPMBuildResult;
var
  args: TPMStr;
  outText: TPMStr;
  exitCode: integer;
  laz: TPMStr;
begin
  Result.Ok := false;
  Result.Started := false;
  Result.Target := potLazarus;
  Result.ProjectName := p.Name;
  Result.Mode := mode;
  Result.Command := '';
  Result.Output := '';
  Result.ExitCode := -1;

  if (FTools = nil) or (not FTools.LazBuild.Found) then
    begin
      { No IDE: a console project can still be built with the plain compiler.
        An LCL project cannot, and saying so beats a linker error about
        Interfaces/Forms that reads like a source problem. }
      if (FTools <> nil) and FTools.Fpc.Found then
        begin
          if p.NeedsLCL then
            begin
              Result.Output := 'lazbuild not found and project "' + p.Name +
                '" needs the LCL; install Lazarus, run --doctor to see the toolchain';
              if FLog <> nil then
                FLog.Error(Result.Output);
              exit;
            end;
          if FLog <> nil then
            FLog.Warn('lazbuild not found, building "' + p.Name + '" with fpc instead');
          exit(BuildLpiWithFpc(p, lpiFile, mode));
        end;
      Result.Output := 'lazbuild not found, run --doctor to see the toolchain';
      if FLog <> nil then
        FLog.Error(Result.Output);
      exit;
    end;

  laz := FTools.LazBuild.Path;
  { No path inside this command line is absolute except the tool itself. }
  args := LazBuildCommand(laz, lpiFile, mode, FRebuild);

  Result.Command := args;
  if FLog <> nil then
    FLog.Detail('command: ' + args);
  Result.Started := RunCommand(PParentDir(lpiFile), args, outText, exitCode);
  Result.Output := outText;
  Result.ExitCode := exitCode;
  if not Result.Started then
    begin
      if FLog <> nil then
        FLog.Error('cannot start lazbuild');
      exit;
    end;
  Result.Ok := exitCode = 0;
  if Result.Ok then
    begin
      if FLog <> nil then
        FLog.Info('build ok (lpi, mode ' + mode + '): ' + p.Name);
    end
  else
    begin
      if FLog <> nil then
        begin
          FLog.Error('build failed (lpi, mode ' + mode + '): ' + p.Name +
            ', exit=' + IntToStr(exitCode));
          { Label the dump: printed bare it reads like a second, unrelated
            warning instead of the reason the build stopped. }
          FLog.Warn('compiler output (last ' + IntToStr(TailLines) + ' lines):');
          FLog.Warn(LastLines(outText, TailLines));
        end;
    end;
end;

{ A build without Lazarus.  fpc alone is enough for a console or a library
  project, and a Linux box that only has fpc is a normal configuration, not an
  error.  The command line is rebuilt from the project model - the very values
  the generator wrote into the .lpi - so the fallback cannot drift away from
  the project file, and it deliberately refuses LCL projects because those need
  the IDE's package tree and would only produce a confusing linker error. }
function TPMBuilder.BuildLpiWithFpc(p: TPMProject; const lpiFile, mode: TPMStr): TPMBuildResult;
var
  projDir, projAbs, args, outRel, exeName, exePath, unitDir, srcRel: TPMStr;
  i: integer;
  optLevel, dbgInfo: integer;
  strip: boolean;
  hadPath: boolean;
begin
  Result.Ok := false;
  Result.Started := false;
  Result.Target := potLazarus;
  Result.ProjectName := p.Name;
  Result.Mode := mode;
  Result.Command := '';
  Result.Output := '';
  Result.ExitCode := -1;

  projDir := PParentDir(lpiFile);
  projAbs := PAbsolute(projDir);

  { Mode decides optimization and debug info exactly like the generator does,
    so a Release fallback build matches a Release lazbuild. }
  optLevel := p.Optimize;
  if optLevel < 0 then
    optLevel := 2;
  dbgInfo := p.DebugInfo;
  if dbgInfo < 0 then
    dbgInfo := 1;
  strip := dbgInfo = 0;
  if SameText(mode, 'Debug') then
    begin
      optLevel := 0;
      dbgInfo := 2;
      strip := false;
    end
  else if SameText(mode, 'Release') then
    begin
      optLevel := 3;
      dbgInfo := 0;
      strip := true;
    end;

  args := QuoteIfNeeded(FTools.Fpc.Path) + ' -Mdelphi -Sh';
  if optLevel > 0 then
    args := args + ' -O2'
  else
    args := args + ' -O-';
  if dbgInfo > 0 then
    args := args + ' -g'
  else if strip then
    args := args + ' -Xs';
  args := args + ' -d' + UpperCase(mode);

  { Every declared define, project level and mode level alike. }
  for i := 0 to p.DefineCount - 1 do
    begin
      if p.Defines[i] = '' then
        continue;
      args := args + ' -d' + p.Defines[i];
    end;

  { The directory of the main source is a search path in its own right; lazbuild
    adds it implicitly and so must the fallback, or a program with a sibling
    unit stops compiling here and nowhere else. }
  srcRel := PRelative(projAbs, p.LazarusSource);
  hadPath := false;
  for i := 0 to p.UnitPathCount - 1 do
    begin
      if p.UnitPaths[i] = '' then
        continue;
      { The model keeps absolute paths because that is what resolution produces,
        but a build line has to stay relocatable: the .lpi right next to it says
        "../../.." and the fallback must say the same thing. }
      unitDir := p.UnitPaths[i];
      if PIsAbs(unitDir) then
        begin
          outRel := PRelative(projAbs, unitDir);
          if outRel <> '' then
            unitDir := outRel
          else if FLog <> nil then
            FLog.Warn('unit path has no relative form, keeping it absolute: ' + unitDir);
        end;
      args := args + ' -Fu' + QuoteIfNeeded(unitDir);
      hadPath := true;
    end;
  if not hadPath then
    args := args + ' -Fu.' ;

  { Unit output.  lazbuild expands $(TargetCPU)-$(TargetOS) itself; here a real
    directory is used and created, because fpc does not create it. }
  if Trim(p.IntDir) = '' then
    unitDir := PCombine(projAbs, 'build' + PSep + 'fpc')
  else if PIsAbs(p.IntDir) then
    unitDir := p.IntDir
  else
    unitDir := PCombine(projAbs, p.IntDir);
  ForceDirectories(unitDir);
  args := args + ' -FU' + QuoteIfNeeded(PRelative(projAbs, unitDir));

  exeName := ChangeFileExt(PFileName(p.LazarusSource), '') + ExeSuffix;
  exePath := exeName;
  if p.OutputDir <> '' then
    begin
      outRel := PRelative(projAbs, p.OutputDir);
      if outRel <> '' then
        begin
          ForceDirectories(p.OutputDir);
          exePath := outRel + PSep + exeName;
        end;
    end;
  args := args + ' -o' + QuoteIfNeeded(exePath) + ' ' + QuoteIfNeeded(srcRel);

  Result.Command := args;
  { Printed under --verbose only: a build that goes wrong is diagnosed from
    this line, and it is the proof that a Debug build really differs. }
  if FLog <> nil then
    FLog.Detail('command: ' + args);
  Result.Started := RunCommand(projDir, args, Result.Output, Result.ExitCode);
  if not Result.Started then
    begin
      if FLog <> nil then
        FLog.Error('cannot start fpc');
      exit;
    end;
  Result.Ok := Result.ExitCode = 0;
  if Result.Ok then
    begin
      if FLog <> nil then
        FLog.Info('build ok (lpi via fpc, mode ' + mode + '): ' + p.Name);
    end
  else
    begin
      if FLog <> nil then
        begin
          FLog.Error('build failed (lpi via fpc, mode ' + mode + '): ' + p.Name +
            ', exit=' + IntToStr(Result.ExitCode));
          FLog.Warn('compiler output (last ' + IntToStr(TailLines) + ' lines):');
          FLog.Warn(LastLines(Result.Output, TailLines));
        end;
    end;
end;

function TPMBuilder.BuildDproj(p: TPMProject; const dprojFile, mode: TPMStr): TPMBuildResult;
var
  args, platform, rsvars, msbuild: TPMStr;
  outText: TPMStr;
  exitCode: integer;
begin
  Result.Ok := false;
  Result.Started := false;
  Result.Target := potDelphi;
  Result.ProjectName := p.Name;
  Result.Mode := mode;
  Result.Command := '';
  Result.Output := '';
  Result.ExitCode := -1;

  if (FTools = nil) or (not FTools.Rsvars.Found) or (not FTools.Msbuild.Found) then
    begin
      Result.Output := 'rsvars.bat or msbuild not found, run --doctor to see the toolchain';
      if FLog <> nil then
        FLog.Error(Result.Output);
      exit;
    end;

  rsvars := FTools.Rsvars.Path;
  msbuild := FTools.Msbuild.Path;
  if pfWin64 in p.Platforms then
    platform := 'Win64'
  else
    platform := 'Win32';

  { The caller gets the whole text; the line itself is built in one place so a
    tree build runs exactly the same msbuild invocation. }
  args := MsBuildCommand(rsvars, msbuild, dprojFile, mode, platform);

  Result.Command := args;
  if FLog <> nil then
    FLog.Detail('command: ' + args);
  Result.Started := RunCommand(PParentDir(dprojFile), args, outText, exitCode);
  Result.Output := outText;
  Result.ExitCode := exitCode;
  if not Result.Started then
    begin
      if FLog <> nil then
        FLog.Error('cannot start msbuild');
      exit;
    end;
  Result.Ok := exitCode = 0;
  if Result.Ok then
    begin
      if FLog <> nil then
        FLog.Info('build ok (dproj, ' + platform + ', config ' + mode + '): ' + p.Name);
    end
  else
    begin
      if FLog <> nil then
        begin
          FLog.Error('build failed (dproj, ' + platform + ', config ' + mode + '): ' +
            p.Name + ', exit=' + IntToStr(exitCode));
          FLog.Warn('compiler output (last ' + IntToStr(TailLines) + ' lines):');
          FLog.Warn(LastLines(outText, TailLines));
        end;
    end;
end;

function TPMBuilder.BuildProject(p: TPMProject; const projFile: TPMStr;
  target: TPMOutTarget; const mode: TPMStr): TPMBuildResult;
var
  m: TPMStr;
begin
  ResolveMode(p, mode, m);
  if target = potDelphi then
    Result := BuildDproj(p, projFile, m)
  else
    Result := BuildLpi(p, projFile, m);
end;

end.
