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
unit Shapes;

{ Object oriented unit for demo 05: an abstract base class plus two
  descendants. }

{$mode objfpc}{$H+}

interface

type
  TShape = class
  public
    function Name: string; virtual; abstract;
    function Area: Double; virtual; abstract;
  end;

  TRectShape = class(TShape)
  private
    FW, FH: Double;
  public
    constructor Create(AW, AH: Double);
    function Name: string; override;
    function Area: Double; override;
  end;

  TCircleShape = class(TShape)
  private
    FR: Double;
  public
    constructor Create(AR: Double);
    function Name: string; override;
    function Area: Double; override;
  end;

implementation

constructor TRectShape.Create(AW, AH: Double);
begin
  inherited Create;
  FW := AW;
  FH := AH;
end;

function TRectShape.Name: string;
begin
  Result := 'rect';
end;

function TRectShape.Area: Double;
begin
  Result := FW * FH;
end;

constructor TCircleShape.Create(AR: Double);
begin
  inherited Create;
  FR := AR;
end;

function TCircleShape.Name: string;
begin
  Result := 'circle';
end;

function TCircleShape.Area: Double;
begin
  Result := Pi * FR * FR;
end;

end.
