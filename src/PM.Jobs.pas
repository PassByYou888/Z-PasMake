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
unit PM.Jobs;

{ ============================================================================
  pascal_make_tool - running many build commands at the same time.

  A directory of forty projects is forty independent compilers, and building
  them one after the other leaves fifteen of sixteen cores idle.  This unit is
  the smallest thing that turns a list of command lines into that many
  processes with a cap on how many may run at once.

  Design notes that matter:

    * One thread per running slot, not one per job.  A worker pulls the next
      unfinished index from a shared counter, so a tree of two hundred projects
      still uses at most N threads, and a slow project does not hold a slot
      that another one could use.
    * Completion is reported on the calling thread.  The workers only store
      their result under a lock; Run() polls, and calls OnFinished from the
      thread that called Run().  A console writer or a VCL form therefore never
      has to defend itself against a callback from a foreign thread.
    * Each job captures its own output (RunCaptureEx already merges stderr into
      stdout), so the lines of two compilers can never interleave inside a
      sentence.  What a caller prints is decided per finished job, not streamed.
    * A process that cannot even be started is recorded as a failure with exit
      code -1.  Without that the poll loop would wait for a job that will never
      report.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes, SyncObjs,
  PM.Core, PM.Status,
  PM.Common, PM.Toolchain;

type
  TPMJobState = (jstPending, jstOk, jstFailed);

  { What one job produced.  Text holds stdout and stderr merged, exactly as the
    compiler wrote them; only the caller knows how much of it to show. }
  TPMJobOutcome = record
    State: TPMJobState;
    ExitCode: integer;
    Milliseconds: Int64;
    Text: TPMStr;
  end;

  TPMJobFinishedEvent = procedure(index: integer) of object;

  TPMJobRunner = class;

  { One running slot.  Created suspended so the caller can start all slots at
    the same moment; it then loops until the runner has no jobs left. }
  TPMJobThread = class(TThread)
  private
    FRunner: TPMJobRunner;
  protected
    procedure Execute; override;
  public
    constructor Create(runner: TPMJobRunner);
  end;

  TPMJobRunner = class(TObject)
  private
    FNames: array of TPMStr;
    FDirs: array of TPMStr;
    FCmds: array of TPMStr;
    FOut: array of TPMJobOutcome;
    FReported: array of boolean;
    FLock: TCriticalSection;
    FNext: integer;
    FOnFinished: TPMJobFinishedEvent;
    function TakeNext: integer;
    procedure Finish(index: integer; const res: TPMJobOutcome);
    function NameOf(index: integer): TPMStr;
    function WorkDirOf(index: integer): TPMStr;
    function CommandOf(index: integer): TPMStr;
  public
    constructor Create;
    destructor Destroy; override;
    { Appends one command.  The index is stable and is what the callback and
      OutcomeOf() use. }
    function Add(const caption, workDir, command: TPMStr): integer;
    function Count: integer;
    function OutcomeOf(index: integer): TPMJobOutcome;
    { Runs every job with at most maxParallel processes at a time and returns
      how many of them failed.  Not reentrant: one Run per runner. }
    function Run(maxParallel: integer): integer;
    property OnFinished: TPMJobFinishedEvent read FOnFinished write FOnFinished;
  end;

{ How many builds to run at once on this machine by default.  Read from the
  environment instead of asking the RTL, because TThread.ProcessorCount is not
  available in every compiler this unit has to survive. }
function DefaultParallelism: integer;

implementation

const
  { Polling interval of Run().  Long enough to cost nothing on a batch of two
    projects, short enough that a finished build is reported immediately. }
  PollMs = 20;

  { Measured on a 16 core machine, 18 projects, full rebuild: 1 job 11.6 s,
    4 jobs 3.3 s, 8 jobs 2.3 s, 16 jobs 5.7 s.  Past eight the compilers spend
    their time queueing for memory and disk, so the default stops there and a
    caller who knows better passes --jobs. }
  MaxDefaultJobs = 8;

constructor TPMJobThread.Create(runner: TPMJobRunner);
begin
  inherited Create(true);
  FreeOnTerminate := false;
  FRunner := runner;
end;

procedure TPMJobThread.Execute;
var
  idx, code: integer;
  res: TPMJobOutcome;
  text: TPMStr;
  started: Int64;
begin
  while not Terminated do
    begin
      idx := FRunner.TakeNext;
      if idx < 0 then
        break;
      started := TickMs;
      text := '';
      code := -1;
      try
        RunCaptureEx(ShellExe, [ShellSwitch, ShellLine(FRunner.WorkDirOf(idx),
          FRunner.CommandOf(idx))], text, code);
      except
        { Report rather than die: a dead worker would leave Run() waiting for a
          job that never finishes. }
        text := 'cannot run: ' + FRunner.CommandOf(idx);
        code := -1;
      end;
      res.Text := text;
      res.ExitCode := code;
      res.Milliseconds := Int64(TickMs - started);
      if code = 0 then
        res.State := jstOk
      else
        res.State := jstFailed;
      FRunner.Finish(idx, res);
    end;
end;

constructor TPMJobRunner.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FNext := 0;
  FOnFinished := nil;
end;

destructor TPMJobRunner.Destroy;
begin
  if FLock <> nil then
    FLock.Free;
  inherited Destroy;
end;

function TPMJobRunner.Add(const caption, workDir, command: TPMStr): integer;
begin
  FLock.Enter;
  try
    Result := Length(FNames);
    SetLength(FNames, Result + 1);
    SetLength(FDirs, Result + 1);
    SetLength(FCmds, Result + 1);
    SetLength(FOut, Result + 1);
    FNames[Result] := caption;
    FDirs[Result] := workDir;
    FCmds[Result] := command;
    FOut[Result].State := jstPending;
    FOut[Result].ExitCode := -1;
    FOut[Result].Milliseconds := 0;
    FOut[Result].Text := '';
  finally
    FLock.Leave;
  end;
end;

function TPMJobRunner.Count: integer;
begin
  FLock.Enter;
  try
    Result := Length(FNames);
  finally
    FLock.Leave;
  end;
end;

function TPMJobRunner.NameOf(index: integer): TPMStr;
begin
  if (index >= 0) and (index < Length(FNames)) then
    Result := FNames[index]
  else
    Result := '';
end;

function TPMJobRunner.WorkDirOf(index: integer): TPMStr;
begin
  if (index >= 0) and (index < Length(FDirs)) then
    Result := FDirs[index]
  else
    Result := '';
end;

function TPMJobRunner.CommandOf(index: integer): TPMStr;
begin
  if (index >= 0) and (index < Length(FCmds)) then
    Result := FCmds[index]
  else
    Result := '';
end;

function TPMJobRunner.OutcomeOf(index: integer): TPMJobOutcome;
begin
  FLock.Enter;
  try
    if (index >= 0) and (index < Length(FOut)) then
      Result := FOut[index]
    else
      begin
        Result.State := jstPending;
        Result.ExitCode := -1;
        Result.Milliseconds := 0;
        Result.Text := '';
      end;
  finally
    FLock.Leave;
  end;
end;

function TPMJobRunner.TakeNext: integer;
begin
  FLock.Enter;
  try
    if FNext < Length(FNames) then
      begin
        Result := FNext;
        inc(FNext);
      end
    else
      Result := -1;
  finally
    FLock.Leave;
  end;
end;

procedure TPMJobRunner.Finish(index: integer; const res: TPMJobOutcome);
begin
  FLock.Enter;
  try
    if (index >= 0) and (index < Length(FOut)) then
      FOut[index] := res;
  finally
    FLock.Leave;
  end;
end;

function TPMJobRunner.Run(maxParallel: integer): integer;
var
  workers: array of TPMJobThread;
  fresh: array of integer;
  i, n, slots, pendingCount: integer;
  stillRunning: boolean;
begin
  Result := 0;
  n := Length(FNames);
  if n = 0 then
    exit;

  if maxParallel < 1 then
    maxParallel := 1;
  slots := maxParallel;
  if slots > n then
    slots := n;

  SetLength(FReported, n);
  for i := 0 to n - 1 do
    FReported[i] := false;

  SetLength(workers, slots);
  for i := 0 to slots - 1 do
    workers[i] := TPMJobThread.Create(Self);
  try
    for i := 0 to slots - 1 do
      workers[i].Start;

    repeat
      Sleep(PollMs);

      { Collect what finished during the last interval, then report it with the
        lock released so the caller's printing cannot block a worker. }
      SetLength(fresh, 0);
      FLock.Enter;
      try
        for i := 0 to n - 1 do
          if (not FReported[i]) and (FOut[i].State <> jstPending) then
            begin
              FReported[i] := true;
              SetLength(fresh, Length(fresh) + 1);
              fresh[High(fresh)] := i;
            end;
      finally
        FLock.Leave;
      end;
      for i := 0 to High(fresh) do
        if Assigned(FOnFinished) then
          FOnFinished(fresh[i]);

      pendingCount := 0;
      FLock.Enter;
      try
        for i := 0 to n - 1 do
          if FOut[i].State = jstPending then
            inc(pendingCount);
      finally
        FLock.Leave;
      end;
      stillRunning := pendingCount > 0;
    until not stillRunning;
  finally
    for i := 0 to slots - 1 do
      if workers[i] <> nil then
        begin
          workers[i].WaitFor;
          workers[i].Free;
        end;
  end;

  for i := 0 to n - 1 do
    if FOut[i].State = jstFailed then
      inc(Result);
end;

function DefaultParallelism: integer;
var
  s: TPMStr;
  v, i: integer;
begin
  s := GetEnvironmentVariable('NUMBER_OF_PROCESSORS');
  v := 0;
  for i := 1 to Length(s) do
    if (s[i] >= '0') and (s[i] <= '9') then
      v := v * 10 + (Ord(s[i]) - Ord('0'))
    else
      begin
        v := 0;
        break;
      end;
  if v < 1 then
    v := 4;
  if v > MaxDefaultJobs then
    v := MaxDefaultJobs;
  Result := v;
end;

end.
