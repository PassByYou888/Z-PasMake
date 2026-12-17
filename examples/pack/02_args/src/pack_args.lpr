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
program pack_args;

{ Demo 02 - a console tool driven by command line switches.

  It exists to show that a generated project is a *normal* program: the batch
  build runs it with arguments, so the exe has to behave like a real tool.
  Supported switches: --n=<2..20>, --selftest, --help. }

{$mode delphi}{$H+}

uses
  SysUtils;

var
  n: Integer;
  selftest, asked: Boolean;
  i: Integer;
  fact: Int64;
  arg, text: string;

function Factorial(Value: Integer): Int64;
var
  k: Integer;
begin
  Result := 1;
  for k := 2 to Value do
    Result := Result * k;
end;

begin
  n := 6;
  selftest := False;
  asked := False;

  for i := 1 to ParamCount do
  begin
    arg := ParamStr(i);
    if arg = '--selftest' then
      selftest := True
    else if arg = '--help' then
    begin
      WriteLn('usage: pack_args [--n=<2..20>] [--selftest]');
      Exit;
    end
    else if Copy(arg, 1, 4) = '--n=' then
      n := StrToIntDef(Copy(arg, 5, MaxInt), 6)
    else
      WriteLn('ignored switch: ', arg);
  end;

  if (n < 2) or (n > 20) then
  begin
    WriteLn('RESULT: FAIL (n out of range)');
    Halt(1);
  end;

  fact := Factorial(n);
  WriteLn('demo 02 args');
  WriteLn(Format('  n=%d  n!=%d  sizeof(Int64)=%d', [n, fact, SizeOf(Int64)]));

  if n = 7 then
    asked := fact = 5040
  else
    asked := fact > 0;

  if selftest then
  begin
    // In self-test mode the expectation is fixed, so a wrong result is fatal.
    if n = 7 then
      asked := fact = 5040;
    text := 'RESULT: PASS';
    if not asked then
      text := 'RESULT: FAIL';
    WriteLn(text);
    if not asked then
      Halt(1);
  end;
end.
