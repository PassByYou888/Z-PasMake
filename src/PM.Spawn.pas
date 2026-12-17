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
unit PM.Spawn;

{ ============================================================================
  pascal_make_tool - run a child process and capture what it printed.

  One job per call: start exe with args, merge stderr into stdout, collect the
  bytes until the child closes the pipe, and return its exit code.  This is the
  only place in the tool that talks to the OS process API, which is why it has
  two bodies:

    * FPC / Lazarus: the RTL's TProcess (used on Windows and POSIX alike);
    * Delphi: Winapi.Windows CreateProcess + one anonymous pipe shared by
      stdout and stderr.  Modern Delphi still has no TProcess, and pulling in
      an external process library just for this would be a dependency the tool
      does not need.

  The contract is identical for both bodies:
    Result = false  -> the process could not be started at all (exitCode = -1)
    Result = true   -> text holds stdout+stderr as text, exitCode its exit code
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core,
  PM.Common;

{ Runs exe with args, merging stderr into stdout.  False means the process
  could not be started; a tool that starts and prints nothing is a success with
  empty text and exitCode 0.  A bare name ("cmd.exe") is left to the OS loader,
  which searches PATH; only a path that names a directory has to exist. }
function SpawnCapture(const exe: TPMStr; const args: array of TPMStr;
  out text: TPMStr; out exitCode: integer): boolean;

implementation

{$IFDEF FPC}

uses
  process;

function SpawnCapture(const exe: TPMStr; const args: array of TPMStr;
  out text: TPMStr; out exitCode: integer): boolean;
var
  p: TProcess;
  i: integer;
  buf: array [0 .. 8191] of byte;
  n: longint;
  acc: TMemoryStream;
  acc8: AnsiString;
begin
  Result := false;
  text := '';
  exitCode := -1;
  acc8 := '';
  { A bare name ("cmd.exe") is left to the OS loader, which searches PATH; only
    a path that names a directory has to exist.  Refusing a bare name here made
    every "cmd /c ..." build fail with "cannot start" while the same command
    ran fine from a shell. }
  if (ExtractFileDir(exe) <> '') and (not FileExists(exe)) then
    exit;
  p := TProcess.Create(nil);
  acc := TMemoryStream.Create;
  try
    p.Executable := exe;
    for i := low(args) to high(args) do
      p.Parameters.Add(args[i]);
    { poStderrToOutPut is not optional: dcc64 writes its banner to stderr, so a
      perfectly healthy Delphi install would look versionless without it. }
    p.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
    try
      p.Execute;
    except
      exit;
    end;
    repeat
      n := p.Output.Read(buf, SizeOf(buf));
      if n > 0 then
        acc.Write(buf, n);
    until (n <= 0) and (not p.Running);
    p.WaitOnExit;
    { Read after WaitOnExit: ExitStatus is only meaningful once the process is
      gone, and a compile can take minutes. }
    exitCode := p.ExitStatus;
    if acc.Size > 0 then
      begin
        { Bytes in, text out: reading straight into a UnicodeString buffer would
          copy byte counts into wide chars and turn "37.0" into noise.  The
          child writes in the console code page, so decode once, explicitly. }
        SetLength(acc8, acc.Size);
        acc.Position := 0;
        acc.ReadBuffer(acc8[1], acc.Size);
        text := TPMStr(acc8);
        acc8 := '';
      end;
    Result := true;
  finally
    DisposeObject(acc);
    DisposeObject(p);
  end;
end;

{$ELSE}

uses
  Winapi.Windows;

{ Quotes one argument so that CommandLineToArgvW / the child's RTL parses it
  back as the same string.  Rules (Microsoft "Parsing C++ Command-Line
  Arguments"): a run of backslashes before a quote is doubled, and the quote
  itself is escaped; a run of backslashes before the closing quote is doubled
  as well. }
function QuoteArg(const a: TPMStr): TPMStr;
var
  i, slashes: integer;
  needQuote: boolean;
begin
  needQuote := (a = '') or (Pos(' ', a) > 0) or (Pos(#9, a) > 0) or (Pos('"', a) > 0);
  if not needQuote then
    exit(a);
  Result := '"';
  slashes := 0;
  for i := 1 to Length(a) do
    begin
      if a[i] = '\' then
        inc(slashes)
      else if a[i] = '"' then
        begin
          { Double the pending backslashes, then escape the quote. }
          Result := Result + StringOfChar('\', slashes * 2 + 1) + '"';
          slashes := 0;
        end
      else
        begin
          Result := Result + StringOfChar('\', slashes) + a[i];
          slashes := 0;
        end;
    end;
  { Backslashes before the closing quote must be doubled. }
  Result := Result + StringOfChar('\', slashes * 2) + '"';
end;

{ Builds the single command line CreateProcess takes.  Only exe is quoted; the
  arguments were already written with their spaces quoted where needed, so a
  second quoting pass would double the quotes. }
function BuildCmdLine(const exe: TPMStr; const args: array of TPMStr): TPMStr;
var
  i: integer;
  s: TPMStr;
begin
  if Pos(' ', exe) > 0 then
    s := QuoteArg(exe)
  else
    s := exe;
  for i := low(args) to high(args) do
    s := s + ' ' + args[i];
  Result := s;
end;

function SpawnCapture(const exe: TPMStr; const args: array of TPMStr;
  out text: TPMStr; out exitCode: integer): boolean;
var
  sa: TSecurityAttributes;
  si: TStartupInfoW;
  pi: TProcessInformation;
  rPipe, wPipe: THandle;
  cmdLine: TPMStr;
  pExe: PWideChar;
  lpH: THandle;
  buf: array [0 .. 8191] of byte;
  got: DWORD;
  acc: TMemoryStream;
  acc8: AnsiString;
  waitRes: DWORD;
  code: DWORD;
begin
  Result := false;
  text := '';
  exitCode := -1;
  acc8 := '';
  if (ExtractFileDir(exe) <> '') and (not FileExists(exe)) then
    exit;

  { One inherited pipe: the child's stdout and stderr are both its write end,
    so bytes arrive in the order the child wrote them (same as poStderrToOutPut). }
  ZeroMemory(@sa, SizeOf(sa));
  sa.nLength := SizeOf(sa);
  sa.bInheritHandle := true;
  if not CreatePipe(rPipe, wPipe, @sa, 0) then
    exit;
  SetHandleInformation(rPipe, HANDLE_FLAG_INHERIT, 0);

  FillChar(si, SizeOf(si), 0);
  si.cb := SizeOf(si);
  si.dwFlags := STARTF_USESTDHANDLES or STARTF_USESHOWWINDOW;
  si.wShowWindow := SW_HIDE;
  si.hStdOutput := wPipe;
  si.hStdError := wPipe;
  lpH := GetStdHandle(STD_INPUT_HANDLE);
  if lpH = 0 then
    lpH := INVALID_HANDLE_VALUE;
  si.hStdInput := lpH;

  cmdLine := BuildCmdLine(exe, args);
  { A bare name has no directory part; pass nil application so the loader
    searches PATH.  With a full path pass it as application as well, which is
    what makes "cmd.exe" style dot-less resolution behave predictably. }
  if ExtractFileDir(exe) = '' then
    pExe := nil
  else
    pExe := PWideChar(exe);

  UniqueString(cmdLine);
  FillChar(pi, SizeOf(pi), 0);
  if not CreateProcessW(pExe, PWideChar(cmdLine), nil, nil, true,
    CREATE_NO_WINDOW, nil, nil, si, pi) then
    begin
      CloseHandle(rPipe);
      CloseHandle(wPipe);
      exit;
    end;

  { The parent must drop its copy of the write end, or ReadFile never sees EOF. }
  CloseHandle(wPipe);
  acc := TMemoryStream.Create;
  try
    repeat
      got := 0;
      if not ReadFile(rPipe, buf[0], SizeOf(buf), got, nil) then
        break;
      if got = 0 then
        break;
      acc.WriteBuffer(buf[0], got);
    until false;
    CloseHandle(rPipe);
    rPipe := INVALID_HANDLE_VALUE;

    waitRes := WaitForSingleObject(pi.hProcess, INFINITE);
    if waitRes <> WAIT_OBJECT_0 then
      exitCode := -1
    else if not GetExitCodeProcess(pi.hProcess, code) then
      exitCode := -1
    else
      exitCode := integer(code);

    if acc.Size > 0 then
      begin
        SetLength(acc8, acc.Size);
        acc.Position := 0;
        acc.ReadBuffer(acc8[1], acc.Size);
        text := TPMStr(acc8);
        acc8 := '';
      end;
    Result := true;
  finally
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    if rPipe <> INVALID_HANDLE_VALUE then
      CloseHandle(rPipe);
    acc.Free;
  end;
end;

{$ENDIF}

end.
