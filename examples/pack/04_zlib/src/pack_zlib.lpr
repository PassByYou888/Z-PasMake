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
program pack_zlib;

{ Demo 04 - one demo that really links the PM runtime library.

  pmmake itself is written on PM.Core/PM.Parsing, so the pack must prove that a
  generated project can reach the same units: unitpath points at the runtime
  library root macro (see common.script) and TTextParsing tokenizes a tiny
  Pascal statement.  A wrong search path fails here at compile time instead of
  later in a big project.

  Note: a macro placeholder must never be spelled inside a brace comment - its
  closing brace would end the comment there.  That is what broke this file on
  Linux, and it would have broken it on Windows too. }

{$mode delphi}{$H+}

uses
  { POSIX links no thread driver into the RTL implicitly; PM.Core spawns
    threads, so cthreads must be the first unit or the program dies with
    runtime error 232 before main even starts.  Windows needs nothing. }
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, PM.Core, PM.Parsing, PM.UPascalStrings;

var
  sample, longer: TUPascalString;
  parsing: TTextParsing;
  tokens: Integer;
  ok: Boolean;

begin
  sample := 'a := b + c * 2;';
  longer := 'a := b + c * 2; // tail';

  parsing := TTextParsing.Create(sample, tsPascal);
  try
    tokens := parsing.Count;
  finally
    DisposeObject(parsing);
  end;

  WriteLn('demo 04 zlib');
  WriteLn('  sample    ', sample.Text);
  WriteLn('  tokens    ', tokens);
  WriteLn('  roundtrip ', longer.Text);
  WriteLn('  lengths   ', sample.Len, ' / ', longer.Len);

  // Both numbers come from the library: the tokenizer found tokens, and the
  // string layer reports the real character counts.
  ok := (tokens > 0) and (longer.Len > sample.Len);
  if ok then
    WriteLn('RESULT: PASS')
  else
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
end.
