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
unit PM.Example.Main;

{ Example 2 main form.  The .lfm beside this unit is what the generator has to
  notice: a unit with a form resource needs HasResources/ResourceBaseClass in
  the .lpi, otherwise the program dies at startup with "Resource not found". }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, PM.Core, PM.Parsing, PM.UPascalStrings;

type
  TfrmExample = class(TForm)
    lblInfo: TLabel;
    btnPing: TButton;
    procedure btnPingClick(Sender: TObject);
  private
    FTicks: integer;
  end;

var
  frmExample: TfrmExample;

implementation

{$R *.lfm}

procedure TfrmExample.btnPingClick(Sender: TObject);
var
  p: TTextParsing;
  s: TUPascalString;
begin
  inc(FTicks);
  s := 'a, b, c;';
  p := TTextParsing.Create(s, tsPascal);
  try
    lblInfo.Caption := Format('ping %d, tokens %d', [FTicks, p.Count]);
  finally
    DisposeObject(p);
  end;
end;

end.
