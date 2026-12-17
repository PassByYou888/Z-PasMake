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
program pack_scan;

{ Demo 03 - three library units, three different folders, no path in the script.

  The project statement only names this file; "scan = on" makes pmmake walk the
  tree below it and add every folder that owns code.  If the generated .lpi were
  missing those paths, this program would not even compile - which is the whole
  point of running it. }

{$mode delphi}{$H+}

uses
  SysUtils, Pack.Square, Pack.Sum, Pack.Deep;

const
  Sentence = 'the quick brown fox jumps over the lazy dog';

var
  sq: Int64;
  sum: Integer;
  words: Integer;
  ok: Boolean;

begin
  sq := Square(12);
  sum := SumRange(1, 10);
  words := CountWords(Sentence);

  WriteLn('demo 03 scanlib');
  WriteLn(Format('  Square(12)      = %d', [sq]));
  WriteLn(Format('  SumRange(1,10)  = %d', [sum]));
  WriteLn(Format('  CountWords(...) = %d', [words]));

  ok := (sq = 144) and (sum = 55) and (words = 9);
  if ok then
    WriteLn('RESULT: PASS')
  else
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
end.
