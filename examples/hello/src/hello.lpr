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
program hello;

{ Lazarus side of the example: same logic as hello.dpr, same unit set.
  TP_String comes from PM.Parsing (TUPascalString under FPC, TPascalString
  under Delphi) and is exactly what TTextParsing.Create expects. }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

uses
  { POSIX links no thread driver into the RTL implicitly and PM.Core spins up
    threads, so cthreads must come first or the program dies with runtime error
    232 before main.  Windows is unaffected by the conditional. }
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils,
  PM.Core, PM.Parsing, PM.PascalStrings, PM.UPascalStrings,
  hello_util;

var
  { Same type alias on both compilers; see the header comment. }
  s: TP_String;
  p: TTextParsing;
begin
  s := 'project Demo begin kind = console; end';
  p := TTextParsing.Create(s, tsPascal);
  try
    WriteLn('lazarus build ok, tokens=', p.Count, ' ', Greeting);
  finally
    DisposeObject(p);
  end;
end.
