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
unit PM.UI.Main;

{ ============================================================================
  pascal_make_tool - LCL main window.

  The form is designed in PM.UI.Main.lfm and streamed at runtime; no control is
  created in code.  Every child uses Anchors so the layout survives a resize
  (the log area grows in both directions, the button row sticks to the right
  edge, the status line sticks to the bottom).
  ============================================================================ }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  Clipbrd,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Engine, PM.Toolchain, PM.EnvReport;

type
  TfrmMain = class(TForm)
    lblScript: TLabel;
    lblMode: TLabel;
    edScript: TEdit;
    cboMode: TComboBox;
    btnBrowse: TButton;
    btnGenerate: TButton;
    btnPreview: TButton;
    btnCheckTools: TButton;
    chkDryRun: TCheckBox;
    chkVerbose: TCheckBox;
    chkBuild: TCheckBox;
    memoLog: TMemo;
    lblStatus: TLabel;
    dlgOpen: TOpenDialog;
    dlgSave: TSaveDialog;
    tmrAuto: TTimer;
    btnCopy: TButton;
    btnSave: TButton;
    procedure FormCreate(Sender: TObject);
    { Published like every other streaming handler: an event property in the
      .lfm can only be bound to a method the form class publishes. }
    procedure FormShow(Sender: TObject);
    procedure tmrAutoTimer(Sender: TObject);
    procedure btnBrowseClick(Sender: TObject);
    procedure btnGenerateClick(Sender: TObject);
    procedure btnPreviewClick(Sender: TObject);
    procedure btnCheckToolsClick(Sender: TObject);
    procedure btnCopyClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
  private
    FLog: TPMLogger;
    FEngine: TPMMakeEngine;
    FVerbose: boolean;
    { Unattended self test: "--doctor" clicks Check tools, "--shot=<file>" saves
      the window image and exits.  Used by the build script and by anyone who
      wants proof that the form lays out correctly without sitting in front of
      it; a normal launch never sets these. }
    FAutoDoctor: boolean;
    FAutoShot: TPMStr;
    FAutoWait: integer;
    FAutoDone: boolean;
    { "--generate=<file> [--build] [--mode=Name]" drives a real run from the
      command line.  It exists because this tool has to be testable on a machine
      with no interactive desktop: the trace file next to the shot records what
      the click produced, which is the only honest evidence available there. }
    FAutoScript: TPMStr;
    FAutoMode: TPMStr;
    FAutoBuild: boolean;
    { "--preview" presses the Preview button (dry run, nothing written) before
      anything else, so the unattended pass covers that button too. }
    FAutoPreview: boolean;
    { "--report=<file>" writes the environment report next to the shot, which is
      what a headless run needs to hand the same text to a human. }
    FAutoReportFile: TPMStr;
    { Mirrors --ignore-env: generate even when this machine cannot build the
      result.  A normal user never needs it; CI and file-only runs do. }
    FIgnoreEnv: boolean;
    procedure DoAutoTask(Data: PtrInt);
    procedure LogEvent(kind: TPMLogKind; const msg: TPMStr);
    procedure SetBusy(v: boolean);
    function CheckScript: boolean;
  public
    destructor Destroy; override;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}

{ LCL keeps every string property in UTF-8, while the engine works with
  UnicodeString.  These two helpers are the only place where the encoding
  changes, so a script path containing non ASCII characters survives the trip
  through the edit box and the log. }
function U(const s: string): TPMStr;
begin
  Result := UTF8Decode(s);
end;

function S(const s: TPMStr): string;
begin
  Result := UTF8Encode(s);
end;

procedure TfrmMain.FormCreate(Sender: TObject);
var
  i: integer;
  arg: string;
begin
  FLog := TPMLogger.Create;
  FLog.OnLog := LogEvent;
  FEngine := TPMMakeEngine.Create;
  FEngine.Log := FLog;
  memoLog.Clear;
  lblStatus.Caption := 'ready';

  FAutoDoctor := false;
  FAutoShot := '';
  FAutoWait := 0;
  FAutoScript := '';
  FAutoMode := '';
  FAutoBuild := false;
  FAutoPreview := false;
  FAutoReportFile := '';
  FIgnoreEnv := false;
  for i := 1 to ParamCount do
    begin
      arg := ParamStr(i);
      if arg = '--doctor' then
        FAutoDoctor := true
      else if arg = '--ignore-env' then
        FIgnoreEnv := true
      else if Pos('--report=', arg) = 1 then
        begin
          FAutoReportFile := U(Copy(arg, 10, MaxInt));
          { A report without a check is not a report: the switch implies one. }
          FAutoDoctor := true;
        end
      else if arg = '--preview' then
        FAutoPreview := true
      else if arg = '--build' then
        FAutoBuild := true
      else if Pos('--shot=', arg) = 1 then
        FAutoShot := U(Copy(arg, 8, MaxInt))
      else if Pos('--wait=', arg) = 1 then
        FAutoWait := StrToIntDef(Copy(arg, 8, MaxInt), 0)
      else if Pos('--generate=', arg) = 1 then
        FAutoScript := U(Copy(arg, 12, MaxInt))
      else if Pos('--mode=', arg) = 1 then
        FAutoMode := U(Copy(arg, 8, MaxInt));
    end;
  { The work itself happens in FormShow: the widgets must exist and be painted
    before the window can be turned into an image. }
end;

procedure TfrmMain.FormShow(Sender: TObject);
begin
  if FAutoDone then
    exit;
  FAutoDone := true;
  { The unattended work is started from a timer, not from here.  OnShow fires
    while the window is still being mapped: sleeping in this handler keeps the
    form invisible (IsWindowVisible stays False, GetFormImage returns an all
    black bitmap), which made every screenshot-based check useless.  A 400 ms
    timer runs after the mapping is complete, so the window really is on screen
    and can be photographed. }
  if FAutoDoctor or FAutoPreview or (FAutoShot <> '') or (FAutoScript <> '') then
    tmrAuto.Enabled := true;
end;

procedure TfrmMain.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := false;
  DoAutoTask(0);
end;

{ Runs once the form is on screen, so the widgets already exist and can be
  painted into the saved image.  The trace file next to the image is there on
  purpose: it records what the click actually produced, so a run that saves a
  picture of a half filled window is distinguishable from a good one. }
procedure TfrmMain.DoAutoTask(Data: PtrInt);
var
  bmp: TBitmap;
  trace: TStringList;
  deadline: TDateTime;
begin
  trace := TStringList.Create;
  try
    if FAutoDoctor then
      btnCheckToolsClick(nil);
    if (FAutoReportFile <> '') and (memoLog.Text <> '') then
      begin
        if WriteTextFile(FAutoReportFile, U(memoLog.Text)) then
          trace.Add('report=' + S(FAutoReportFile))
        else
          trace.Add('report=FAILED ' + S(FAutoReportFile));
      end;
    if FAutoScript <> '' then
      begin
        edScript.Text := S(FAutoScript);
        chkBuild.Checked := FAutoBuild;
        if FAutoMode <> '' then
          begin
            cboMode.ItemIndex := -1;
            cboMode.Text := S(FAutoMode);
          end;
        if FAutoPreview then
          begin
            btnPreviewClick(nil);
            trace.Add('preview=' + lblStatus.Caption);
          end;
        btnGenerateClick(nil);
        trace.Add('script=' + S(FAutoScript));
        trace.Add('buildchecked=' + BoolToStr(chkBuild.Checked, true));
        trace.Add('mode=' + cboMode.Text);
      end;
    { Geometry goes into the trace: a layout regression then shows up in the
      trace file next to the screenshot, not only in the picture. }
    trace.Add(Format('form=%dx%d client=%dx%d', [Width, Height, ClientWidth,
      ClientHeight]));
    trace.Add(Format('memo=%d,%d %dx%d', [memoLog.Left, memoLog.Top,
      memoLog.Width, memoLog.Height]));
    trace.Add(Format('gen=%d,%d %dx%d', [btnGenerate.Left,
      btnGenerate.Top, btnGenerate.Width, btnGenerate.Height]));
    trace.Add('status=' + lblStatus.Caption);
    trace.Add('memolines=' + IntToStr(memoLog.Lines.Count));
    Application.ProcessMessages;
    if FAutoShot <> '' then
      begin
        bmp := GetFormImage;
        try
          if bmp <> nil then
            bmp.SaveToFile(S(FAutoShot));
        finally
          bmp.Free;
        end;
      end;
  finally
    if FAutoShot <> '' then
      trace.SaveToFile(S(FAutoShot) + '.txt');
    trace.Free;
  end;
  { --wait keeps the window on screen after the unattended run, so an outer
    process can photograph it; without it the window would be gone before any
    screenshot had a chance.  The wait pumps the message loop instead of a bare
    Sleep: a blocked loop leaves the window unpainted, and a screenshot tool
    that asks the window to paint itself would only get stale or black pixels. }
  if FAutoWait > 0 then
    begin
      { FAutoWait is documented in milliseconds; TDateTime is measured in days. }
      deadline := Now + (FAutoWait / (SecsPerDay * 1000.0));
      while Now < deadline do
        begin
          Application.ProcessMessages;
          Sleep(20);
        end;
    end;
  Close;
end;

destructor TfrmMain.Destroy;
begin
  DisposeObject(FEngine);
  DisposeObject(FLog);
  inherited Destroy;
end;

procedure TfrmMain.LogEvent(kind: TPMLogKind; const msg: TPMStr);
begin
  if (kind = lkDetail) and (not FVerbose) then
    exit;
  memoLog.Lines.Add(S(msg));
end;

procedure TfrmMain.SetBusy(v: boolean);
begin
  btnGenerate.Enabled := not v;
  btnPreview.Enabled := not v;
  btnBrowse.Enabled := not v;
  { Copying or saving half a report while a run is rewriting the memo would
    produce a file that looks complete and is not. }
  btnCopy.Enabled := not v;
  btnSave.Enabled := not v;
  { Building can take minutes, so the options that change what is built are
    locked while a run is in flight. }
  cboMode.Enabled := not v;
  chkBuild.Enabled := not v;
  chkDryRun.Enabled := not v;
  if v then
    begin
      lblStatus.Caption := 'working...';
      Screen.Cursor := crHourGlass;
    end
  else
    Screen.Cursor := crDefault;
end;

function TfrmMain.CheckScript: boolean;
var
  fn: TPMStr;
begin
  fn := U(edScript.Text);
  Result := Trim(fn) <> '';
  if not Result then
    begin
      MessageDlg('Select a .script file first.', mtWarning, [mbOK], 0);
      exit;
    end;
  if not FileExists(fn) then
    begin
      MessageDlg('File not found: ' + S(fn), mtError, [mbOK], 0);
      exit(false);
    end;
end;

procedure TfrmMain.btnBrowseClick(Sender: TObject);
begin
  dlgOpen.Filter := 'pascal_make script (*.script)|*.script|All files (*.*)|*.*';
  if edScript.Text <> '' then
    dlgOpen.InitialDir := ExtractFileDir(edScript.Text);
  if dlgOpen.Execute then
    edScript.Text := dlgOpen.FileName;
end;

procedure TfrmMain.btnPreviewClick(Sender: TObject);
var
  res: TPMMakeResult;
begin
  if not CheckScript then
    exit;
  FVerbose := chkVerbose.Checked;
  memoLog.Clear;
  SetBusy(true);
  try
    res := FEngine.DryRun(U(edScript.Text));
    lblStatus.Caption := Format('dry run: %d project(s), %d dproj, %d lpi',
      [res.Projects, res.DProjFiles, res.LPiFiles]);
  finally
    SetBusy(false);
  end;
end;

procedure TfrmMain.btnGenerateClick(Sender: TObject);
var
  res: TPMMakeResult;
  mode: TPMStr;
begin
  if not CheckScript then
    exit;
  FVerbose := chkVerbose.Checked;
  { "(project default)" is written as an empty mode, which is what tells the
    engine to use the mode the script declared as default. }
  mode := U(cboMode.Text);
  if (mode <> '') and (mode[1] = '(') then
    mode := '';
  FEngine.Build := chkBuild.Checked and (not chkDryRun.Checked);
  FEngine.BuildMode := mode;
  { The environment gate is on by default (a project file this machine cannot
    build is a trap); only the unattended --ignore-env switch turns it off. }
  FEngine.IgnoreEnv := FIgnoreEnv;
  memoLog.Clear;
  SetBusy(true);
  try
    if chkDryRun.Checked then
      res := FEngine.DryRun(U(edScript.Text))
    else
      res := FEngine.Run(U(edScript.Text));
    if FEngine.Build then
      lblStatus.Caption := Format('done: %d project(s), %d dproj, %d lpi, %d failed, builds %d ok / %d failed',
        [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed, res.Builds, res.BuildFailed])
    else
      lblStatus.Caption := Format('done: %d project(s), %d dproj, %d lpi, %d failed, %d warning(s)',
        [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed, FLog.CountOf(lkWarn)]);
  finally
    SetBusy(false);
  end;
end;

{ The same discovery pass the "pmmake --doctor" switch runs.  It is what tells
  a user, before anything is generated, whether this machine can actually build
  what the tool is about to emit: an .lpi without lazbuild or an .dproj without
  dcc would be a project file nobody can open. }
procedure TfrmMain.btnCheckToolsClick(Sender: TObject);
var
  chain: TPMToolchain;
begin
  memoLog.Clear;
  SetBusy(true);
  { The finally branch is not decoration: without it the form stays disabled
    (greyed buttons, hour glass cursor) after the first tools check, because
    SetBusy(true) disables every control on the form. }
  chain := TPMToolchain.Create;
  try
    chain.Detect;
    { The full report, not a summary: this text is what the user pastes into a
      forum thread when asking for help, so it has to be complete on its own. }
    memoLog.Lines.Text := S(BuildEnvReport(chain, PMVersion));
    lblStatus.Caption := 'tools: ' + S(EnvShortVerdict(chain));
  finally
    DisposeObject(chain);
    SetBusy(false);
  end;
end;

{ Copying beats selecting text in a memo: the report is meant to travel to a web
  form, and a partial selection is worse than useless there. }
procedure TfrmMain.btnCopyClick(Sender: TObject);
begin
  if memoLog.Text = '' then
    begin
      lblStatus.Caption := 'nothing to copy - run the environment check first';
      exit;
    end;
  Clipboard.AsText := memoLog.Text;
  lblStatus.Caption := 'report copied to clipboard';
end;

procedure TfrmMain.btnSaveClick(Sender: TObject);
var
  fn: TPMStr;
begin
  if memoLog.Text = '' then
    begin
      lblStatus.Caption := 'nothing to save - run the environment check first';
      exit;
    end;
  dlgSave.FileName := 'pmmake-env.txt';
  if not dlgSave.Execute then
    exit;
  fn := U(dlgSave.FileName);
  if WriteTextFile(fn, U(memoLog.Text)) then
    lblStatus.Caption := 'report saved: ' + S(fn)
  else
    lblStatus.Caption := 'cannot write ' + S(fn);
end;

end.
