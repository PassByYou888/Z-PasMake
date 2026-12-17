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
unit Pack.Vcl.Main;

{ Demo 06 main form (VCL, Delphi side).

  Same idea as demo 05 but for Delphi: a designed .dfm, a code-behind .pas, and
  a self-test switch so the batch build can verify a GUI program unattended.
  Switches: --auto, --log=<file>, --shot=<file.bmp> }

{$I ..\..\..\..\src\PM.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls;

type
  TfrmPackVcl = class(TForm)
    lblInfo: TLabel;
    btnPing: TButton;
    tmrAuto: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure btnPingClick(Sender: TObject);
    procedure tmrAutoTimer(Sender: TObject);
  private
    FClicks: Integer;
    FAuto: Boolean;
    FAutoDone: Boolean;
    FShotFile: string;
    FLogFile: string;
    procedure Trace(const Line: string);
    procedure SaveShot(const FileName: string);
    procedure RunAuto;
  end;

var
  frmPackVcl: TfrmPackVcl;

implementation

{$R *.dfm}

function SwitchValue(const Name: string): string;

  { Name carries the dashes ('--log'): a bare name never matches '--log='. }

var
  i: Integer;
  arg: string;
begin
  Result := '';
  for i := 1 to ParamCount do
  begin
    arg := ParamStr(i);
    if Copy(arg, 1, Length(Name) + 1) = Name + '=' then
      Exit(Copy(arg, Length(Name) + 2, MaxInt));
  end;
end;

function HasSwitch(const Name: string): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do
    if ParamStr(i) = Name then
      Exit(True);
end;

procedure TfrmPackVcl.Trace(const Line: string);
var
  f: TextFile;
begin
  AssignFile(f, FLogFile);
  try
    if FileExists(FLogFile) then
      Append(f)
    else
      Rewrite(f);
    WriteLn(f, Line);
    CloseFile(f);
  except
    // ignore: the trace is a convenience, not a requirement
  end;
end;

procedure TfrmPackVcl.SaveShot(const FileName: string);

  { A real pixel copy, not PaintTo: a themed VCL button answers WM_PRINT with
    nothing, so PaintTo produced a screenshot where the button was simply
    missing.  BitBlt from the window DC copies what is actually on screen. }

var
  bmp: TBitmap;
  dc: HDC;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.Width := ClientWidth;
    bmp.Height := ClientHeight;
    dc := GetDC(Handle);
    try
      BitBlt(bmp.Canvas.Handle, 0, 0, ClientWidth, ClientHeight, dc, 0, 0, SRCCOPY);
    finally
      ReleaseDC(Handle, dc);
    end;
    bmp.SaveToFile(FileName);
  finally
    bmp.Free;
  end;
end;

procedure TfrmPackVcl.btnPingClick(Sender: TObject);
begin
  Inc(FClicks);
  lblInfo.Caption := Format('ping %d', [FClicks]);
end;

procedure TfrmPackVcl.FormCreate(Sender: TObject);
begin
  FClicks := 0;
  FAutoDone := False;

  FLogFile := SwitchValue('--log');
  if FLogFile = '' then
    FLogFile := ChangeFileExt(ParamStr(0), '.auto.log');

  FShotFile := SwitchValue('--shot');
  if FShotFile = '' then
    FShotFile := ChangeFileExt(ParamStr(0), '.auto.bmp');

  FAuto := HasSwitch('--auto');
  if FAuto then
    tmrAuto.Enabled := True;
end;

procedure TfrmPackVcl.RunAuto;
begin
  FAutoDone := True;
  btnPingClick(nil);
  btnPingClick(nil);
  btnPingClick(nil);

  Trace('demo 06 vcl');
  Trace('clicks=' + IntToStr(FClicks));
  Trace('label=' + lblInfo.Caption);

  // The label caption was changed by code, not by the user: without an explicit
  // repaint the screen copy below still shows the old text.
  Update;
  Application.ProcessMessages;

  try
    SaveShot(FShotFile);
    Trace('shot=' + FShotFile);
  except
    on E: Exception do
      Trace('shot failed: ' + E.Message);
  end;

  if lblInfo.Caption = 'ping 3' then
  begin
    Trace('RESULT: PASS');
    Halt(0);
  end;

  Trace('RESULT: FAIL');
  Halt(1);
end;

procedure TfrmPackVcl.tmrAutoTimer(Sender: TObject);
begin
  if FAuto and (not FAutoDone) then
  begin
    tmrAuto.Enabled := False;
    RunAuto;
  end;
end;

end.
