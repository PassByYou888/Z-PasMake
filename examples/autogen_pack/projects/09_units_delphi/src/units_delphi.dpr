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
program units_delphi;

{ Demo 09: three units spread over core, core\deep and extra. }

{$APPTYPE CONSOLE}

{$I ..\..\..\..\..\src\PM.Define.inc}
uses
  System.SysUtils, DelphiCore, DelphiStats, DelphiExtra;

var
  ok: Boolean;

begin
  ok := (AddInt(21, 21) = 42) and (Triple(7) = 21) and (RangeSum(1, 10) = 55);
  WriteLn('add=' + IntToStr(AddInt(21, 21)) + ' triple=' + IntToStr(Triple(7)) +
          ' range=' + IntToStr(RangeSum(1, 10)));
  if ok then
    WriteLn('RESULT: PASS')
  else
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
end.
