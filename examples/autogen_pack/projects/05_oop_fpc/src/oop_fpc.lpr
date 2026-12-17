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
program oop_fpc;

{ Demo 05: classes, inheritance, virtual methods, constructors and floats. }

{$mode objfpc}{$H+}

uses
  SysUtils, Shapes;

var
  r: TRectShape;
  c: TCircleShape;
  ok: Boolean;

begin
  r := TRectShape.Create(3, 4);
  c := TCircleShape.Create(2);
  ok := (Abs(r.Area - 12) < 0.001) and (Abs(c.Area - 12.566370614) < 0.01);
  WriteLn(r.Name, '=', r.Area:0:2, ' ', c.Name, '=', c.Area:0:2);
  r.Free;
  c.Free;
  if ok then
    WriteLn('RESULT: PASS')
  else
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
end.
