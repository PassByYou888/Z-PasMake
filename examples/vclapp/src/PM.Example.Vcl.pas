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
unit PM.Example.Vcl;

{ Example 3 main form (VCL).  The .dfm beside this unit is what the generated
  .dproj references through <DCCReference><Form>. }

{$I ..\..\..\src\PM.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls;

type
  TfrmVcl = class(TForm)
    lblInfo: TLabel;
    btnPing: TButton;
    procedure btnPingClick(Sender: TObject);
  private
    FTicks: integer;
  end;

var
  frmVcl: TfrmVcl;

implementation

{$R *.dfm}

procedure TfrmVcl.btnPingClick(Sender: TObject);
begin
  inc(FTicks);
  lblInfo.Caption := Format('ping %d', [FTicks]);
end;

end.
