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
{ ============================================================================
  pascal_make_tool - command line front end.

  pmmake <script> [options]

    --dry-run      parse the script and report what would be written
    --dump         print the parsed project model after parsing
    --build        compile every project file right after writing it
    --mode=<name>  build configuration to use (Debug, Release or a script mode)
    --rebuild      with --build: force a full rebuild (-B for lazbuild)
    --ignore-env   write project files even when this machine cannot build them
    --verbose      also show detail level messages
    --quiet        only show warnings and errors
    --doctor       environment check: FPC, Lazarus, Delphi, compilers, versions
    --report=<f>   with --doctor: also save the report to <f> (paste it into a
                   forum thread when asking for help)
    --help         this text

  A 'discover' block in the script walks a directory tree, finds every .dpr and
  .lpr and either generates the missing .dproj/.lpi next to it or corrects the
  one that is already there.  The summary then gains one line:
    corrected=<n> kept=<n>   files rewritten / left alone.

  --build-tree compiles a directory that already holds project files, without
  a script:
    pmmake --build-tree=D:\work --jobs=8 --mode=Release
  Every .lpi and .dproj below the directory is built, up to --jobs at a time
  (default: the number of processors), and each finished job is reported with
  its wall time.  A failing project does not stop the others; the summary and
  the exit code report the count.  --target picks one kind, --depth limits the
  walk, --log-dir keeps one full log per project.

  Exit codes: 0 = every project file was written, 1 = at least one failure,
  2 = usage error.  --doctor exits 0 when at least one toolchain is usable.
  ============================================================================ }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Parser, PM.Engine, PM.Toolchain, PM.EnvReport,
  PM.Tree, PM.Tester;

type
  TCliOptions = record
    Script: TPMStr;
    DryRun: boolean;
    Dump: boolean;
    Verbose: boolean;
    Quiet: boolean;
    Doctor: boolean;
    Build: boolean;
    Rebuild: boolean;
    IgnoreEnv: boolean;
    ReportFile: TPMStr;
    Mode: TPMStr;
    { --build-tree and its modifiers.  TreeDir = '' means "no tree build". }
    TreeDir: TPMStr;
    TreeJobs: integer;
    TreeLogDir: TPMStr;
    TreeLpi: boolean;
    TreeDproj: boolean;
    TreeDepth: integer;
    { --tester=<dir>: silent compile-only tester mode, no script needed. }
    TesterDir: TPMStr;
    TesterKeep: boolean;
  end;

  { The engine wants a method of object as log sink, so the console printer
    lives in a tiny class that reads the global options. }
  TCliLogSink = class
  public
    procedure Handle(kind: TPMLogKind; const msg: TPMStr);
  end;

var
  Opt: TCliOptions;
  { True when the usage text was printed on request; see ParseArgs. }
  HelpOnly: boolean;

procedure TCliLogSink.Handle(kind: TPMLogKind; const msg: TPMStr);
var
  prefix: string;
begin
  case kind of
    lkInfo: prefix := '';
    lkDetail:
      begin
        if not Opt.Verbose then
          exit;
        prefix := '  ';
      end;
    lkWarn: prefix := 'warning: ';
    lkError: prefix := 'error: ';
  end;
  if Opt.Quiet and (kind = lkInfo) then
    exit;
  WriteLn(prefix + string(msg));
end;

function ParseArgs: boolean;
var
  i: integer;
  a: TPMStr;
begin
  Result := true;
  Opt.Script := '';
  Opt.DryRun := false;
  Opt.Dump := false;
  Opt.Verbose := false;
  Opt.Quiet := false;
  Opt.Doctor := false;
  Opt.Build := false;
  Opt.Rebuild := false;
  Opt.IgnoreEnv := false;
  Opt.ReportFile := '';
  Opt.Mode := '';
  Opt.TreeDir := '';
  Opt.TreeJobs := 0;
  Opt.TreeLogDir := '';
  Opt.TreeLpi := true;
  Opt.TreeDproj := true;
  Opt.TreeDepth := 0;
  Opt.TesterDir := '';
  Opt.TesterKeep := false;
  { Printed help is a success, a bad command line is not.  Both paths leave
    ParseArgs through "exit(false)", so the reason is remembered here and turned
    into the right exit code by the caller. }
  HelpOnly := false;

  i := 1;
  while i <= ParamCount do
    begin
      a := ParamStr(i);
      if a = '--help' then
        begin
          WriteLn('pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]');
          WriteLn('                  [--ignore-env] [--verbose] [--quiet]');
          WriteLn('pmmake --doctor [--report=<file>]');
          WriteLn('pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]');
          WriteLn('                  [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]');
          WriteLn('pmmake --tester=<dir> [--target=lpi|dproj|both] [--mode=NAME] [--tester-keep]');
          WriteLn('  --tester silently generates a compile-only tester for the units below <dir>,');
          WriteLn('  compiles it (never runs it) and removes the temporary files again.');
          WriteLn('  a "discover" block in the script walks a folder, finds every .dpr/.lpr');
          WriteLn('  and generates or corrects the project file beside it.');
          WriteLn('  --build-tree compiles every .lpi/.dproj under <dir>, N at a time;');
          WriteLn('  with a script as well it generates first, then builds the tree.');
          HelpOnly := true;
          exit(false);
        end
      else if a = '--doctor' then
        Opt.Doctor := true
      else if a = '--ignore-env' then
        Opt.IgnoreEnv := true
      else if Copy(a, 1, 9) = '--report=' then
        begin
          { A saved report is only meaningful together with the check that
            produced it, so asking for the file implies --doctor. }
          Opt.ReportFile := Copy(a, 10, Length(a));
          Opt.Doctor := true;
        end
      else if a = '--dry-run' then
        Opt.DryRun := true
      else if a = '--dump' then
        Opt.Dump := true
      else if a = '--build' then
        Opt.Build := true
      else if a = '--rebuild' then
        Opt.Rebuild := true
      else if Copy(a, 1, 7) = '--mode=' then
        Opt.Mode := Copy(a, 8, Length(a))
      else if Copy(a, 1, 13) = '--build-tree=' then
        Opt.TreeDir := Copy(a, 14, Length(a))
      else if Copy(a, 1, 9) = '--tester=' then
        Opt.TesterDir := Copy(a, 10, Length(a))
      else if a = '--tester-keep' then
        Opt.TesterKeep := true
      else if Copy(a, 1, 7) = '--jobs=' then
        begin
          Opt.TreeJobs := StrToIntDef(Copy(a, 8, Length(a)), -1);
          if Opt.TreeJobs < 1 then
            begin
              WriteLn('error: --jobs needs a number between 1 and 64');
              exit(false);
            end;
          if Opt.TreeJobs > 64 then
            Opt.TreeJobs := 64;
        end
      else if Copy(a, 1, 10) = '--log-dir=' then
        Opt.TreeLogDir := Copy(a, 11, Length(a))
      else if Copy(a, 1, 9) = '--target=' then
        begin
          if SameText(Copy(a, 10, Length(a)), 'lpi') then
            begin
              Opt.TreeLpi := true;
              Opt.TreeDproj := false;
            end
          else if SameText(Copy(a, 10, Length(a)), 'dproj') then
            begin
              Opt.TreeLpi := false;
              Opt.TreeDproj := true;
            end
          else if SameText(Copy(a, 10, Length(a)), 'both') then
            begin
              Opt.TreeLpi := true;
              Opt.TreeDproj := true;
            end
          else
            begin
              WriteLn('error: --target must be lpi, dproj or both');
              exit(false);
            end;
        end
      else if Copy(a, 1, 8) = '--depth=' then
        begin
          Opt.TreeDepth := StrToIntDef(Copy(a, 9, Length(a)), -1);
          if Opt.TreeDepth < 1 then
            begin
              WriteLn('error: --depth needs a number >= 1');
              exit(false);
            end;
        end
      else if a = '--verbose' then
        Opt.Verbose := true
      else if a = '--quiet' then
        Opt.Quiet := true
      else if (Length(a) > 0) and (a[1] = '-') then
        begin
          WriteLn('error: unknown option ' + string(a));
          exit(false);
        end
      else
        Opt.Script := a;
      inc(i);
    end;

  if (Opt.Script = '') and (not Opt.Doctor) and (Opt.TreeDir = '') and (Opt.TesterDir = '') then
    begin
      WriteLn('pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]');
      WriteLn('                  [--ignore-env] [--verbose] [--quiet]');
      WriteLn('pmmake --doctor [--report=<file>]');
      WriteLn('pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]');
      WriteLn('                  [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]');
      WriteLn('pmmake --tester=<dir> [--target=lpi|dproj|both] [--mode=NAME] [--tester-keep]');
      WriteLn('  a "discover" block in the script walks a folder, finds every .dpr/.lpr');
      WriteLn('  and generates or corrects the project file beside it.');
      WriteLn('  --build-tree compiles every .lpi/.dproj under <dir>, N at a time;');
      WriteLn('  with a script as well it generates first, then builds the tree.');
      WriteLn('  --tester silently generates a compile-only tester for the units below <dir>,');
      WriteLn('  compiles it (never runs it) and removes the temporary files again.');
      HelpOnly := true;
      exit(false);
    end;
  if (Opt.TesterDir <> '') and (Opt.Script <> '') then
    begin
      WriteLn('error: --tester runs on a directory and does not take a script');
      exit(false);
    end;
  if (Opt.Mode <> '') and (not Opt.Build) and (Opt.TreeDir = '') and (Opt.TesterDir = '') then
    begin
      WriteLn('error: --mode only makes sense together with --build, --build-tree or --tester');
      exit(false);
    end;
  { The tree modifiers do nothing without a tree; saying so beats a batch that
    quietly ignored --jobs. }
  if (Opt.TreeDir = '') and ((Opt.TreeJobs <> 0) or (Opt.TreeLogDir <> '') or
    (Opt.TreeDepth <> 0)) then
    begin
      WriteLn('error: --jobs, --log-dir and --depth only make sense together with --build-tree');
      exit(false);
    end;
  if (Opt.TreeDir = '') and (Opt.TesterDir = '') and
    ((not Opt.TreeLpi) or (not Opt.TreeDproj)) then
    begin
      WriteLn('error: --target only makes sense together with --build-tree or --tester');
      exit(false);
    end;
  if (Opt.TesterDir = '') and Opt.TesterKeep then
    begin
      WriteLn('error: --tester-keep only makes sense together with --tester');
      exit(false);
    end;
end;

var
  sink: TCliLogSink;
  log: TPMLogger;
  engine: TPMMakeEngine;
  res: TPMMakeResult;
  script: TPMScript;
  parser: TPMScriptParser;
  chain: TPMToolchain;
  treeOpt: TPMTreeOptions;
  treeRes: TPMTreeResult;
  testerTargets: TPMTargets;
  unitsFound, testerOk, testerFail, testerSkip: integer;
begin
{$IFNDEF FPC}
  { Delphi's TextRec defaults to the system ANSI code page, while FPC's WriteLn
    emits UTF-8.  Pin both console streams to UTF-8 so the two builds produce
    the same bytes on stdout and a redirected log keeps non ASCII folder names
    intact instead of turning them into '?'. }
  SetTextCodePage(Output, 65001);
  SetTextCodePage(ErrOutput, 65001);
{$ENDIF}
  if not ParseArgs then
    begin
      { --help and a bare command line print the usage and are not errors; a
        wrong option is.  Tools that get this backwards break every caller that
        probes for a feature by calling --help. }
      if HelpOnly then
        ExitCode := 0
      else
        ExitCode := 2;
      exit;
    end;

  { Doctor mode needs no script: it only asks the machine what it has.  The
    report is printed verbatim and, on request, saved as plain text so the user
    can paste it into a forum thread. }
  if Opt.Doctor then
    begin
      chain := TPMToolchain.Create;
      try
        chain.Detect;
        Write(BuildEnvReport(chain, PMVersion));
        if Opt.ReportFile <> '' then
          begin
            if SaveEnvReport(chain, PMVersion, Opt.ReportFile) then
              WriteLn('report saved: ', string(Opt.ReportFile))
            else
              begin
                WriteLn('error: cannot write ', string(Opt.ReportFile));
                ExitCode := 1;
                exit;
              end;
          end;
        { A bare fpc is a usable toolchain here, so it must not turn into a
          failing exit code - scripts wrap --doctor to decide whether to go on. }
        if chain.CanBuildLpi or chain.CanBuildDproj or chain.Fpc.Found then
          ExitCode := 0
        else
          ExitCode := 1;
      finally
        DisposeObject(chain);
      end;
      exit;
    end;

  { Silent compile-only tester: generate a temporary tester below the given
    directory, call the compiler(s), remove the temporary files again. }
  if Opt.TesterDir <> '' then
    begin
      sink := TCliLogSink.Create;
      log := TPMLogger.Create;
      chain := TPMToolchain.Create;
      try
        log.OnLog := sink.Handle;
        log.ResetCounts;
        chain.Detect;
        testerTargets := [];
        if Opt.TreeLpi then
          include(testerTargets, potLazarus);
        if Opt.TreeDproj then
          include(testerTargets, potDelphi);
        RunSilentTester(Opt.TesterDir, Opt.Mode, testerTargets, Opt.TesterKeep,
          chain, log, unitsFound, testerOk, testerFail, testerSkip);
        WriteLn(Format('tester: units=%d ok=%d failed=%d skipped=%d',
          [unitsFound, testerOk, testerFail, testerSkip]));
        if (testerFail > 0) or (testerOk = 0) then
          ExitCode := 1
        else
          ExitCode := 0;
      finally
        DisposeObject(chain);
        DisposeObject(log);
        sink.Free;
      end;
      exit;
    end;

  { A directory build needs no script: the project files are already there.
    Given a script as well, the script runs first, so "correct the project files,
    then compile the whole tree" is still one command. }
  if Opt.TreeDir <> '' then
    begin
      sink := TCliLogSink.Create;
      log := TPMLogger.Create;
      chain := TPMToolchain.Create;
      try
        log.OnLog := sink.Handle;
        log.ResetCounts;
        chain.Detect;

        if Opt.Script <> '' then
          begin
            engine := TPMMakeEngine.Create;
            try
              engine.Log := log;
              engine.Toolchain := chain;
              engine.IgnoreEnv := Opt.IgnoreEnv;
              if Opt.DryRun then
                res := engine.DryRun(Opt.Script)
              else
                res := engine.Run(Opt.Script);
              WriteLn(Format('projects=%d dproj=%d lpi=%d failed=%d warnings=%d',
                [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed,
                 log.CountOf(lkWarn)]));
            finally
              DisposeObject(engine);
            end;
          end;

        DefaultTreeOptions(treeOpt);
        treeOpt.Root := Opt.TreeDir;
        treeOpt.Mode := Opt.Mode;
        treeOpt.Rebuild := Opt.Rebuild;
        treeOpt.DryRun := Opt.DryRun;
        if Opt.TreeJobs > 0 then
          treeOpt.MaxJobs := Opt.TreeJobs;
        treeOpt.LogDir := Opt.TreeLogDir;
        treeOpt.WantLpi := Opt.TreeLpi;
        treeOpt.WantDproj := Opt.TreeDproj;
        treeOpt.Depth := Opt.TreeDepth;

        treeRes := BuildTree(treeOpt, chain, log);

        WriteLn(Format('tree=%d ok=%d failed=%d skipped=%d jobs=%d elapsed=%.1fs',
          [treeRes.Found, treeRes.Built, treeRes.Failed, treeRes.Skipped,
           treeRes.Jobs, treeRes.Milliseconds / 1000]));

        if (treeRes.Failed > 0) or (treeRes.Found = 0) then
          ExitCode := 1
        else
          ExitCode := 0;
      finally
        DisposeObject(chain);
        DisposeObject(log);
        sink.Free;
      end;
      exit;
    end;

  sink := TCliLogSink.Create;
  log := TPMLogger.Create;
  engine := TPMMakeEngine.Create;
  try
    log.OnLog := sink.Handle;
    log.ResetCounts;
    engine.Log := log;
    engine.Build := Opt.Build;
    engine.Rebuild := Opt.Rebuild;
    engine.BuildMode := Opt.Mode;
    engine.IgnoreEnv := Opt.IgnoreEnv;

    if Opt.Dump then
      begin
        parser := TPMScriptParser.Create;
        script := nil;
        try
          parser.Log := log;
          script := parser.Load(Opt.Script);
          WriteLn(string(engine.Describe(script)));
        except
          on e: EPMScript do
            begin
              WriteLn('error: parse error at line ', e.LineNo, ': ', string(e.Message));
              ExitCode := 1;
              exit;
            end;
          on e: Exception do
            begin
              WriteLn('error: ', string(e.Message));
              ExitCode := 1;
              exit;
            end;
        end;
        if script <> nil then
          DisposeObject(script);
        DisposeObject(parser);
        ExitCode := 0;
        exit;
      end;

    if Opt.DryRun then
      res := engine.DryRun(Opt.Script)
    else
      res := engine.Run(Opt.Script);

    WriteLn(Format('projects=%d dproj=%d lpi=%d failed=%d warnings=%d',
      [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed, log.CountOf(lkWarn)]));
    { Only printed when a 'discover' block actually corrected or preserved
      something, so the output of a plain project run stays byte identical. }
    if (res.Corrected > 0) or (res.Kept > 0) then
      WriteLn(Format('corrected=%d kept=%d', [res.Corrected, res.Kept]));
    if res.Testers > 0 then
      WriteLn(Format('testers=%d testerbuilds=%d testerbuildfailed=%d',
        [res.Testers, res.TesterBuilds, res.TesterBuildFailed]));
    if Opt.Build then
      WriteLn(Format('builds=%d buildfailed=%d', [res.Builds, res.BuildFailed]));

    if (res.Failed > 0) or (res.BuildFailed > 0) or (res.TesterBuildFailed > 0) then
      ExitCode := 1
    else
      ExitCode := 0;
  finally
    DisposeObject(engine);
    DisposeObject(log);
    sink.Free;
  end;
end.
