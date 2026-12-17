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
program pack_hello;

{ Demo 01 - the smallest possible batch member.

  Built by BOTH compilers from two hand-written sibling sources: pack_hello.lpr
  is what lazarus/fpc compiles, pack_hello.dpr is what Delphi compiles.  The
  script names both, so one "project" produces a .lpi AND a .dproj, and the
  generated exes must print the same numbers.

  Pure RTL on purpose: this demo must build even on a machine where the Z
  library is not reachable, so a failure here always means the generator is
  broken, never the environment. }

{$mode delphi}{$H+}

uses
  SysUtils;

var
  i, total: Integer;

begin
  total := 0;
  for i := 1 to 10 do
    Inc(total, i);

  WriteLn('demo 01 hello');
  WriteLn('  compiler   ', {$I %FPCVERSION%});
  WriteLn('  target     ', {$I %FPCTARGETCPU%}, '-', {$I %FPCTARGETOS%});
  WriteLn(Format('  sum(1..10) = %d, sizeof(pointer) = %d', [total, SizeOf(Pointer)]));

  // The check is arithmetic, so it also proves the program really ran.
  if total = 55 then
    WriteLn('RESULT: PASS')
  else
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
end.
