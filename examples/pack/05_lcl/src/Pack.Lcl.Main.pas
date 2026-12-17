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
unit Pack.Lcl.Main;

{ Demo 05 main form (LCL).

  A real .lfm + .pas pair, no control created in code, exactly like a human
  would design it.  The only "extra" is the self-test switch: with --auto the
  form clicks its own button three times, grabs a screenshot of itself and
  writes a short trace, so a batch build can verify a GUI program without a
  human at the keyboard.

  Switches: --auto            run the self test and quit
            --log=<file>      trace file (default: <exe>.auto.log)
            --shot=<file.bmp> screenshot (default: <exe>.auto.bmp) }

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics;

type
  TfrmPackLcl = class(TForm)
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
  frmPackLcl: TfrmPackLcl;

implementation

{$R *.lfm}

function SwitchValue(const Name: string): string;

  { Name carries the dashes ('--log'), because comparing a bare 'log=' against
    '--log=' is how the first version of this demo silently lost its switches. }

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

procedure TfrmPackLcl.Trace(const Line: string);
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
    // A demo must not die because the trace path happens to be read only.
  end;
end;

procedure TfrmPackLcl.SaveShot(const FileName: string);

  { The window photographs itself: PaintTo paints the client area into the
    bitmap, so no external capture tool is needed and nothing can be occluded. }

var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.Width := ClientWidth;
    bmp.Height := ClientHeight;
    PaintTo(bmp.Canvas, 0, 0);
    bmp.SaveToFile(FileName);
  finally
    bmp.Free;
  end;
end;

procedure TfrmPackLcl.btnPingClick(Sender: TObject);
begin
  Inc(FClicks);
  lblInfo.Caption := Format('ping %d', [FClicks]);
end;

procedure TfrmPackLcl.FormCreate(Sender: TObject);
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
  begin
    // Never do the work in OnCreate: the window is not mapped yet, so a
    // screenshot taken there would be empty.  Let the timer fire afterwards.
    tmrAuto.Enabled := True;
  end;
end;

procedure TfrmPackLcl.RunAuto;

  { Self test: three clicks, one screenshot, one verdict.  It fails loudly if
    the click did not reach the label, because that is the only thing this demo
    claims to prove. }

begin
  FAutoDone := True;
  btnPingClick(nil);
  btnPingClick(nil);
  btnPingClick(nil);

  Trace('demo 05 lcl');
  Trace('clicks=' + IntToStr(FClicks));
  Trace('label=' + lblInfo.Caption);

  // The caption changed by code, not by the user: repaint before the capture.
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

procedure TfrmPackLcl.tmrAutoTimer(Sender: TObject);
begin
  if FAuto and (not FAutoDone) then
  begin
    tmrAuto.Enabled := False;
    RunAuto;
  end;
end;

end.
