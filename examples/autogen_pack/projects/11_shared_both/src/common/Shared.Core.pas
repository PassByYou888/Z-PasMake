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
unit Shared.Core;

{ Shared unit for demo 11: one source file referenced by both the FPC and the
  Delphi project.  It compiles with both compilers, so the .lpr and the .dpr
  can share it. }

{$IFDEF FPC}{$mode objfpc}{$H+}{$ENDIF}

interface

function SharedSum(const Values: array of Integer): Integer;
function SharedVersion: string;

implementation

function SharedSum(const Values: array of Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := Low(Values) to High(Values) do
    Result := Result + Values[i];
end;

function SharedVersion: string;
begin
  Result := 'Shared.Core/1.0';
end;

end.
