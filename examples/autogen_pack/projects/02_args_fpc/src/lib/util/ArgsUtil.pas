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
unit ArgsUtil;

{ Helper unit for demo 02, stored in src\lib\util.
  The script sets scan = on, so this folder is added to the unit search path
  automatically. }

{$mode objfpc}{$H+}

interface

function CountArgs: Integer;
function ArgAt(Index: Integer): string;
function JoinArgs(const Sep: string): string;

implementation

uses
  SysUtils;

function CountArgs: Integer;
begin
  Result := ParamCount;
end;

function ArgAt(Index: Integer): string;
begin
  if (Index >= 1) and (Index <= ParamCount) then
    Result := ParamStr(Index)
  else
    Result := '';
end;

function JoinArgs(const Sep: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to ParamCount do
  begin
    if i > 1 then
      Result := Result + Sep;
    Result := Result + ParamStr(i);
  end;
end;

end.
