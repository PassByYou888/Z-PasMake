unit PM.UI.Worker;

{ ============================================================================
  Z-PasMake 中文工作台 - 后台工作线程。

  编译、生成、语法检查都可能跑几十秒甚至几分钟；如果直接在主线程里跑，
  窗口会假死、日志也刷不出来。这个单元把耗时操作放进 TThread：

    * 线程只负责干活，所有界面文字先进一个受保护的队列；
    * 主窗口用一个 120ms 的 TTimer 把队列搬进日志框（PollLogs），
      不做跨线程 Synchronize，因此既不会死锁也不依赖消息顺序；
    * 线程结束时置 Done，主窗口看到后在主线程里读 Summary / Result。

  引擎（TPMMakeEngine / BuildTree / RunSilentTester）和命令行用的是同一套，
  这里只是换了一个日志落点。
  ============================================================================ }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

interface

uses
  Classes, SysUtils, SyncObjs,
  PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.Engine, PM.Toolchain, PM.EnvReport, PM.Tree, PM.Tester;

type
  TPMWorkKind = (wkNone, wkDoctor, wkDryRun, wkGenerate, wkBuild, wkBuildTree, wkTester);

  TPMGuiWorker = class(TThread)
  private
    FKind: TPMWorkKind;
    FScript: TPMStr;
    FMode: TPMStr;
    FDir: TPMStr;
    FRebuild: boolean;
    FJobs: integer;
    FKeepTester: boolean;
    FIgnoreEnv: boolean;
    FLog: TPMLogger;
    FLock: TCriticalSection;
    FLines: TStringList;
    FDone: boolean;
    FOk: boolean;
    FSummary: TPMStr;
    procedure HandleLog(kind: TPMLogKind; const msg: TPMStr);
    procedure Push(const line: TPMStr);
    procedure PushText(const text: TPMStr);
    procedure DoDoctor;
    procedure DoScriptRun(dry, build: boolean);
    procedure DoBuildTree;
    procedure DoTester;
  protected
    procedure Execute; override;
  public
    constructor CreateWork(AKind: TPMWorkKind; const AScript, AMode, ADir: TPMStr;
      ARebuild: boolean; AJobs: integer; AKeepTester, AIgnoreEnv: boolean);
    destructor Destroy; override;
    { 主线程调用：把排队的日志行搬进 dst。 }
    procedure PollLogs(dst: TStrings);
    property Kind: TPMWorkKind read FKind;
    property Done: boolean read FDone;
    property Ok: boolean read FOk;
    { 最终一行摘要（UTF-8 文本），Done 之后才有效。 }
    property Summary: TPMStr read FSummary;
  end;

implementation

constructor TPMGuiWorker.CreateWork(AKind: TPMWorkKind; const AScript, AMode, ADir: TPMStr;
  ARebuild: boolean; AJobs: integer; AKeepTester, AIgnoreEnv: boolean);
begin
  inherited Create(True); // start suspended so every field is set first
  FreeOnTerminate := False;
  FKind := AKind;
  FScript := AScript;
  FMode := AMode;
  FDir := ADir;
  FRebuild := ARebuild;
  FJobs := AJobs;
  FKeepTester := AKeepTester;
  FIgnoreEnv := AIgnoreEnv;
  FDone := false;
  FOk := false;
  FSummary := '';
  FLock := TCriticalSection.Create;
  FLines := TStringList.Create;
  FLog := TPMLogger.Create;
  FLog.OnLog := HandleLog;
  Start;
end;

destructor TPMGuiWorker.Destroy;
begin
  FLog.Free;
  FLines.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TPMGuiWorker.Push(const line: TPMStr);
begin
  FLock.Enter;
  try
    FLines.Add(UTF8Encode(line));
  finally
    FLock.Leave;
  end;
end;

procedure TPMGuiWorker.PushText(const text: TPMStr);
var
  i: integer;
  cur: TPMStr;
  ch: WideChar;
begin
  cur := '';
  for i := 1 to Length(text) do
    begin
      ch := text[i];
      if (ch = #13) or (ch = #10) then
        begin
          if (ch = #10) or (cur <> '') then
            begin
              if (ch = #10) and (i > 1) and (text[i - 1] = #13) and (cur = '') then
                continue;
              Push(cur);
              cur := '';
            end;
        end
      else
        cur := cur + ch;
    end;
  if cur <> '' then
    Push(cur);
end;

procedure TPMGuiWorker.HandleLog(kind: TPMLogKind; const msg: TPMStr);
var
  prefix: string;
begin
  case kind of
    lkInfo: prefix := '';
    lkDetail: prefix := '    ';
    lkWarn: prefix := '⚠ 注意：';
    lkError: prefix := '✖ 错误：';
  else
    prefix := '';
  end;
  Push(UTF8Decode(prefix) + msg);
end;

procedure TPMGuiWorker.PollLogs(dst: TStrings);
var
  i: integer;
begin
  FLock.Enter;
  try
    if FLines.Count > 0 then
      begin
        for i := 0 to FLines.Count - 1 do
          dst.Add(FLines[i]);
        FLines.Clear;
      end;
  finally
    FLock.Leave;
  end;
end;

procedure TPMGuiWorker.DoDoctor;
var
  chain: TPMToolchain;
  report: TPMStr;
begin
  Push(UTF8Decode('=== 环境自检：检查本机的 FPC / Lazarus / Delphi / msbuild ==='));
  chain := TPMToolchain.Create;
  try
    chain.Detect;
    report := BuildEnvReport(chain, PMVersion);
    PushText(report);
    FSummary := UTF8Decode('环境自检完成：') + EnvShortVerdict(chain);
    FOk := EnvReady(chain, enAny);
    if not FOk then
      FSummary := FSummary + UTF8Decode('（当前没有可用的编译工具链，仍可生成工程文件，但无法编译）');
  finally
    chain.Free;
  end;
end;

procedure TPMGuiWorker.DoScriptRun(dry, build: boolean);
var
  engine: TPMMakeEngine;
  res: TPMMakeResult;
  warn: integer;
  s: TPMStr;
begin
  if dry then
    Push(UTF8Decode('=== 试运行（--dry-run）：只解析脚本，不写任何文件 ==='))
  else if build then
    Push(UTF8Decode('=== 生成工程文件并立即编译 ==='))
  else
    Push(UTF8Decode('=== 生成工程文件（写入 .lpi / .dproj） ==='));
  Push(UTF8Decode('脚本：') + FScript);

  engine := TPMMakeEngine.Create;
  try
    engine.Log := FLog;
    engine.Build := build and (not dry);
    engine.BuildMode := FMode;
    engine.Rebuild := FRebuild;
    engine.IgnoreEnv := FIgnoreEnv;
    if dry then
      res := engine.DryRun(FScript)
    else
      res := engine.Run(FScript);
    warn := FLog.CountOf(lkWarn);

    if dry then
      s := UTF8Decode(Format('试运行完成：识别到 %d 个工程，将生成 .dproj %d 个、.lpi %d 个，问题 %d 处，警告 %d 条（未写入任何文件）。',
        [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed, warn]))
    else
      begin
        s := UTF8Decode(Format('生成完成：工程 %d 个，.dproj %d 个、.lpi %d 个，失败 %d，警告 %d 条',
          [res.Projects, res.DProjFiles, res.LPiFiles, res.Failed, warn]));
        if res.Corrected + res.Kept > 0 then
          s := s + UTF8Decode(Format('；已有工程修正 %d 个、保持 %d 个', [res.Corrected, res.Kept]));
        if res.Testers > 0 then
          s := s + UTF8Decode(Format('；tester 生成 %d 个', [res.Testers]));
        s := s + UTF8Decode('。');
        if build then
          begin
            s := s + #13#10 + UTF8Decode(Format('编译结果：成功 %d 个，失败 %d 个',
              [res.Builds, res.BuildFailed]));
            if res.Testers > 0 then
              s := s + UTF8Decode(Format('；tester 编译成功 %d 个，失败 %d 个',
                [res.TesterBuilds, res.TesterBuildFailed]));
            s := s + UTF8Decode('。');
          end;
      end;
    FSummary := s;
    FOk := (res.Failed = 0) and (res.BuildFailed = 0) and (res.TesterBuildFailed = 0);
  finally
    engine.Free;
  end;
end;

procedure TPMGuiWorker.DoBuildTree;
var
  opt: TPMTreeOptions;
  chain: TPMToolchain;
  res: TPMTreeResult;
begin
  Push(UTF8Decode('=== 只编译目录内已有工程（--build-tree，不生成新工程文件） ==='));
  Push(UTF8Decode('目录：') + FDir);
  DefaultTreeOptions(opt);
  opt.Root := FDir;
  opt.Mode := FMode;
  opt.Rebuild := FRebuild;
  if FJobs > 0 then
    opt.MaxJobs := FJobs;
  opt.LogDir := '';
  opt.WantLpi := true;
  opt.WantDproj := true;
  opt.Depth := 0;
  opt.DryRun := false;
  chain := TPMToolchain.Create;
  try
    chain.Detect;
    res := BuildTree(opt, chain, FLog);
    FSummary := UTF8Decode(Format('目录编译完成：发现工程 %d 个，成功 %d 个，失败 %d 个，跳过 %d 个，用时 %.1f 秒。',
      [res.Found, res.Built, res.Failed, res.Skipped, res.Milliseconds / 1000.0]));
    FOk := (res.Failed = 0);
  finally
    chain.Free;
  end;
end;

procedure TPMGuiWorker.DoTester;
var
  chain: TPMToolchain;
  unitsFound, okCount, failCount, skipCount: integer;
  ok: boolean;
begin
  Push(UTF8Decode('=== 语法检查（--tester：生成临时 tester 只编译不运行，结束后自动清理） ==='));
  Push(UTF8Decode('目录：') + FDir);
  chain := TPMToolchain.Create;
  try
    chain.Detect;
    unitsFound := 0;
    okCount := 0;
    failCount := 0;
    skipCount := 0;
    ok := RunSilentTester(FDir, FMode, [potDelphi, potLazarus], FKeepTester,
      chain, FLog, unitsFound, okCount, failCount, skipCount);
    FSummary := UTF8Decode(Format('语法检查完成：扫描到单元 %d 个；通过 %d 套，失败 %d 套，跳过 %d 套（缺少对应工具链时记为跳过）。',
      [unitsFound, okCount, failCount, skipCount]));
    FOk := ok;
  finally
    chain.Free;
  end;
end;

procedure TPMGuiWorker.Execute;
begin
  try
    try
      case FKind of
        wkDoctor: DoDoctor;
        wkDryRun: DoScriptRun(true, false);
        wkGenerate: DoScriptRun(false, false);
        wkBuild: DoScriptRun(false, true);
        wkBuildTree: DoBuildTree;
        wkTester: DoTester;
      end;
    except
      on E: Exception do
        begin
          FOk := false;
          FSummary := UTF8Decode('操作中断：') + UTF8Decode(E.ClassName + ': ') + E.Message;
          Push(UTF8Decode('✖ 异常：') + UTF8Decode(E.ClassName + ': ') + E.Message);
        end;
    end;
  finally
    FLock.Enter;
    try
      FDone := true;
    finally
      FLock.Leave;
    end;
  end;
end;

end.