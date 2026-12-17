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
unit LclDemo.Main;

{ Demo 12: LCL form, an .lfm designer file plus this .pas unit.
  discover recognises the .lpr as an lcl project from the .lfm beside it and
  adds this unit to the project.  Pass --auto for an unattended self test that
  writes a log. }

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls;

type
  TfrmLclDemo = class(TForm)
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
    FLogFile: string;
    procedure Trace(const Line: string);
    procedure RunAuto;
  end;

var
  frmLclDemo: TfrmLclDemo;

implementation

{$R *.lfm}

function HasSwitch(const Name: string): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do
    if ParamStr(i) = Name then
      Exit(True);
end;

function SwitchValue(const Name: string): string;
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

procedure TfrmLclDemo.Trace(const Line: string);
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
  end;
end;

procedure TfrmLclDemo.btnPingClick(Sender: TObject);
begin
  Inc(FClicks);
  lblInfo.Caption := Format('ping %d', [FClicks]);
end;

procedure TfrmLclDemo.FormCreate(Sender: TObject);
begin
  FClicks := 0;
  FAutoDone := False;
  FLogFile := SwitchValue('--log');
  if FLogFile = '' then
    FLogFile := ChangeFileExt(ParamStr(0), '.auto.log');
  FAuto := HasSwitch('--auto');
  if FAuto then
    tmrAuto.Enabled := True;
end;

procedure TfrmLclDemo.RunAuto;
begin
  FAutoDone := True;
  btnPingClick(nil);
  btnPingClick(nil);
  btnPingClick(nil);
  Trace('demo 12 lcl');
  Trace('clicks=' + IntToStr(FClicks));
  Trace('label=' + lblInfo.Caption);
  if lblInfo.Caption = 'ping 3' then
  begin
    Trace('RESULT: PASS');
    Halt(0);
  end;
  Trace('RESULT: FAIL');
  Halt(1);
end;

procedure TfrmLclDemo.tmrAutoTimer(Sender: TObject);
begin
  if FAuto and (not FAutoDone) then
  begin
    tmrAuto.Enabled := False;
    RunAuto;
  end;
end;

end.
