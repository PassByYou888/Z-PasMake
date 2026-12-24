unit PM.UI.Session;

{ ============================================================================
  Z-PasMake 中文工作台 - 会话数据模型与脚本生成。

  这里不碰任何界面控件，只负责三件事：
    * 保存“已添加的工程目录”及每个目录的生成参数（TPMDirEntry）；
    * 把这些目录翻译成一份标准 .pms 脚本（GeneratePmsScript）；
    * 把配置存盘 / 从盘读回（SaveSessionFile / LoadSessionFile）。

  脚本生成只用 pmmake 公开的脚本语法：每个目录一个 discover 块，属性全部
  显式写出，不依赖 defaults 继承，因此逐个编辑目录不会互相影响。
  ============================================================================ }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

interface

uses
  SysUtils, Classes,
  PM.Common;

type
  { One added source directory plus every option the workbench exposes for it.
    The *Idx fields are indexes into the combo boxes of the main window; they
    are stored as plain integers so this unit never depends on LCL. }
  TPMDirEntry = class
  public
    Dir: TPMStr;           // absolute path of the source root
    KindIdx: integer;      // 0 auto, 1 console, 2 lcl, 3 vcl, 4 fmx
    TargetsIdx: integer;   // 0 both, 1 lpi only (Lazarus), 2 dproj only (Delphi)
    ExistingIdx: integer;  // 0 correct, 1 keep, 2 replace
    Depth: integer;        // discover recursion depth 0..32
    UnitPaths: TStringList; // unit search paths, text relative to this directory
    Output: TPMStr;        // output dir (relative to this directory)
    IntDir: TPMStr;        // intermediate dir (written verbatim into project)
    Modes: TPMStr;         // e.g. 'Debug, Release'
    DefaultMode: TPMStr;   // e.g. 'Release'
    TesterIdx: integer;    // 0 off, 1 on(auto), 2 both, 3 delphi, 4 lazarus
    EmitPathsIdx: integer; // 0 auto, 1 on, 2 off
    Defines: TPMStr;       // conditional defines, comma separated
    Scan: boolean;         // scan sub folders into the unit path
    ScanDepth: integer;    // scan depth 0..32
    constructor Create;
    destructor Destroy; override;
    procedure ResetDefaults;
    procedure Assign(Source: TPMDirEntry);
    function Clone: TPMDirEntry;
    function Summary: TPMStr;
  end;

  { A TList of TPMDirEntry. }
  TPMDirList = class(TList)
  public
    destructor Destroy; override;
    function AddEntry(e: TPMDirEntry): integer;
    function Entry(i: integer): TPMDirEntry;
    function IndexOfDir(const dir: TPMStr): integer;
  end;

function NewDirEntry: TPMDirEntry;

{ The .pms text for every entry in list.  scriptFile is only used to compute
  relative paths; an empty scriptFile means "paths are written absolute". }
function GeneratePmsScript(list: TList; const scriptFile: TPMStr): TPMStr;

{ Plain-text session file (UTF-8, one key=value per line). }
function SaveSessionFile(list: TList; const scriptFile, fn: TPMStr;
  out err: TPMStr): boolean;
function LoadSessionFile(list: TList; const fn: TPMStr;
  out scriptFile: TPMStr; out err: TPMStr): boolean;

{ Human readable label for a directory: the last component, or the raw path
  when the path has no component (a drive root). }
function DirDisplayName(const dir: TPMStr): TPMStr;

implementation

function Q(const v: TPMStr): TPMStr;
begin
  Result := '''' + StringReplace(v, '''', '''''', [rfReplaceAll]) + '''';
end;

{ Splits 'Debug, Release;Fast' into trimmed, non-empty items.  The result is a
  TStringList holding UTF-8 encoded items; decode with UTF8Decode on read. }
procedure SplitList(const s: TPMStr; dst: TStringList);
var
  cur: TPMStr;
  i: integer;
  ch: WideChar;
begin
  dst.Clear;
  cur := '';
  for i := 1 to Length(s) do
    begin
      ch := s[i];
      if (ch = ',') or (ch = ';') or (ch = #9) then
        begin
          cur := Trim(cur);
          if cur <> '' then
            dst.Add(UTF8Encode(cur));
          cur := '';
        end
      else
        cur := cur + ch;
    end;
  cur := Trim(cur);
  if cur <> '' then
    dst.Add(UTF8Encode(cur));
end;

function DirDisplayName(const dir: TPMStr): TPMStr;
var
  d: TPMStr;
begin
  d := PUnify(dir);
  while (Length(d) > 1) and (d[Length(d)] = PathDelim) do
    Delete(d, Length(d), 1);
  Result := ExtractFileName(d);
  { A drive root such as "C:" has no file name part; show the raw path. }
  if Result = '' then
    Result := d;
end;

{ ---- TPMDirEntry ---------------------------------------------------------- }

constructor TPMDirEntry.Create;
begin
  inherited Create;
  UnitPaths := TStringList.Create;
  UnitPaths.CaseSensitive := false;
  UnitPaths.Duplicates := dupIgnore;
  ResetDefaults;
end;

destructor TPMDirEntry.Destroy;
begin
  UnitPaths.Free;
  inherited Destroy;
end;

procedure TPMDirEntry.ResetDefaults;
begin
  Dir := '';
  KindIdx := 0;
  TargetsIdx := 0;
  ExistingIdx := 0;
  Depth := 6;
  UnitPaths.Clear;
  Output := '';
  IntDir := '';
  Modes := 'Debug, Release';
  DefaultMode := 'Release';
  TesterIdx := 0;
  EmitPathsIdx := 0;
  Defines := '';
  Scan := false;
  ScanDepth := 6;
end;

procedure TPMDirEntry.Assign(Source: TPMDirEntry);
begin
  if Source = nil then
    exit;
  Dir := Source.Dir;
  KindIdx := Source.KindIdx;
  TargetsIdx := Source.TargetsIdx;
  ExistingIdx := Source.ExistingIdx;
  Depth := Source.Depth;
  UnitPaths.Assign(Source.UnitPaths);
  Output := Source.Output;
  IntDir := Source.IntDir;
  Modes := Source.Modes;
  DefaultMode := Source.DefaultMode;
  TesterIdx := Source.TesterIdx;
  EmitPathsIdx := Source.EmitPathsIdx;
  Defines := Source.Defines;
  Scan := Source.Scan;
  ScanDepth := Source.ScanDepth;
end;

function TPMDirEntry.Clone: TPMDirEntry;
begin
  Result := TPMDirEntry.Create;
  Result.Assign(Self);
end;

function TPMDirEntry.Summary: TPMStr;
const
  KindNames: array [0 .. 4] of string = ('自动', '控制台', 'LCL', 'VCL', 'FMX');
  TargetNames: array [0 .. 2] of string = ('双端', '仅lpi', '仅dproj');
  ExistingNames: array [0 .. 2] of string = ('修正', '保持', '重写');
  TesterNames: array [0 .. 4] of string = ('', '查语法', '双端查语法', '仅Delphi查语法', '仅Lazarus查语法');
var
  s: TPMStr;
begin
  s := DirDisplayName(Dir) + UTF8Decode(' · ') + UTF8Decode(KindNames[KindIdx]) +
    UTF8Decode(' · ') + UTF8Decode(TargetNames[TargetsIdx]) + UTF8Decode(' · ') +
    UTF8Decode(ExistingNames[ExistingIdx]) + UTF8Decode(' · 深') + IntToStr(Depth) +
    UTF8Decode(' · 路径') + IntToStr(UnitPaths.Count);
  if TesterIdx > 0 then
    s := s + UTF8Decode(' · ') + UTF8Decode(TesterNames[TesterIdx]);
  if Scan then
    s := s + UTF8Decode(' · 扫描');
  Result := s;
end;

{ ---- TPMDirList ----------------------------------------------------------- }

destructor TPMDirList.Destroy;
var
  i: integer;
begin
  for i := 0 to Count - 1 do
    if Items[i] <> nil then
      TPMDirEntry(Items[i]).Free;
  inherited Destroy;
end;

function TPMDirList.AddEntry(e: TPMDirEntry): integer;
begin
  Result := Add(e);
end;

function TPMDirList.Entry(i: integer): TPMDirEntry;
begin
  if (i < 0) or (i >= Count) then
    Result := nil
  else
    Result := TPMDirEntry(Items[i]);
end;

function TPMDirList.IndexOfDir(const dir: TPMStr): integer;
var
  i: integer;
begin
  Result := -1;
  for i := 0 to Count - 1 do
    if PSameDir(TPMDirEntry(Items[i]).Dir, dir) then
      exit(i);
end;

function NewDirEntry: TPMDirEntry;
begin
  Result := TPMDirEntry.Create;
end;

{ ---- script generation ---------------------------------------------------- }

function KindName(i: integer): TPMStr;
begin
  case i of
    1: Result := 'console';
    2: Result := 'lcl';
    3: Result := 'vcl';
    4: Result := 'fmx';
  else
    Result := 'auto';
  end;
end;

function TargetsName(i: integer): TPMStr;
begin
  case i of
    1: Result := 'lpi';
    2: Result := 'dproj';
  else
    Result := 'both';
  end;
end;

function ExistingName(i: integer): TPMStr;
begin
  case i of
    1: Result := 'keep';
    2: Result := 'replace';
  else
    Result := 'correct';
  end;
end;

function TesterName(i: integer): TPMStr;
begin
  case i of
    1: Result := 'on';
    2: Result := 'both';
    3: Result := 'delphi';
    4: Result := 'lazarus';
  else
    Result := 'off';
  end;
end;

function EmitPathsName(i: integer): TPMStr;
begin
  case i of
    1: Result := 'on';
    2: Result := 'off';
  else
    Result := 'auto';
  end;
end;

{ The workbench shows unitpath / output relative to the entry's own directory
  (that is how people think about their projects).  pmmake resolves both
  relative to the script file, so convert here.  An absolute path typed by the
  user, or a directory on another volume, stays absolute. }
function EntryPathForScript(const entryDir, userPath, scriptDir: TPMStr): TPMStr;
var
  absPath, rel: TPMStr;
begin
  if Trim(userPath) = '' then
    begin
      Result := '';
      exit;
    end;
  if PIsAbs(userPath) then
    begin
      Result := PUnify(userPath);
      exit;
    end;
  absPath := PCombine(entryDir, userPath);
  if scriptDir = '' then
    begin
      Result := absPath;
      exit;
    end;
  rel := PRelativeDir(scriptDir, absPath);
  if rel = '' then
    Result := absPath
  else
    Result := rel;
end;
function GeneratePmsScript(list: TList; const scriptFile: TPMStr): TPMStr;
var
  s: TPMStr;
  i, j: integer;
  e: TPMDirEntry;
  scriptDir, rel: TPMStr;
  tmp: TStringList;
  first: boolean;

  function U8(const v: string): TPMStr;
  begin
    Result := UTF8Decode(v);
  end;

  procedure AddLine(const line: TPMStr);
  begin
    s := s + line + #13#10;
  end;

  procedure AddAttr(const key, value: TPMStr);
  begin
    AddLine(U8('  ') + key + U8(' = ') + value + U8(';'));
  end;

begin
  s := '';
  scriptDir := '';
  if Trim(scriptFile) <> '' then
    scriptDir := PParentDir(PUnify(scriptFile));

  AddLine(U8('// ==========================================================================='));
  AddLine(U8('// Z-PasMake 中文工作台（pmmake_gui）生成的工程脚本'));
  AddLine(U8('//'));
  AddLine(U8('// 常用命令（把 pmmake.exe 换成你机器上的实际路径）：'));
  AddLine(U8('//   pmmake.exe "<本文件>"                         生成 .lpi / .dproj'));
  AddLine(U8('//   pmmake.exe "<本文件>" --dry-run               只预览，不写任何文件'));
  AddLine(U8('//   pmmake.exe "<本文件>" --build --mode=Release  生成后立即编译'));
  AddLine(U8('//   pmmake.exe --tester=<源码目录> --target=both  只做语法检查（不运行）'));
  AddLine(U8('//'));
  AddLine(U8('// 每个 discover 块对应工作台里添加的一个目录；所有属性都显式写出，'));
  AddLine(U8('// 互不继承，改一个目录不会影响另一个目录。'));
  AddLine(U8('// ==========================================================================='));
  AddLine(U8(''));

  if (list = nil) or (list.Count = 0) then
    begin
      AddLine(U8('// 尚未添加工程目录。请回到“① 目录与参数”页，点击“＋ 添加目录…”。'));
      AddLine(U8(''));
      Result := s;
      exit;
    end;

  tmp := TStringList.Create;
  try
    for i := 0 to list.Count - 1 do
      begin
        e := TPMDirEntry(list[i]);
        if Trim(e.Dir) = '' then
          continue;

        AddLine(U8('// ---------- 目录 ') + IntToStr(i + 1) + U8('：') + e.Dir + U8(' ----------'));
        if scriptDir = '' then
          begin
            rel := PUnify(e.Dir);
            AddLine(U8('// 注意：脚本还没有保存位置，此处暂写绝对路径；保存脚本后会改为相对路径。'));
          end
        else
          begin
            { unitpath / output are resolved relative to the script file by
              pmmake, so every entry-relative path is re-based here. }
            rel := PRelativeDir(scriptDir, e.Dir);
            if rel = '' then
              AddLine(U8('// 注意：该目录与脚本不在同一个盘符，无法写相对路径，已使用绝对路径。'));
          end;
        AddLine(U8('discover ') + Q(rel) + U8(' begin'));
        AddAttr(U8('depth'), U8(IntToStr(e.Depth)));
        AddAttr(U8('kinds'), TargetsName(e.TargetsIdx));
        AddAttr(U8('missing'), 'generate');
        AddAttr(U8('existing'), ExistingName(e.ExistingIdx));
        AddAttr(U8('kind'), KindName(e.KindIdx));

        if e.UnitPaths.Count > 0 then
          begin
            first := true;
            for j := 0 to e.UnitPaths.Count - 1 do
              if Trim(UTF8Decode(e.UnitPaths[j])) <> '' then
                begin
                  if first then
                    s := s + U8('  unitpath    = ') + Q(EntryPathForScript(e.Dir, UTF8Decode(e.UnitPaths[j]), scriptDir))
                  else
                    s := s + U8(', ') + Q(EntryPathForScript(e.Dir, UTF8Decode(e.UnitPaths[j]), scriptDir));
                  first := false;
                end;
            if not first then
              s := s + ';' + #13#10;
          end;

        if Trim(e.Output) <> '' then
          AddAttr(U8('output'), Q(EntryPathForScript(e.Dir, Trim(e.Output), scriptDir)));
        if Trim(e.IntDir) <> '' then
          AddAttr(U8('intdir'), Q(Trim(e.IntDir)));

        SplitList(e.Modes, tmp);
        if tmp.Count > 0 then
          begin
            s := s + U8('  modes       = ');
            for j := 0 to tmp.Count - 1 do
              begin
                if j > 0 then
                  s := s + U8(', ');
                s := s + Q(UTF8Decode(tmp[j]));
              end;
            s := s + ';' + #13#10;
          end;
        if Trim(e.DefaultMode) <> '' then
          AddAttr(U8('defaultmode'), Q(Trim(e.DefaultMode)));

        if e.TesterIdx > 0 then
          AddAttr(U8('tester'), TesterName(e.TesterIdx));
        if e.EmitPathsIdx <> 0 then
          AddAttr(U8('emitpaths'), EmitPathsName(e.EmitPathsIdx));

        SplitList(e.Defines, tmp);
        if tmp.Count > 0 then
          begin
            s := s + U8('  define      = ');
            for j := 0 to tmp.Count - 1 do
              begin
                if j > 0 then
                  s := s + U8(', ');
                s := s + Q(UTF8Decode(tmp[j]));
              end;
            s := s + ';' + #13#10;
          end;

        if e.Scan then
          begin
            AddAttr(U8('scan'), 'on');
            AddAttr(U8('scandepth'), U8(IntToStr(e.ScanDepth)));
          end;

        AddLine(U8('end'));
        AddLine(U8(''));
      end;
  finally
    tmp.Free;
  end;

  Result := s;
end;

{ ---- session file --------------------------------------------------------- }

const
  SessionHeader = '# Z-PasMake workbench session v1';

function SaveSessionFile(list: TList; const scriptFile, fn: TPMStr;
  out err: TPMStr): boolean;
var
  s: string;
  i, j: integer;
  e: TPMDirEntry;

  procedure Add(const line: TPMStr);
  begin
    s := s + UTF8Encode(line) + #13#10;
  end;

begin
  err := '';
  Result := false;
  if (list = nil) then
    exit;
  s := '';
  Add(SessionHeader);
  Add('script=' + scriptFile);
  Add('count=' + IntToStr(list.Count));
  for i := 0 to list.Count - 1 do
    begin
      e := TPMDirEntry(list[i]);
      Add('[entry]');
      Add('dir=' + e.Dir);
      Add('kind=' + IntToStr(e.KindIdx));
      Add('targets=' + IntToStr(e.TargetsIdx));
      Add('existing=' + IntToStr(e.ExistingIdx));
      Add('depth=' + IntToStr(e.Depth));
      for j := 0 to e.UnitPaths.Count - 1 do
        Add('unitpath=' + UTF8Decode(e.UnitPaths[j]));
      Add('output=' + e.Output);
      Add('intdir=' + e.IntDir);
      Add('modes=' + e.Modes);
      Add('defaultmode=' + e.DefaultMode);
      Add('tester=' + IntToStr(e.TesterIdx));
      Add('emitpaths=' + IntToStr(e.EmitPathsIdx));
      Add('defines=' + e.Defines);
      Add('scan=' + IntToStr(Ord(e.Scan)));
      Add('scandepth=' + IntToStr(e.ScanDepth));
      Add('[/entry]');
    end;
  if not WriteTextFile(fn, UTF8Decode(s)) then
    begin
      err := '无法写入文件：' + fn;
      exit;
    end;
  Result := true;
end;

function LoadSessionFile(list: TList; const fn: TPMStr;
  out scriptFile: TPMStr; out err: TPMStr): boolean;
var
  text: TPMStr;
  lines: TStringList;
  i, p: integer;
  line, key, val: TPMStr;
  cur: TPMDirEntry;
  inEntry: boolean;

  function ParseInt(const v: TPMStr; def: integer): integer;
  begin
    Result := StrToIntDef(Trim(v), def);
  end;

begin
  err := '';
  scriptFile := '';
  Result := false;
  if not FileExists(fn) then
    begin
      err := '找不到配置文件：' + fn;
      exit;
    end;
  text := ReadTextFile(fn);
  lines := TStringList.Create;
  cur := nil;
  inEntry := false;
  try
    lines.Text := UTF8Encode(text);
    for i := 0 to lines.Count - 1 do
      begin
        line := Trim(UTF8Decode(lines[i]));
        if (line = '') or ((Length(line) > 0) and (line[1] = '#')) then
          continue;
        if line = '[entry]' then
          begin
            cur := TPMDirEntry.Create;
            inEntry := true;
          end
        else if line = '[/entry]' then
          begin
            if (cur <> nil) and (Trim(cur.Dir) <> '') then
              TPMDirList(list).AddEntry(cur)
            else
              cur.Free;
            cur := nil;
            inEntry := false;
          end
        else
          begin
            p := Pos('=', line);
            if p <= 0 then
              continue;
            key := LowerCase(Trim(Copy(line, 1, p - 1)));
            val := Trim(Copy(line, p + 1, MaxInt));
            if inEntry and (cur <> nil) then
              begin
                if key = 'dir' then cur.Dir := PUnify(val)
                else if key = 'kind' then cur.KindIdx := ParseInt(val, 0)
                else if key = 'targets' then cur.TargetsIdx := ParseInt(val, 0)
                else if key = 'existing' then cur.ExistingIdx := ParseInt(val, 0)
                else if key = 'depth' then cur.Depth := ParseInt(val, 6)
                else if key = 'unitpath' then
                  begin
                    if val <> '' then cur.UnitPaths.Add(UTF8Encode(val));
                  end
                else if key = 'output' then cur.Output := val
                else if key = 'intdir' then cur.IntDir := val
                else if key = 'modes' then cur.Modes := val
                else if key = 'defaultmode' then cur.DefaultMode := val
                else if key = 'tester' then cur.TesterIdx := ParseInt(val, 0)
                else if key = 'emitpaths' then cur.EmitPathsIdx := ParseInt(val, 0)
                else if key = 'defines' then cur.Defines := val
                else if key = 'scan' then cur.Scan := ParseInt(val, 0) <> 0
                else if key = 'scandepth' then cur.ScanDepth := ParseInt(val, 6);
              end
            else
              begin
                if key = 'script' then
                  scriptFile := val;
              end;
          end;
      end;
    if cur <> nil then
      cur.Free;
  finally
    lines.Free;
  end;
  Result := true;
end;

end.