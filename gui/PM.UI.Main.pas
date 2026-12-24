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
  Z-PasMake 中文工作台 - LCL 主窗口。

  窗口完全由 PM.UI.Main.lfm 流式创建，代码里不 New 任何界面控件。
  四页布局：
    ① 目录与参数  —— 添加/移除/编辑多个源码目录，每个目录一份 discover 参数
    ② 脚本预览    —— 实时显示按列表生成的 .pms，可保存、复制、或打开外部脚本
    ③ 运行与检查  —— 试运行 / 生成 / 生成并编译 / 编译已有工程 / 语法检查 / 体检
    ④ 使用引导    —— 中文图文说明（正文在 PM.UI.Guide.inc）

  耗时操作在 TPMGuiWorker 线程里跑，日志经队列喂回 memoLog；
  窗口用 TTimer 轮询队列与完成标志，所以干活时界面不假死。
  ============================================================================ }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Spin, Clipbrd,
  PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Toolchain, PM.EnvReport, PM.Engine, PM.Tree, PM.Tester,
  PM.UI.Session, PM.UI.Worker;

type
  TfrmMain = class(TForm)
    pnlTop: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    lblEnv: TLabel;
    btnTopDoctor: TButton;
    pnlBottom: TPanel;
    lblStatus: TLabel;
    pcMain: TPageControl;
    tsProjects: TTabSheet;
    pnlLeft: TPanel;
    lblDirsTitle: TLabel;
    lbDirs: TListBox;
    pnlDirBtns: TPanel;
    btnAddDir: TButton;
    btnRemoveDir: TButton;
    btnLoadSession: TButton;
    btnSaveSession: TButton;
    lblDirHint: TLabel;
    pnlEdit: TPanel;
    lblEditTitle: TLabel;
    lblDir: TLabel;
    edDir: TEdit;
    btnBrowseDir: TButton;
    lblKind: TLabel;
    cboKind: TComboBox;
    lblKindHint: TLabel;
    lblTargets: TLabel;
    cboTargets: TComboBox;
    lblTargetsHint: TLabel;
    lblExisting: TLabel;
    cboExisting: TComboBox;
    lblExistingHint: TLabel;
    lblDepth: TLabel;
    seDepth: TSpinEdit;
    lblDepthHint: TLabel;
    lblOutput: TLabel;
    edOutput: TEdit;
    lblOutputHint: TLabel;
    lblIntDir: TLabel;
    edIntDir: TEdit;
    lblIntDirHint: TLabel;
    lblModes: TLabel;
    edModes: TEdit;
    lblDefaultMode: TLabel;
    cboDefaultMode: TComboBox;
    lblModesHint: TLabel;
    lblTester: TLabel;
    cboTester: TComboBox;
    lblTesterHint: TLabel;
    lblEmitPaths: TLabel;
    cboEmitPaths: TComboBox;
    lblEmitPathsHint: TLabel;
    lblDefines: TLabel;
    edDefines: TEdit;
    lblDefinesHint: TLabel;
    lblUnitPaths: TLabel;
    lstUnitPaths: TListBox;
    edNewUnitPath: TEdit;
    btnAddPath: TButton;
    btnDelPath: TButton;
    lblUnitPathHint: TLabel;
    chkScan: TCheckBox;
    lblScanDepth: TLabel;
    seScanDepth: TSpinEdit;
    btnApplyEdit: TButton;
    lblApplyHint: TLabel;
    lblSecBasic: TLabel;
    lblSecPaths: TLabel;
    lblSecAdv: TLabel;
    lblAutoState: TLabel;
    btnBrowsePath: TButton;
    btnAutoPaths: TButton;
    btnResetDefaults: TButton;
    chkShowAdv: TCheckBox;
    pnlAdv: TPanel;
    btnBrowseOutput: TButton;
    btnBrowseIntDir: TButton;
    tsScript: TTabSheet;
    lblScriptIntro: TLabel;
    lblScriptFile: TLabel;
    edScriptPath: TEdit;
    btnScriptBrowse: TButton;
    btnRefreshScript: TButton;
    btnCopyScript: TButton;
    btnSaveScript: TButton;
    btnScriptOpen: TButton;
    btnScriptUseList: TButton;
    lblScriptState: TLabel;
    memoScript: TMemo;
    tsRun: TTabSheet;
    pnlRunTop: TPanel;
    lblRunIntro: TLabel;
    btnPreview: TButton;
    btnGenerate: TButton;
    btnBuildNow: TButton;
    btnTreeNow: TButton;
    btnTesterNow: TButton;
    btnDoctorRun: TButton;
    lblPreviewHint: TLabel;
    lblGenerateHint: TLabel;
    lblBuildHint: TLabel;
    lblTreeHint: TLabel;
    lblRunTesterHint: TLabel;
    lblDoctorHint: TLabel;
    lblRunMode: TLabel;
    cboRunMode: TComboBox;
    chkRebuild: TCheckBox;
    lblJobs: TLabel;
    seJobs: TSpinEdit;
    chkKeepTester: TCheckBox;
    chkIgnoreEnv: TCheckBox;
    lblRunDir: TLabel;
    edRunDir: TEdit;
    btnRunDirBrowse: TButton;
    lblRunDirHint: TLabel;
    lblRunHint: TLabel;
    pnlLogBar: TPanel;
    btnCopyLog: TButton;
    btnSaveLog: TButton;
    btnClearLog: TButton;
    lblLogState: TLabel;
    memoLog: TMemo;
    tsGuide: TTabSheet;
    memoGuide: TMemo;
    dlgPickDir: TSelectDirectoryDialog;
    dlgSaveScript: TSaveDialog;
    dlgOpenPms: TOpenDialog;
    dlgSessionSave: TSaveDialog;
    dlgSessionOpen: TOpenDialog;
    dlgLogSave: TSaveDialog;
    tmrEnv: TTimer;
    tmrPoll: TTimer;
    tmrAuto: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure lbDirsClick(Sender: TObject);
    procedure btnAddDirClick(Sender: TObject);
    procedure btnRemoveDirClick(Sender: TObject);
    procedure btnLoadSessionClick(Sender: TObject);
    procedure btnSaveSessionClick(Sender: TObject);
    procedure btnBrowseDirClick(Sender: TObject);
    procedure btnApplyEditClick(Sender: TObject);
    procedure btnAddPathClick(Sender: TObject);
    procedure btnDelPathClick(Sender: TObject);
    procedure btnBrowsePathClick(Sender: TObject);
    procedure btnAutoPathsClick(Sender: TObject);
    procedure btnBrowseOutputClick(Sender: TObject);
    procedure btnBrowseIntDirClick(Sender: TObject);
    procedure btnResetDefaultsClick(Sender: TObject);
    procedure chkShowAdvClick(Sender: TObject);
    procedure edScriptPathEditingDone(Sender: TObject);
    procedure btnScriptBrowseClick(Sender: TObject);
    procedure btnRefreshScriptClick(Sender: TObject);
    procedure btnCopyScriptClick(Sender: TObject);
    procedure btnSaveScriptClick(Sender: TObject);
    procedure btnScriptOpenClick(Sender: TObject);
    procedure btnScriptUseListClick(Sender: TObject);
    procedure btnPreviewClick(Sender: TObject);
    procedure btnGenerateClick(Sender: TObject);
    procedure btnBuildNowClick(Sender: TObject);
    procedure btnTreeNowClick(Sender: TObject);
    procedure btnTesterNowClick(Sender: TObject);
    procedure btnDoctorClick(Sender: TObject);
    procedure btnRunDirBrowseClick(Sender: TObject);
    procedure btnCopyLogClick(Sender: TObject);
    procedure btnSaveLogClick(Sender: TObject);
    procedure btnClearLogClick(Sender: TObject);
    procedure tmrEnvTimer(Sender: TObject);
    procedure tmrPollTimer(Sender: TObject);
    procedure tmrAutoTimer(Sender: TObject);
  private
    FEntries: TPMDirList;
    FLoadedIndex: integer;
    FSuppressClick: boolean;
    FScriptAuto: boolean; // True: script is generated from the list; False: external .pms
    FScriptPath: TPMStr;
    FWorker: TPMGuiWorker;
    FEnvSummary: TPMStr;
    // unattended command line mode
    FAutoCmds: TStringList;
    FAutoIndex: integer;
    FAutoTrace: TStringList;
    FAutoShot: TPMStr;
    FAutoWait: integer;
    FAutoReport: TPMStr;
    FAutoActive: boolean;
    procedure LoadEntryIntoUi(e: TPMDirEntry);
    procedure ClearEditor;
    procedure SelectEntry(idx: integer);
    function ApplyEditor(silent: boolean): boolean;
    procedure RefreshListItems;
    procedure RefreshScriptView;
    procedure UpdateAutoState;
    procedure SetStatus(const s: TPMStr);
    procedure ScrollLogToEnd;
    function AddDirectory(const rawDir: TPMStr): integer;
    function EnsureScriptOnDisk(interactive: boolean; out err: TPMStr): boolean;
    function CurrentRunMode: TPMStr;
    function CurrentRunDir: TPMStr;
    procedure BeginWork(kind: TPMWorkKind; const dir: TPMStr);
    procedure RunScriptAction(kind: TPMWorkKind);
    procedure RunDirAction(kind: TPMWorkKind);
    procedure SetBusy(b: boolean);
    function ActionTitle(kind: TPMWorkKind): TPMStr;
    procedure FillGuide;
    procedure ParseCommandLine;
    procedure NextAutoCmd;
    procedure FinishAuto;
  public
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}
{$I PM.UI.Guide.inc}

function UD(const s: string): TPMStr;
begin
  Result := UTF8Decode(s);
end;

function SD(const s: TPMStr): string;
begin
  Result := UTF8Encode(s);
end;

function ClampIdx(i, n: integer): integer;
begin
  if (i < 0) or (i >= n) then
    Result := 0
  else
    Result := i;
end;

function ClampInt(v, lo, hi: integer): integer;
begin
  if v < lo then
    Result := lo
  else if v > hi then
    Result := hi
  else
    Result := v;
end;

{ Scans sub folders below root (up to maxDepth levels) and returns the
  relative paths of those holding at least one .pas unit.  "src" is visited
  first so the usual layout produces a natural order.  Items are UTF-8. }
function ScanUnitDirs(const root: TPMStr; maxDepth: integer): TStringList;
var
  rootDir: TPMStr;
  outList: TStringList;

  function DirHasPas(const d: TPMStr): boolean;
  var
    sr: TSearchRec;
  begin
    Result := false;
    if FindFirst(PCombine(d, UD('*.pas')), faAnyFile, sr) = 0 then
      begin
        if (sr.Attr and faDirectory) = 0 then
          Result := true;
        FindClose(sr);
      end;
  end;

  procedure Walk(const d: TPMStr; depth: integer);
  var
    sr: TSearchRec;
    subs: TStringList;
    i, p: integer;
    nm, child, rel: TPMStr;
  begin
    if (depth > 0) and DirHasPas(d) then
      begin
        rel := PRelativeDir(rootDir, d);
        if rel = '' then
          rel := d;
        if (rel <> '') and (rel <> '.') and (outList.IndexOf(UTF8Encode(rel)) < 0) then
          outList.Add(UTF8Encode(rel));
      end;
    if depth >= maxDepth then
      exit;
    subs := TStringList.Create;
    try
      if FindFirst(PCombine(d, UD('*')), faDirectory, sr) = 0 then
        begin
          repeat
            if (sr.Attr and faDirectory) <> 0 then
              begin
                nm := UD(sr.Name);
                if (nm = '.') or (nm = '..') or (nm = '.git') or (nm = '__history') or
                  (nm = '__recovery') or (nm = 'build') or (nm = 'bin') or
                  (nm = 'dcu') or (nm = 'backup') then
                  continue;
                subs.Add(SD(nm));
              end;
          until FindNext(sr) <> 0;
          FindClose(sr);
        end;
      subs.Sort;
      p := subs.IndexOf('src');
      if p > 0 then
        begin
          nm := UD(subs[p]);
          subs.Delete(p);
          subs.Insert(0, SD(nm));
        end;
      for i := 0 to subs.Count - 1 do
        begin
          child := PCombine(d, UD(subs[i]));
          Walk(child, depth + 1);
        end;
    finally
      subs.Free;
    end;
  end;

begin
  outList := TStringList.Create;
  outList.CaseSensitive := false;
  outList.Duplicates := dupIgnore;
  rootDir := PUnify(root);
  if SysUtils.DirectoryExists(rootDir) then
    Walk(rootDir, 0);
  Result := outList;
end;

{ Turns an absolute target folder into a path relative to baseDir.
  Different drive: PRelativeDir gives '', then the absolute path is returned. }
function RelToDir(const baseDir, targetDir: TPMStr): TPMStr;
var
  b, t: TPMStr;
begin
  b := PUnify(baseDir);
  t := PUnify(targetDir);
  while (Length(b) > 3) and (b[Length(b)] = PathDelim) do
    Delete(b, Length(b), 1);
  while (Length(t) > 3) and (t[Length(t)] = PathDelim) do
    Delete(t, Length(t), 1);
  if SD(b) = SD(t) then
    begin
      Result := '.';
      exit;
    end;
  Result := PRelativeDir(b, t);
  if Result = '' then
    Result := t;
end;

{ ---- helpers -------------------------------------------------------------- }

procedure TfrmMain.SetStatus(const s: TPMStr);
begin
  lblStatus.Caption := SD(s);
end;

procedure TfrmMain.ScrollLogToEnd;
begin
  memoLog.SelStart := Length(memoLog.Text);
  memoLog.SelLength := 0;
  memoLog.ScrollBy(0, memoLog.Lines.Count * 24);
end;

procedure TfrmMain.UpdateAutoState;
begin
  if FLoadedIndex < 0 then
    lblAutoState.Caption := SD(UD('添加目录时会自动扫描含 .pas 的子目录'))
  else
    lblAutoState.Caption := SD(UD('当前引用路径 ') + IntToStr(lstUnitPaths.Items.Count) +
      UD(' 条；添加目录时已自动扫描，可自行增减'));
end;

procedure TfrmMain.FillGuide;
var
  i: integer;
begin
  memoGuide.Lines.BeginUpdate;
  try
    memoGuide.Lines.Clear;
    for i := 0 to GuideLineCount - 1 do
      memoGuide.Lines.Add(GuideLines[i]);
  finally
    memoGuide.Lines.EndUpdate;
  end;
end;

procedure TfrmMain.ClearEditor;
begin
  edDir.Text := '';
  cboKind.ItemIndex := 0;
  cboTargets.ItemIndex := 0;
  cboExisting.ItemIndex := 0;
  seDepth.Value := 6;
  edOutput.Text := '';
  edIntDir.Text := '';
  edModes.Text := 'Debug, Release';
  cboDefaultMode.ItemIndex := 0;
  cboDefaultMode.Text := 'Release';
  cboTester.ItemIndex := 0;
  cboEmitPaths.ItemIndex := 0;
  edDefines.Text := '';
  lstUnitPaths.Items.Clear;
  edNewUnitPath.Text := '';
  chkScan.Checked := false;
  seScanDepth.Value := 6;
  UpdateAutoState;
end;

procedure TfrmMain.LoadEntryIntoUi(e: TPMDirEntry);
var
  i: integer;
begin
  FSuppressClick := true;
  try
    if e = nil then
      begin
        ClearEditor;
        exit;
      end;
    edDir.Text := SD(e.Dir);
    cboKind.ItemIndex := ClampIdx(e.KindIdx, cboKind.Items.Count);
    cboTargets.ItemIndex := ClampIdx(e.TargetsIdx, cboTargets.Items.Count);
    cboExisting.ItemIndex := ClampIdx(e.ExistingIdx, cboExisting.Items.Count);
    seDepth.Value := ClampInt(e.Depth, seDepth.MinValue, seDepth.MaxValue);
    edOutput.Text := SD(e.Output);
    edIntDir.Text := SD(e.IntDir);
    edModes.Text := SD(e.Modes);
    if e.DefaultMode <> '' then
      cboDefaultMode.Text := SD(e.DefaultMode)
    else
      cboDefaultMode.ItemIndex := 0;
    cboTester.ItemIndex := ClampIdx(e.TesterIdx, cboTester.Items.Count);
    cboEmitPaths.ItemIndex := ClampIdx(e.EmitPathsIdx, cboEmitPaths.Items.Count);
    edDefines.Text := SD(e.Defines);
    lstUnitPaths.Items.Clear;
    for i := 0 to e.UnitPaths.Count - 1 do
      lstUnitPaths.Items.Add(SD(UTF8Decode(e.UnitPaths[i])));
    chkScan.Checked := e.Scan;
    seScanDepth.Value := ClampInt(e.ScanDepth, seScanDepth.MinValue, seScanDepth.MaxValue);
  finally
    FSuppressClick := false;
  end;
  UpdateAutoState;
end;

procedure TfrmMain.SelectEntry(idx: integer);
begin
  if (idx < 0) or (idx >= FEntries.Count) then
    begin
      FLoadedIndex := -1;
      lbDirs.ItemIndex := -1;
      LoadEntryIntoUi(nil);
      exit;
    end;
  FLoadedIndex := idx;
  lbDirs.ItemIndex := idx;
  LoadEntryIntoUi(FEntries.Entry(idx));
end;

procedure TfrmMain.RefreshListItems;
var
  i: integer;
begin
  for i := 0 to FEntries.Count - 1 do
    if i < lbDirs.Items.Count then
      lbDirs.Items[i] := SD(FEntries.Entry(i).Summary);
  lbDirs.ItemIndex := FLoadedIndex;
end;

function TfrmMain.ApplyEditor(silent: boolean): boolean;
var
  e: TPMDirEntry;
  dir, s: TPMStr;
  i: integer;
  dup: boolean;

  procedure Complain(const msg: TPMStr);
  begin
    if not silent then
      begin
        SetStatus(UD('修改未保存：') + msg);
        if not FAutoActive then
          MessageDlg(SD(msg), mtWarning, [mbOK], 0);
      end;
  end;

begin
  Result := false;
  if FSuppressClick then
    exit;
  if (FLoadedIndex < 0) or (FLoadedIndex >= FEntries.Count) then
    exit;
  e := FEntries.Entry(FLoadedIndex);

  dir := Trim(UD(edDir.Text));
  if dir = '' then
    begin
      Complain(UD('源码目录不能为空：请点“浏览…”选择一个目录。'));
      exit;
    end;
  dir := PUnify(dir);
  if not SysUtils.DirectoryExists(dir) then
    begin
      Complain(UD('找不到这个目录：') + dir);
      exit;
    end;

  s := Trim(UD(edModes.Text));
  if s = '' then
    begin
      Complain(UD('构建模式不能为空：至少写一个，例如 Release。'));
      exit;
    end;

  e.Dir := dir;
  e.KindIdx := ClampIdx(cboKind.ItemIndex, cboKind.Items.Count);
  e.TargetsIdx := ClampIdx(cboTargets.ItemIndex, cboTargets.Items.Count);
  e.ExistingIdx := ClampIdx(cboExisting.ItemIndex, cboExisting.Items.Count);
  e.Depth := ClampInt(seDepth.Value, 0, 32);
  e.Output := Trim(UD(edOutput.Text));
  e.IntDir := Trim(UD(edIntDir.Text));
  e.Modes := s;
  s := Trim(UD(cboDefaultMode.Text));
  if s = '' then
    s := UD('Release');
  e.DefaultMode := s;
  e.TesterIdx := ClampIdx(cboTester.ItemIndex, cboTester.Items.Count);
  e.EmitPathsIdx := ClampIdx(cboEmitPaths.ItemIndex, cboEmitPaths.Items.Count);
  e.Defines := Trim(UD(edDefines.Text));
  e.UnitPaths.Clear;
  for i := 0 to lstUnitPaths.Items.Count - 1 do
    begin
      s := Trim(UD(lstUnitPaths.Items[i]));
      if s = '' then
        continue;
      dup := false;
      if e.UnitPaths.IndexOf(UTF8Encode(s)) >= 0 then
        dup := true;
      if not dup then
        e.UnitPaths.Add(UTF8Encode(s));
    end;
  e.Scan := chkScan.Checked;
  e.ScanDepth := ClampInt(seScanDepth.Value, 0, 32);

  RefreshListItems;
  Result := true;
end;

function TfrmMain.AddDirectory(const rawDir: TPMStr): integer;
var
  dir: TPMStr;
  idx, i: integer;
  e: TPMDirEntry;
  autoPaths: TStringList;
begin
  dir := PUnify(Trim(rawDir));
  while (Length(dir) > 1) and (dir[Length(dir)] = PathDelim) and (not (Length(dir) <= 3)) do
    Delete(dir, Length(dir), 1);
  Result := -1;
  if dir = '' then
    exit;
  idx := FEntries.IndexOfDir(dir);
  if idx >= 0 then
    begin
      SelectEntry(idx);
      SetStatus(UD('这个目录已经在列表里了，已帮你定位到它：') + dir);
      exit(idx);
    end;
  e := NewDirEntry;
  e.Dir := dir;
  { Friendly default: find the sub folders that already hold .pas units
    (depth 2 is enough for src, src\lib\core, lib\util ...). }
  autoPaths := ScanUnitDirs(dir, 2);
  try
    for i := 0 to autoPaths.Count - 1 do
      e.UnitPaths.Add(autoPaths[i]);
  finally
    autoPaths.Free;
  end;
  FEntries.AddEntry(e);
  Result := FEntries.Count - 1;
  lbDirs.Items.Add(SD(e.Summary));
  if Trim(FScriptPath) = '' then
    begin
      FScriptPath := PCombine(dir, UD('pmmake.pms'));
      edScriptPath.Text := SD(FScriptPath);
    end;
  FScriptAuto := true;
  SelectEntry(Result);
  RefreshScriptView;
  SetStatus(UD('已添加：') + dir + UD('。已自动识别 ') + IntToStr(e.UnitPaths.Count) +
    UD(' 条引用路径，改完点右上角“✔ 保存修改到列表”。'));
end;

{ ---- script --------------------------------------------------------------- }

procedure TfrmMain.RefreshScriptView;
var
  text: TPMStr;
begin
  if FScriptAuto then
    begin
      text := GeneratePmsScript(FEntries, FScriptPath);
      memoScript.Text := SD(text);
      if FEntries.Count = 0 then
        lblScriptState.Caption := SD(UD('状态：还没有添加目录'))
      else if Trim(FScriptPath) = '' then
        lblScriptState.Caption := SD(UD('状态：已自动生成（还没设保存位置）'))
      else
        lblScriptState.Caption := SD(UD('状态：自动生成，未写入磁盘（保存或运行时会自动写入）'));
    end
  else
    begin
      if FileExists(FScriptPath) then
        begin
          memoScript.Text := SD(ReadTextFile(FScriptPath));
          lblScriptState.Caption := SD(UD('状态：外部脚本只读预览 → ') + PFileName(FScriptPath));
        end
      else
        begin
          memoScript.Text := '';
          lblScriptState.Caption := SD(UD('状态：找不到脚本文件 ') + FScriptPath);
        end;
    end;
  memoScript.SelStart := 0;
  memoScript.SelLength := 0;
end;

function TfrmMain.EnsureScriptOnDisk(interactive: boolean; out err: TPMStr): boolean;
var
  text: TPMStr;
begin
  Result := false;
  err := '';
  FScriptPath := PUnify(Trim(UD(edScriptPath.Text)));
  if FScriptPath = '' then
    begin
      err := UD('还没有设置脚本保存位置：请先到“② 脚本预览”里选择保存位置。');
    end
  else if FScriptAuto then
    begin
      if FEntries.Count = 0 then
        err := UD('还没有添加工程目录：请先到“① 目录与参数”点“＋ 添加目录…”。')
      else
        begin
          text := GeneratePmsScript(FEntries, FScriptPath);
          if not EnsureDirOf(FScriptPath) then
            err := UD('无法创建脚本所在目录：') + PParentDir(FScriptPath)
          else if not WriteTextFile(FScriptPath, text) then
            err := UD('无法写入脚本文件：') + FScriptPath
          else
            begin
              memoScript.Text := SD(text);
              lblScriptState.Caption := SD(UD('状态：已保存到 ') + FScriptPath);
              edScriptPath.Text := SD(FScriptPath);
              Result := true;
            end;
        end;
    end
  else if not FileExists(FScriptPath) then
    err := UD('找不到外部脚本文件：') + FScriptPath
  else
    Result := true;

  if (not Result) and (err <> '') then
    begin
      if interactive and (not FAutoActive) then
        MessageDlg(SD(err), mtWarning, [mbOK], 0);
      if FAutoActive and (FAutoTrace <> nil) then
        FAutoTrace.Add('ERROR=' + SD(err));
    end;
end;

{ ---- workers -------------------------------------------------------------- }

function TfrmMain.ActionTitle(kind: TPMWorkKind): TPMStr;
begin
  case kind of
    wkDoctor: Result := UD('环境自检');
    wkDryRun: Result := UD('试运行预览');
    wkGenerate: Result := UD('生成工程文件');
    wkBuild: Result := UD('生成并编译');
    wkBuildTree: Result := UD('编译目录内已有工程');
    wkTester: Result := UD('语法检查');
  else
    Result := UD('处理');
  end;
end;

function TfrmMain.CurrentRunMode: TPMStr;
begin
  case cboRunMode.ItemIndex of
    1: Result := 'Debug';
    2: Result := 'Release';
  else
    Result := '';
  end;
end;

function TfrmMain.CurrentRunDir: TPMStr;
begin
  Result := Trim(UD(edRunDir.Text));
  if (Result = '') and (FEntries.Count > 0) then
    begin
      if (FLoadedIndex >= 0) and (FLoadedIndex < FEntries.Count) then
        Result := FEntries.Entry(FLoadedIndex).Dir
      else
        Result := FEntries.Entry(0).Dir;
    end;
  if Result <> '' then
    Result := PUnify(Result);
end;

procedure TfrmMain.SetBusy(b: boolean);
begin
  btnTopDoctor.Enabled := not b;
  btnAddDir.Enabled := not b;
  btnRemoveDir.Enabled := not b;
  btnLoadSession.Enabled := not b;
  btnSaveSession.Enabled := not b;
  btnApplyEdit.Enabled := not b;
  btnResetDefaults.Enabled := not b;
  btnAutoPaths.Enabled := not b;
  btnPreview.Enabled := not b;
  btnGenerate.Enabled := not b;
  btnBuildNow.Enabled := not b;
  btnTreeNow.Enabled := not b;
  btnTesterNow.Enabled := not b;
  btnDoctorRun.Enabled := not b;
  btnSaveScript.Enabled := not b;
  btnScriptOpen.Enabled := not b;
  btnScriptUseList.Enabled := not b;
  btnRefreshScript.Enabled := not b;
  if b then
    Screen.Cursor := crHourGlass
  else
    Screen.Cursor := crDefault;
end;

procedure TfrmMain.BeginWork(kind: TPMWorkKind; const dir: TPMStr);
begin
  if FWorker <> nil then
    exit;
  memoLog.Clear;
  lblLogState.Caption := SD(UD('日志：正在') + ActionTitle(kind) + UD('…'));
  FWorker := TPMGuiWorker.CreateWork(kind, FScriptPath, CurrentRunMode, dir,
    chkRebuild.Checked, seJobs.Value, chkKeepTester.Checked, chkIgnoreEnv.Checked);
  SetBusy(true);
  tmrPoll.Enabled := true;
  SetStatus(UD('正在') + ActionTitle(kind) +
    UD('… 请稍候：日志会实时显示在“③ 运行与检查”页，完成后这里会自动提示。'));
end;

procedure TfrmMain.RunScriptAction(kind: TPMWorkKind);
var
  err: TPMStr;
begin
  if FWorker <> nil then
    exit;
  pcMain.ActivePage := tsRun;
  if not EnsureScriptOnDisk(true, err) then
    begin
      SetStatus(UD('没有开始：') + err);
      exit;
    end;
  BeginWork(kind, '');
end;

procedure TfrmMain.RunDirAction(kind: TPMWorkKind);
var
  d, err: TPMStr;
begin
  if FWorker <> nil then
    exit;
  pcMain.ActivePage := tsRun;
  d := CurrentRunDir;
  if d = '' then
    err := UD('请先填写“操作目录”，或在“① 目录与参数”里选中一个已添加的目录。')
  else if not SysUtils.DirectoryExists(d) then
    err := UD('操作目录不存在：') + d
  else
    err := '';
  if err <> '' then
    begin
      SetStatus(UD('没有开始：') + err);
      if not FAutoActive then
        MessageDlg(SD(err), mtWarning, [mbOK], 0)
      else if FAutoTrace <> nil then
        FAutoTrace.Add('ERROR=' + SD(err));
      exit;
    end;
  edRunDir.Text := SD(d);
  BeginWork(kind, d);
end;

{ ---- form events ---------------------------------------------------------- }

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FEntries := TPMDirList.Create;
  FLoadedIndex := -1;
  FSuppressClick := false;
  FScriptAuto := true;
  FScriptPath := '';
  FWorker := nil;
  FEnvSummary := '';
  FAutoCmds := TStringList.Create;
  FAutoTrace := nil;
  FAutoShot := '';
  FAutoWait := 0;
  FAutoReport := '';
  FAutoActive := false;
  FAutoIndex := 0;

  FillGuide;
  ClearEditor;
  chkShowAdv.Checked := false;
  pnlAdv.Visible := false;
  lblApplyHint.Visible := true;
  lblEnv.Caption := SD(UD('编译器：正在检测…'));
  edScriptPath.Text := '';
  ParseCommandLine;
  RefreshScriptView;
  tmrEnv.Enabled := true;
  tmrPoll.Enabled := false;
  tmrAuto.Enabled := false;
end;

procedure TfrmMain.FormShow(Sender: TObject);
begin
  if (FAutoCmds.Count > 0) or (FAutoShot <> '') or (FAutoWait > 0) then
    tmrAuto.Enabled := true;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  tmrPoll.Enabled := false;
  tmrAuto.Enabled := false;
  tmrEnv.Enabled := false;
  if FWorker <> nil then
    begin
      FWorker.WaitFor;
      FreeAndNil(FWorker);
    end;
  FEntries.Free;
  FAutoCmds.Free;
  FAutoTrace.Free;
end;

procedure TfrmMain.lbDirsClick(Sender: TObject);
begin
  if FSuppressClick then
    exit;
  if (lbDirs.ItemIndex < 0) or (lbDirs.ItemIndex = FLoadedIndex) then
    exit;
  { Switching rows auto-saves the edits of the row we are leaving. }
  if (FLoadedIndex >= 0) and (FLoadedIndex < FEntries.Count) then
    ApplyEditor(false);
  SelectEntry(lbDirs.ItemIndex);
  if (edRunDir.Text = '') and (FLoadedIndex >= 0) then
    edRunDir.Text := SD(FEntries.Entry(FLoadedIndex).Dir);
end;

procedure TfrmMain.btnAddDirClick(Sender: TObject);
begin
  if FWorker <> nil then
    exit;
  dlgPickDir.InitialDir := SD(PParentDir(FScriptPath));
  if (FScriptPath = '') and (FEntries.Count > 0) then
    dlgPickDir.InitialDir := SD(FEntries.Entry(FEntries.Count - 1).Dir);
  if not dlgPickDir.Execute then
    exit;
  AddDirectory(UD(dlgPickDir.FileName));
end;

procedure TfrmMain.btnRemoveDirClick(Sender: TObject);
var
  idx: integer;
begin
  if FWorker <> nil then
    exit;
  idx := lbDirs.ItemIndex;
  if (idx < 0) or (idx >= FEntries.Count) then
    begin
      SetStatus(UD('移除：请先在左侧列表点中要移除的那一行。'));
      exit;
    end;
  if (not FAutoActive) and
    (MessageDlg(SD(UD('确定从列表移除这个目录吗？') + #13#10 + FEntries.Entry(idx).Dir + #13#10 +
      UD('（只是从工作台列表移除，不会删除磁盘上的任何文件）')),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    exit;
  FEntries.Delete(idx);
  lbDirs.Items.Delete(idx);
  FScriptAuto := true;
  if FEntries.Count = 0 then
    begin
      SelectEntry(-1);
      SetStatus(UD('列表已清空：点击“＋ 添加目录…”重新开始。'));
    end
  else
    begin
      if idx > FEntries.Count - 1 then
        idx := FEntries.Count - 1;
      SelectEntry(idx);
      SetStatus(UD('已移除。'));
    end;
  RefreshScriptView;
end;

procedure TfrmMain.btnLoadSessionClick(Sender: TObject);
var
  fn, scriptFile, err: TPMStr;
  tmp: TPMDirList;
begin
  if FWorker <> nil then
    exit;
  if not dlgSessionOpen.Execute then
    exit;
  fn := UD(dlgSessionOpen.FileName);
  tmp := TPMDirList.Create;
  try
    if not LoadSessionFile(tmp, fn, scriptFile, err) then
      begin
        MessageDlg(SD(err), mtWarning, [mbOK], 0);
        exit;
      end;
    FEntries.Free;
    FEntries := tmp;
    tmp := nil;
    FSuppressClick := true;
    try
      lbDirs.Items.Clear;
      ClearEditor;
      lbDirs.Items.BeginUpdate;
      try
        FLoadedIndex := -1;
        while lbDirs.Items.Count < FEntries.Count do
          lbDirs.Items.Add('');
        RefreshListItems;
      finally
        lbDirs.Items.EndUpdate;
      end;
    finally
      FSuppressClick := false;
    end;
  finally
    tmp.Free;
  end;
  if scriptFile <> '' then
    begin
      FScriptPath := PUnify(scriptFile);
      edScriptPath.Text := SD(FScriptPath);
    end;
  FScriptAuto := true;
  if FEntries.Count > 0 then
    SelectEntry(0)
  else
    SelectEntry(-1);
  RefreshScriptView;
  SetStatus(UD('已载入配置：') + fn + UD('，共 ') + IntToStr(FEntries.Count) + UD(' 个目录。'));
end;

procedure TfrmMain.btnSaveSessionClick(Sender: TObject);
var
  fn, err: TPMStr;
begin
  if FWorker <> nil then
    exit;
  if FEntries.Count = 0 then
    begin
      SetStatus(UD('还没有可保存的内容：请先添加至少一个目录。'));
      exit;
    end;
  dlgSessionSave.InitialDir := SD(PParentDir(FScriptPath));
  dlgSessionSave.FileName := 'pmmake_gui.pmw';
  if not dlgSessionSave.Execute then
    exit;
  fn := UD(dlgSessionSave.FileName);
  if ExtractFileExt(SD(fn)) = '' then
    fn := fn + '.pmw';
  if not SaveSessionFile(FEntries, FScriptPath, fn, err) then
    begin
      MessageDlg(SD(err), mtWarning, [mbOK], 0);
      exit;
    end;
  SetStatus(UD('配置已保存：') + fn + UD('（下次点“载入配置…”接着干）'));
end;

procedure TfrmMain.btnBrowseDirClick(Sender: TObject);
begin
  if FLoadedIndex < 0 then
    begin
      SetStatus(UD('请先点“＋ 添加目录…”或选中一个目录，再浏览替换。'));
      exit;
    end;
  dlgPickDir.InitialDir := SD(PParentDir(Trim(UD(edDir.Text))));
  if dlgPickDir.Execute then
    begin
      edDir.Text := dlgPickDir.FileName;
      SetStatus(UD('目录已填好，记得点“✔ 保存修改到列表”。'));
    end;
end;

procedure TfrmMain.btnApplyEditClick(Sender: TObject);
var
  e: TPMDirEntry;
begin
  if FLoadedIndex < 0 then
    begin
      SetStatus(UD('还没有选中目录：请先点“＋ 添加目录…”。'));
      exit;
    end;
  if ApplyEditor(false) then
    begin
      e := FEntries.Entry(FLoadedIndex);
      SetStatus(UD('✔ 已保存修改：') + e.Dir + UD('（“② 脚本预览”已同步更新）'));
    end;
end;

procedure TfrmMain.btnAddPathClick(Sender: TObject);
var
  s: TPMStr;
begin
  s := Trim(UD(edNewUnitPath.Text));
  if s = '' then
    begin
      SetStatus(UD('请先在文本框里填写要添加的引用路径（如 ..\common），或点“浏览…”直接选文件夹。'));
      exit;
    end;
  if lstUnitPaths.Items.IndexOf(SD(s)) < 0 then
    lstUnitPaths.Items.Add(SD(s));
  edNewUnitPath.Text := '';
  UpdateAutoState;
  SetStatus(UD('已加入引用路径列表（别忘了点“✔ 保存修改到列表”）。'));
end;

procedure TfrmMain.btnDelPathClick(Sender: TObject);
begin
  if lstUnitPaths.ItemIndex >= 0 then
    begin
      lstUnitPaths.Items.Delete(lstUnitPaths.ItemIndex);
      UpdateAutoState;
    end
  else
    SetStatus(UD('请先在引用路径列表里点中要删除的那一条。'));
end;

procedure TfrmMain.btnBrowsePathClick(Sender: TObject);
var
  base, target, rel: TPMStr;
begin
  if FLoadedIndex < 0 then
    begin
      SetStatus(UD('请先选中一个目录，再添加引用路径。'));
      exit;
    end;
  base := PUnify(Trim(UD(edDir.Text)));
  if not SysUtils.DirectoryExists(base) then
    begin
      SetStatus(UD('源码目录不存在：请先设置一个存在的源码目录。'));
      exit;
    end;
  dlgPickDir.Title := SD(UD('选择单元所在文件夹（自动换算成相对源码目录的路径）'));
  dlgPickDir.InitialDir := SD(base);
  if not dlgPickDir.Execute then
    exit;
  target := PUnify(UD(dlgPickDir.FileName));
  rel := RelToDir(base, target);
  if lstUnitPaths.Items.IndexOf(SD(rel)) < 0 then
    lstUnitPaths.Items.Add(SD(rel));
  UpdateAutoState;
  SetStatus(UD('已加入引用路径：') + rel + UD('（别忘了点“✔ 保存修改到列表”）'));
end;

procedure TfrmMain.btnAutoPathsClick(Sender: TObject);
var
  base, rel: TPMStr;
  found: TStringList;
  i, added: integer;
begin
  if FLoadedIndex < 0 then
    begin
      SetStatus(UD('请先点“＋ 添加目录…”选中一个目录。'));
      exit;
    end;
  base := PUnify(Trim(UD(edDir.Text)));
  if not SysUtils.DirectoryExists(base) then
    begin
      SetStatus(UD('源码目录不存在：请先用“浏览…”选一个存在的目录。'));
      exit;
    end;
  found := ScanUnitDirs(base, 2);
  added := 0;
  try
    for i := 0 to found.Count - 1 do
      begin
        rel := UTF8Decode(found[i]);
        if lstUnitPaths.Items.IndexOf(SD(rel)) < 0 then
          begin
            lstUnitPaths.Items.Add(SD(rel));
            Inc(added);
          end;
      end;
  finally
    found.Free;
  end;
  UpdateAutoState;
  if added > 0 then
    SetStatus(UD('自动识别完成：新增 ') + IntToStr(added) +
      UD(' 条引用路径（原有都保留）。满意后点“✔ 保存修改到列表”。'))
  else if lstUnitPaths.Items.Count > 0 then
    SetStatus(UD('自动识别完成：没有发现新的含 .pas 子目录，当前列表已经覆盖。'))
  else
    SetStatus(UD('没找到含 .pas 的子文件夹：可点“浏览…”手选单元目录，或留空由引擎自动查找。'));
end;

procedure TfrmMain.btnBrowseOutputClick(Sender: TObject);
var
  base, target, rel: TPMStr;
begin
  if (FLoadedIndex < 0) or (Trim(edDir.Text) = '') then
    begin
      SetStatus(UD('请先选中一个目录并设置源码目录。'));
      exit;
    end;
  base := PUnify(Trim(UD(edDir.Text)));
  if not SysUtils.DirectoryExists(base) then
    begin
      SetStatus(UD('源码目录不存在：请先修正“源码目录”。'));
      exit;
    end;
  dlgPickDir.Title := SD(UD('选择 exe 输出文件夹（会自动换算成相对源码目录的路径）'));
  dlgPickDir.InitialDir := SD(base);
  if not dlgPickDir.Execute then
    exit;
  target := PUnify(UD(dlgPickDir.FileName));
  rel := RelToDir(base, target);
  edOutput.Text := SD(rel);
  if Pos(':', SD(rel)) > 0 then
    SetStatus(UD('该目录与源码目录不在同一个盘符，已填绝对路径：') + rel)
  else
    SetStatus(UD('输出目录已换算成相对路径：') + rel + UD('（记得点“✔ 保存修改到列表”）'));
end;

procedure TfrmMain.btnBrowseIntDirClick(Sender: TObject);
var
  base, target, rel: TPMStr;
begin
  if (FLoadedIndex < 0) or (Trim(edDir.Text) = '') then
    begin
      SetStatus(UD('请先选中一个目录并设置源码目录。'));
      exit;
    end;
  base := PUnify(Trim(UD(edDir.Text)));
  if not SysUtils.DirectoryExists(base) then
    begin
      SetStatus(UD('源码目录不存在：请先修正“源码目录”。'));
      exit;
    end;
  dlgPickDir.Title := SD(UD('选择中间文件文件夹（会自动换算成相对源码目录的路径）'));
  dlgPickDir.InitialDir := SD(base);
  if not dlgPickDir.Execute then
    exit;
  target := PUnify(UD(dlgPickDir.FileName));
  rel := RelToDir(base, target);
  edIntDir.Text := SD(rel);
  if Pos(':', SD(rel)) > 0 then
    SetStatus(UD('该目录与源码目录不在同一个盘符，已填绝对路径：') + rel)
  else
    SetStatus(UD('中间目录已换算成相对路径：') + rel + UD('（记得点“✔ 保存修改到列表”）'));
end;

procedure TfrmMain.btnResetDefaultsClick(Sender: TObject);
begin
  if FLoadedIndex < 0 then
    begin
      SetStatus(UD('请先选中一个目录，再恢复默认值。'));
      exit;
    end;
  cboKind.ItemIndex := 0;
  cboTargets.ItemIndex := 0;
  cboExisting.ItemIndex := 0;
  seDepth.Value := 6;
  edOutput.Text := '';
  edIntDir.Text := '';
  edModes.Text := 'Debug, Release';
  cboDefaultMode.ItemIndex := 0;
  cboDefaultMode.Text := 'Release';
  cboTester.ItemIndex := 0;
  cboEmitPaths.ItemIndex := 0;
  edDefines.Text := '';
  chkScan.Checked := false;
  seScanDepth.Value := 6;
  SetStatus(UD('已填回推荐默认值（源码目录和单元引用路径保持不变）。满意后点“✔ 保存修改到列表”。'));
end;

procedure TfrmMain.chkShowAdvClick(Sender: TObject);
begin
  pnlAdv.Visible := chkShowAdv.Checked;
  lblApplyHint.Visible := not chkShowAdv.Checked;
  if chkShowAdv.Checked then
    pnlAdv.BringToFront;
end;

procedure TfrmMain.edScriptPathEditingDone(Sender: TObject);
var
  p: TPMStr;
begin
  p := PUnify(Trim(UD(edScriptPath.Text)));
  if p = FScriptPath then
    exit;
  FScriptPath := p;
  if FScriptAuto then
    RefreshScriptView;
end;

procedure TfrmMain.btnScriptBrowseClick(Sender: TObject);
begin
  if FWorker <> nil then
    exit;
  if FScriptPath <> '' then
    dlgSaveScript.InitialDir := SD(PParentDir(FScriptPath))
  else if FEntries.Count > 0 then
    dlgSaveScript.InitialDir := SD(FEntries.Entry(0).Dir);
  dlgSaveScript.FileName := 'pmmake.pms';
  if not dlgSaveScript.Execute then
    exit;
  FScriptPath := PUnify(UD(dlgSaveScript.FileName));
  if ExtractFileExt(SD(FScriptPath)) = '' then
    FScriptPath := FScriptPath + '.pms';
  FScriptAuto := true;
  edScriptPath.Text := SD(FScriptPath);
  RefreshScriptView;
  SetStatus(UD('脚本保存位置已改为：') + FScriptPath + UD('（相对路径已自动重算）'));
end;

procedure TfrmMain.btnRefreshScriptClick(Sender: TObject);
begin
  if FScriptAuto then
    RefreshScriptView
  else
    begin
      FScriptPath := PUnify(Trim(UD(edScriptPath.Text)));
      RefreshScriptView;
      SetStatus(UD('已从磁盘重新载入外部脚本。'));
    end;
end;

procedure TfrmMain.btnCopyScriptClick(Sender: TObject);
begin
  Clipboard.AsText := memoScript.Text;
  SetStatus(UD('脚本全文已复制到剪贴板。'));
end;

procedure TfrmMain.btnSaveScriptClick(Sender: TObject);
var
  fn, err: TPMStr;
begin
  if FWorker <> nil then
    exit;
  FScriptPath := PUnify(Trim(UD(edScriptPath.Text)));
  if FScriptPath = '' then
    begin
      MessageDlg('请先填写或选择脚本保存位置。', mtWarning, [mbOK], 0);
      exit;
    end;
  if not EnsureDirOf(FScriptPath) then
    begin
      MessageDlg(SD(UD('无法创建脚本所在目录：') + PParentDir(FScriptPath)), mtWarning, [mbOK], 0);
      exit;
    end;
  if FScriptAuto then
    begin
      if not EnsureScriptOnDisk(true, err) then
        exit;
    end
  else
    begin
      { External script is shown read-only; re-save the memo text as-is. }
      fn := FScriptPath;
      if not WriteTextFile(fn, UD(memoScript.Text)) then
        begin
          MessageDlg(SD(UD('无法写入脚本文件：') + fn), mtWarning, [mbOK], 0);
          exit;
        end;
      lblScriptState.Caption := SD(UD('状态：已保存到 ') + fn);
    end;
  SetStatus(UD('✔ 脚本已保存：') + FScriptPath + UD('（命令行可直接：pmmake.exe "' ) +
    FScriptPath + UD('"）'));
end;

procedure TfrmMain.btnScriptOpenClick(Sender: TObject);
begin
  if FWorker <> nil then
    exit;
  if Trim(FScriptPath) <> '' then
    dlgOpenPms.InitialDir := SD(PParentDir(FScriptPath));
  if not dlgOpenPms.Execute then
    exit;
  FScriptPath := PUnify(UD(dlgOpenPms.FileName));
  FScriptAuto := false;
  edScriptPath.Text := SD(FScriptPath);
  RefreshScriptView;
  SetStatus(UD('已打开外部脚本：') + FScriptPath + UD('，“③ 运行与检查”的按钮都会作用在它上面。'));
end;

procedure TfrmMain.btnScriptUseListClick(Sender: TObject);
begin
  FScriptAuto := true;
  RefreshScriptView;
  if FEntries.Count > 0 then
    SetStatus(UD('已回到“由目录列表自动生成脚本”模式。'))
  else
    SetStatus(UD('还没有添加目录：请先到“① 目录与参数”点“＋ 添加目录…”。'));
end;

procedure TfrmMain.btnPreviewClick(Sender: TObject);
begin
  RunScriptAction(wkDryRun);
end;

procedure TfrmMain.btnGenerateClick(Sender: TObject);
begin
  RunScriptAction(wkGenerate);
end;

procedure TfrmMain.btnBuildNowClick(Sender: TObject);
begin
  RunScriptAction(wkBuild);
end;

procedure TfrmMain.btnTreeNowClick(Sender: TObject);
begin
  RunDirAction(wkBuildTree);
end;

procedure TfrmMain.btnTesterNowClick(Sender: TObject);
begin
  RunDirAction(wkTester);
end;

procedure TfrmMain.btnDoctorClick(Sender: TObject);
begin
  if FWorker <> nil then
    exit;
  pcMain.ActivePage := tsRun;
  BeginWork(wkDoctor, '');
end;

procedure TfrmMain.btnRunDirBrowseClick(Sender: TObject);
begin
  if Trim(UD(edRunDir.Text)) <> '' then
    dlgPickDir.InitialDir := SD(PParentDir(PUnify(Trim(UD(edRunDir.Text)))));
  if dlgPickDir.Execute then
    edRunDir.Text := dlgPickDir.FileName;
end;

procedure TfrmMain.btnCopyLogClick(Sender: TObject);
begin
  Clipboard.AsText := memoLog.Text;
  SetStatus(UD('日志已复制到剪贴板。'));
end;

procedure TfrmMain.btnSaveLogClick(Sender: TObject);
var
  fn: TPMStr;
begin
  if memoLog.Lines.Count = 0 then
    begin
      SetStatus(UD('日志是空的，没有可保存的内容。'));
      exit;
    end;
  dlgLogSave.FileName := 'pmmake_gui_log.txt';
  if not dlgLogSave.Execute then
    exit;
  fn := PUnify(UD(dlgLogSave.FileName));
  if ExtractFileExt(SD(fn)) = '' then
    fn := fn + '.txt';
  if WriteTextFile(fn, UD(memoLog.Text)) then
    SetStatus(UD('日志已保存：') + fn)
  else
    MessageDlg(SD(UD('无法写入日志文件：') + fn), mtWarning, [mbOK], 0);
end;

procedure TfrmMain.btnClearLogClick(Sender: TObject);
begin
  memoLog.Clear;
  lblLogState.Caption := SD(UD('日志：空'));
end;

procedure TfrmMain.tmrEnvTimer(Sender: TObject);
var
  chain: TPMToolchain;
  s: TPMStr;
begin
  tmrEnv.Enabled := false;
  try
    try
      chain := TPMToolchain.Create;
      try
        chain.Detect;
        s := UD('编译器：');
        if chain.CanBuildLpi then
          s := s + UD('Lazarus / FPC 可用')
        else
          s := s + UD('Lazarus / FPC 未找到');
        s := s + UD(' ｜ ');
        if chain.CanBuildDproj then
          s := s + UD('Delphi 可用')
        else
          s := s + UD('Delphi 未找到');
        FEnvSummary := s;
      finally
        chain.Free;
      end;
    except
      on E: Exception do
        FEnvSummary := UD('编译器检测失败：') + E.Message;
    end;
  finally
    lblEnv.Caption := SD(FEnvSummary);
  end;
end;

procedure TfrmMain.tmrPollTimer(Sender: TObject);
var
  n: integer;
  sum, prev: TPMStr;
  ok: boolean;
begin
  if FWorker = nil then
    begin
      tmrPoll.Enabled := false;
      exit;
    end;
  prev := UD(IntToStr(memoLog.Lines.Count));
  FWorker.PollLogs(memoLog.Lines);
  n := memoLog.Lines.Count;
  if UD(IntToStr(n)) <> prev then
    begin
      lblLogState.Caption := SD(UD('日志：') + IntToStr(n) + UD(' 行（进行中…）'));
      ScrollLogToEnd;
    end;
  if not FWorker.Done then
    exit;

  FWorker.PollLogs(memoLog.Lines);
  FWorker.WaitFor;
  sum := FWorker.Summary;
  ok := FWorker.Ok;
  FreeAndNil(FWorker);
  tmrPoll.Enabled := false;

  memoLog.Lines.Add('');
  memoLog.Lines.Add(SD(sum));
  lblLogState.Caption := SD(UD('日志：') + IntToStr(memoLog.Lines.Count) + UD(' 行（已完成）'));
  ScrollLogToEnd;

  SetBusy(false);
  if ok then
    SetStatus(UD('✔ 完成：') + sum)
  else
    SetStatus(UD('✖ 有问题：') + sum);

  if FAutoActive and (FAutoTrace <> nil) then
    begin
      FAutoTrace.Add('summary=' + SD(sum));
      FAutoTrace.Add('ok=' + BoolToStr(ok, true));
      NextAutoCmd;
    end;
end;

{ ---- unattended command line ---------------------------------------------- }

procedure TfrmMain.ParseCommandLine;
var
  i: integer;
  a, key, val: string;
  adds: TStringList;
  doctor, preview, build, ignoreEnv, writeScript, showAdv: boolean;
  genScript, outPms, loadSess, saveSess, mode, runDir, runAction, reportFile, pageIdx: string;
  shot: string;
  waitMs: integer;

  procedure Note(const s: string);
  begin
    // unknown switches are tolerated silently; keep hook for debugging
    if FAutoCmds.IndexOf('note:' + s) < 0 then
      ;
  end;

begin
  adds := TStringList.Create;
  doctor := false;
  preview := false;
  build := false;
  ignoreEnv := false;
  writeScript := false;
  showAdv := false;
  genScript := '';
  outPms := '';
  loadSess := '';
  saveSess := '';
  mode := '';
  runDir := '';
  runAction := '';
  reportFile := '';
  pageIdx := '';
  shot := '';
  waitMs := 0;

  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      key := LowerCase(a);
      val := '';
      if Pos('=', a) > 0 then
        begin
          key := LowerCase(Copy(a, 1, Pos('=', a) - 1));
          val := Copy(a, Pos('=', a) + 1, MaxInt);
        end;
      if key = '--doctor' then
        doctor := true
      else if key = '--report' then
        reportFile := val
      else if key = '--generate' then
        genScript := val
      else if key = '--preview' then
        preview := true
      else if key = '--build' then
        build := true
      else if key = '--ignore-env' then
        ignoreEnv := true
      else if key = '--mode' then
        mode := val
      else if key = '--shot' then
        shot := val
      else if key = '--wait' then
        waitMs := StrToIntDef(val, 0)
      else if key = '--add-dir' then
        adds.Add(val)
      else if key = '--out' then
        outPms := val
      else if key = '--write-script' then
        writeScript := true
      else if key = '--run' then
        runAction := LowerCase(val)
      else if key = '--rundir' then
        runDir := val
      else if key = '--load-session' then
        loadSess := val
      else if key = '--save-session' then
        saveSess := val
      else if key = '--page' then
        pageIdx := val
      else if key = '--show-adv' then
        showAdv := true
      else if key = '--auto' then
        Note(a);
    end;

  if (reportFile <> '') and (not doctor) then
    doctor := true;

  if loadSess <> '' then
    FAutoCmds.Add('loadsession:' + loadSess);
  for i := 0 to adds.Count - 1 do
    FAutoCmds.Add('add:' + adds[i]);
  if genScript <> '' then
    begin
      FAutoCmds.Add('out:' + genScript);
      FAutoCmds.Add('ext');
    end
  else if outPms <> '' then
    FAutoCmds.Add('out:' + outPms);
  if mode <> '' then
    FAutoCmds.Add('mode:' + mode);
  if ignoreEnv then
    FAutoCmds.Add('ignoreenv');
  if runDir <> '' then
    FAutoCmds.Add('rundir:' + runDir);
  if doctor then
    FAutoCmds.Add('doctor');
  if writeScript then
    FAutoCmds.Add('write');
  if preview then
    FAutoCmds.Add('run:dry');
  if runAction <> '' then
    FAutoCmds.Add('run:' + runAction)
  else if genScript <> '' then
    begin
      if build then
        FAutoCmds.Add('run:build')
      else if not preview then
        FAutoCmds.Add('run:gen');
    end;
  if saveSess <> '' then
    FAutoCmds.Add('savesession:' + saveSess);
  if (reportFile <> '') and (FAutoCmds.Count > 0) then
    FAutoReport := PUnify(reportFile);
  if showAdv then
    FAutoCmds.Add('showadv');
  if pageIdx <> '' then
    FAutoCmds.Add('page:' + pageIdx);

  if shot <> '' then
    FAutoShot := PUnify(shot);
  FAutoWait := waitMs;
  FAutoActive := (FAutoCmds.Count > 0) or (FAutoShot <> '') or (FAutoWait > 0);
  adds.Free;
end;

procedure TfrmMain.NextAutoCmd;
var
  cmd, rest: TPMStr;
  p: integer;
  ok: boolean;
  err: TPMStr;
begin
  while (FAutoCmds <> nil) and (FAutoIndex < FAutoCmds.Count) do
    begin
      cmd := UTF8Decode(FAutoCmds[FAutoIndex]);
      Inc(FAutoIndex);
      p := Pos(':', cmd);
      if p > 0 then
        begin
          rest := Copy(cmd, p + 1, MaxInt);
          cmd := Copy(cmd, 1, p - 1);
        end
      else
        rest := '';

      if cmd = 'add' then
        AddDirectory(rest)
      else if cmd = 'run:dry' then
        begin
          RunScriptAction(wkDryRun);
          exit;
        end
      else if cmd = 'run:gen' then
        begin
          RunScriptAction(wkGenerate);
          exit;
        end
      else if cmd = 'run:build' then
        begin
          RunScriptAction(wkBuild);
          exit;
        end
      else if cmd = 'run:tree' then
        begin
          RunDirAction(wkBuildTree);
          exit;
        end
      else if cmd = 'run:tester' then
        begin
          RunDirAction(wkTester);
          exit;
        end
      else if cmd = 'run:doctor' then
        begin
          BeginWork(wkDoctor, '');
          exit;
        end
      else if cmd = 'loadsession' then
        begin
          ok := LoadSessionFile(FEntries, rest, FScriptPath, err);
          FAutoTrace.Add('loadsession=' + BoolToStr(ok, true));
          if ok then
            begin
              lbDirs.Items.BeginUpdate;
              try
                lbDirs.Items.Clear;
                FLoadedIndex := -1;
                while lbDirs.Items.Count < FEntries.Count do
                  lbDirs.Items.Add('');
                RefreshListItems;
              finally
                lbDirs.Items.EndUpdate;
              end;
              edScriptPath.Text := SD(FScriptPath);
              FScriptAuto := true;
              if FEntries.Count > 0 then
                SelectEntry(0);
              RefreshScriptView;
            end
          else
            FAutoTrace.Add('loadsession_error=' + SD(err));
        end
      else if cmd = 'out' then
        begin
          FScriptPath := PUnify(rest);
          edScriptPath.Text := SD(FScriptPath);
          FScriptAuto := true;
          RefreshScriptView;
        end
      else if cmd = 'ext' then
        begin
          FScriptAuto := false;
          RefreshScriptView;
        end
      else if cmd = 'mode' then
        begin
          if SameText(rest, 'Debug') then
            cboRunMode.ItemIndex := 1
          else if SameText(rest, 'Release') then
            cboRunMode.ItemIndex := 2
          else
            cboRunMode.ItemIndex := 0;
        end
      else if cmd = 'ignoreenv' then
        chkIgnoreEnv.Checked := true
      else if cmd = 'rundir' then
        edRunDir.Text := SD(PUnify(rest))
      else if cmd = 'showadv' then
        begin
          chkShowAdv.Checked := true;
          chkShowAdvClick(chkShowAdv);
          FAutoTrace.Add('showadv=true');
        end
      else if cmd = 'page' then
        pcMain.ActivePageIndex := StrToIntDef(SD(rest), 0)
      else if cmd = 'write' then
        begin
          ok := EnsureScriptOnDisk(false, err);
          FAutoTrace.Add('write=' + BoolToStr(ok, true));
        end
      else if cmd = 'doctor' then
        begin
          BeginWork(wkDoctor, '');
          exit;
        end
      else if cmd = 'run' then
        begin
          if rest = 'dry' then
            RunScriptAction(wkDryRun)
          else if (rest = 'gen') or (rest = 'generate') then
            RunScriptAction(wkGenerate)
          else if rest = 'build' then
            RunScriptAction(wkBuild)
          else if rest = 'tree' then
            RunDirAction(wkBuildTree)
          else if rest = 'tester' then
            RunDirAction(wkTester)
          else if rest = 'doctor' then
            begin
              BeginWork(wkDoctor, '');
              exit;
            end;
          if FWorker <> nil then
            exit; // resumed by tmrPollTimer when the worker is done
        end
      else if cmd = 'savesession' then
        begin
          ok := SaveSessionFile(FEntries, FScriptPath, rest, err);
          FAutoTrace.Add('savesession=' + BoolToStr(ok, true));
        end;
    end;
  FinishAuto;
end;

procedure TfrmMain.FinishAuto;
var
  bmp: TBitmap;
  startTick: Int64;
  trace: TStringList;
begin
  try
    Application.ProcessMessages;
    Sleep(120);
    Application.ProcessMessages;
    Application.ProcessMessages;

    if FAutoShot <> '' then
      begin
        bmp := GetFormImage;
        try
          bmp.SaveToFile(SD(FAutoShot));
        finally
          bmp.Free;
        end;
      end;

    if FAutoReport <> '' then
      WriteTextFile(FAutoReport, UD(memoLog.Text));

    if (FAutoTrace <> nil) and (FAutoShot <> '') then
      begin
        trace := TStringList.Create;
        try
          trace.Add('shot=' + SD(FAutoShot));
          trace.Add('page=' + IntToStr(pcMain.ActivePageIndex));
          trace.Add('form=' + IntToStr(ClientWidth) + 'x' + IntToStr(ClientHeight));
          trace.Add('entries=' + IntToStr(FEntries.Count));
          trace.Add('script_auto=' + IntToStr(Ord(FScriptAuto)));
          trace.Add('script=' + SD(FScriptPath));
          trace.Add('env=' + SD(FEnvSummary));
          trace.Add('status=' + lblStatus.Caption);
          trace.Add('script_state=' + lblScriptState.Caption);
          trace.Add('log_lines=' + IntToStr(memoLog.Lines.Count));
          trace.Add('--- trace ---');
          trace.AddStrings(FAutoTrace);
          WriteTextFile(FAutoShot + '.txt', UD(trace.Text));
        finally
          trace.Free;
        end;
      end;

    if FAutoWait > 0 then
      begin
        startTick := TickMs;
        while (TickMs - startTick) < FAutoWait do
          begin
            Application.ProcessMessages;
            Sleep(20);
          end;
      end;
  finally
    Close;
  end;
end;

procedure TfrmMain.tmrAutoTimer(Sender: TObject);
var
  i: integer;
  s: string;
begin
  tmrAuto.Enabled := false;
  FAutoTrace := TStringList.Create;
  s := '';
  for i := 1 to ParamCount do
    s := s + ' ' + ParamStr(i);
  FAutoTrace.Add('cmdline=' + s);
  NextAutoCmd;
end;

end.