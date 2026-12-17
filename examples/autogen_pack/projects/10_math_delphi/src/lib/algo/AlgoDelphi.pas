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
unit AlgoDelphi;

{ Algorithm unit for demo 10: primes, Fibonacci, greatest common divisor. }

{$I ..\..\..\..\..\..\..\src\PM.Define.inc}
interface

function IsPrime(N: Integer): Boolean;
function Fib(N: Integer): Int64;
function Gcd(A, B: Integer): Integer;

implementation

function IsPrime(N: Integer): Boolean;
var
  i: Integer;
begin
  if N < 2 then
    Exit(False);
  i := 2;
  while i * i <= N do
  begin
    if N mod i = 0 then
      Exit(False);
    Inc(i);
  end;
  Result := True;
end;

function Fib(N: Integer): Int64;
var
  a, b, t: Int64;
  i: Integer;
begin
  a := 0;
  b := 1;
  for i := 1 to N do
  begin
    t := a + b;
    a := b;
    b := t;
  end;
  Result := a;
end;

function Gcd(A, B: Integer): Integer;
var
  t: Integer;
begin
  while B <> 0 do
  begin
    t := A mod B;
    A := B;
    B := t;
  end;
  Result := A;
end;

end.
