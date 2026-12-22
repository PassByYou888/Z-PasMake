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
unit PM.Model;

{ ============================================================================
  pascal_make_tool - script data model.

  A script produces a list of TPMProject instances.  Everything a generator
  needs is stored *already resolved to an absolute path* plus the raw text the
  script used.  Resolution happens once, in the parser, so that the writers
  never have to guess what a relative path was relative to.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common;

type
  { This drives both generators:
      ppkConsole - no GUI, FrameworkType None / no LCL package
      ppkVCL     - Delphi VCL form application
      ppkFMX     - Delphi FireMonkey application
      ppkLCL     - Lazarus LCL application (the only GUI kind FPC can build) }
  TPMProjectKind = (ppkConsole, ppkVCL, ppkFMX, ppkLCL);

  TPMOutTarget = (potDelphi, potLazarus);
  TPMTargets = set of TPMOutTarget;

  { peAuto: Delphi omits unit paths (the author builds with a global library
    path), Lazarus always writes them because lazbuild cannot build without
    them.  peOn / peOff force one behaviour. }
  TPMPathEmit = (peAuto, peOn, peOff);

  { A project that came from a 'discover' block may find its project file already on
    disk.  The script then decides what happens to that file: it is corrected in
    place (paths and build options follow the script, everything else is kept),
    left alone, or replaced by a freshly generated one. }
  TPMAdoptExisting = (aexCorrect, aexKeep, aexReplace);

  { Compile-only tester generation.  ptmAuto follows the project's own targets
    (so 'tester = on' means one tester per compiler that already builds the
    project); ptmBoth forces both Delphi and Lazarus testers, which is also what
    ptmAuto means for a unit-only project that has no main program yet. }
  TPMTesterMode = (ptmOff, ptmAuto, ptmDelphi, ptmLazarus, ptmBoth);

  TPMPlatform = (pfWin32, pfWin64);
  TPMPlatforms = set of TPMPlatform;

  TPMProject = class(TCore_Object)
  private
    FName: TPMStr;
    FKind: TPMProjectKind;
    FDelphiSource: TPMStr;   // absolute path of the .dpr, '' when not requested
    FLazarusSource: TPMStr;  // absolute path of the .lpr, '' when not requested
    FUnits: TStringList;
    FUnitPaths: TStringList;
    FDefines: TStringList;
    { Extra Lazarus packages (LazOpenGLContext, LazUtils, ...).  The LCL package
      itself is added automatically for kind=lcl; this list is for the rest. }
    FRequires: TStringList;
    FOutputDir: TPMStr;
    FIntDir: TPMStr;
    FIcon: TPMStr;
    FPlatforms: TPMPlatforms;
    FOptimize: integer;
    FDebugInfo: integer;
    FEmitPaths: TPMPathEmit;
    FScan: boolean;
    FScanDepth: integer;
    FScanSkip: TStringList;
    FScanDir: TPMStr;
    FModes: TStringList;
    FDefaultMode: TPMStr;
    FDpi: TPMStr;
    FPackages: integer;
    FGraphicApp: integer;
    FScriptFile: TPMStr;
    FLineNo: integer;
    FKindAuto: boolean;
    FTesters: TPMTesterMode;
    FTesterDir: TPMStr;
    FTesterName: TPMStr;
    FAdopt: boolean;
    FAdoptGenerate: boolean;
    FAdoptExisting: TPMAdoptExisting;
    FAdoptDepth: integer;
    FAdoptKinds: TPMTargets;
    function GetUnit(i: integer): TPMStr;
    function GetUnitCount: integer;
    function GetUnitPath(i: integer): TPMStr;
    function GetUnitPathCount: integer;
    function GetDefine(i: integer): TPMStr;
    function GetDefineCount: integer;
    function GetRequire(i: integer): TPMStr;
    function GetRequireCount: integer;
    function GetMode(i: integer): TPMStr;
    function GetModeCount: integer;
    procedure SetKind(const v: TPMProjectKind);
  public
    constructor Create;
    destructor Destroy; override;

    { Deep copy used to implement "defaults" inheritance per project block. }
    procedure AssignFrom(const src: TPMProject);

    function Targets: TPMTargets;
    function TesterTargets: TPMTargets;
    function SourceOf(t: TPMOutTarget): TPMStr;
    function ProjectDirOf(t: TPMOutTarget): TPMStr;
    function TesterDirFor(t: TPMOutTarget): TPMStr;
    function TesterSourceFor(t: TPMOutTarget): TPMStr;
    function TesterProjectFor(t: TPMOutTarget): TPMStr;
    function NeedsLCL: boolean;
    function AddUnitFile(const absFile: TPMStr): boolean;
    { Appends a unit search directory unless the same directory (compared with
      PSameDir, trailing separators ignored) is already present.  TStringList's
      dupIgnore only takes effect when Sorted is set, so the check is explicit;
      without it "src" and an auto-detected zlib path that resolve to the same
      folder produced "..\src;..\src" in every generated project file. }
    function AddUnitPath(const dir: TPMStr): boolean;

    property Name: TPMStr read FName write FName;
    property Kind: TPMProjectKind read FKind write SetKind;
    property DelphiSource: TPMStr read FDelphiSource write FDelphiSource;
    property LazarusSource: TPMStr read FLazarusSource write FLazarusSource;
    property OutputDir: TPMStr read FOutputDir write FOutputDir;
    property IntDir: TPMStr read FIntDir write FIntDir;
    property IconFile: TPMStr read FIcon write FIcon;
    property Platforms: TPMPlatforms read FPlatforms write FPlatforms;
    { -1 means "not declared in the script"; 0..3 is a real level. }
    property Optimize: integer read FOptimize write FOptimize;
    property DebugInfo: integer read FDebugInfo write FDebugInfo;
    property EmitPaths: TPMPathEmit read FEmitPaths write FEmitPaths;
    property Scan: boolean read FScan write FScan;
    { How deep the recursive scan goes below the scan root; 0 disables the
      recursion and keeps only the files beside the main source. }
    property ScanDepth: integer read FScanDepth write FScanDepth;
    { Where the scan starts.  Empty means "the directory of the main source",
      which is what almost every project wants. }
    property ScanDir: TPMStr read FScanDir write FScanDir;
    { Build configurations, in the order they are written to the project file.
      Defaults to debug,release; names are free text but the two conventional
      ones get the matching optimization / debug-info overrides. }
    property DefaultMode: TPMStr read FDefaultMode write FDefaultMode;
    property ModeCount: integer read GetModeCount;
    property Modes[i: integer]: TPMStr read GetMode;
    property Dpi: TPMStr read FDpi write FDpi;
    property Packages: integer read FPackages write FPackages;
    property GraphicApp: integer read FGraphicApp write FGraphicApp;
    { True when the script said kind = auto: the parser then decides between
      console / lcl / vcl / fmx from the form file that sits beside the source.
      A discovered project is the case this exists for - the script cannot name
      the kind of a file it has never seen. }
    property KindAuto: boolean read FKindAuto write FKindAuto;
    property Testers: TPMTesterMode read FTesters write FTesters;
    { Empty means "beside the main source", or the script directory for a
      unit-only project.  Always stored as an absolute directory when set. }
    property TesterDir: TPMStr read FTesterDir write FTesterDir;
    { Base name of the generated tester source files; defaults to 'tester'. }
    property TesterName: TPMStr read FTesterName write FTesterName;
    { Adopt fields: only a 'discover' block fills them in.  Adopt=True means the
      project file may already exist and the engine must look before it writes. }
    property Adopt: boolean read FAdopt write FAdopt;
    { False = a missing project file is reported and skipped, True = it is generated. }
    property AdoptGenerate: boolean read FAdoptGenerate write FAdoptGenerate;
    property AdoptExisting: TPMAdoptExisting read FAdoptExisting write FAdoptExisting;
    { How deep the search below the discover root goes; 0 keeps the search to
      that one directory. }
    property AdoptDepth: integer read FAdoptDepth write FAdoptDepth;
    { Which project files the search is allowed to produce. }
    property AdoptKinds: TPMTargets read FAdoptKinds write FAdoptKinds;
    property ScriptFile: TPMStr read FScriptFile write FScriptFile;
    property LineNo: integer read FLineNo write FLineNo;
    property UnitCount: integer read GetUnitCount;
    property Units[i: integer]: TPMStr read GetUnit;
    property UnitPathCount: integer read GetUnitPathCount;
    property UnitPaths[i: integer]: TPMStr read GetUnitPath;
    property DefineCount: integer read GetDefineCount;
    property Defines[i: integer]: TPMStr read GetDefine;
    property RequireCount: integer read GetRequireCount;
    property Requires[i: integer]: TPMStr read GetRequire;
    function UnitList: TStringList;
    function UnitPathList: TStringList;
    function DefineList: TStringList;
    function RequireList: TStringList;
    function ModeList: TStringList;
    function SkipList: TStringList;
    function IsDefaultMode(const modeName: TPMStr): boolean;
  end;

  TPMScript = class(TCore_Object)
  private
    FProjects: TCore_ObjectList;
    FFileName: TPMStr;
    function GetProject(i: integer): TPMProject;
    function GetCount: integer;
  public
    constructor Create;
    destructor Destroy; override;
    function Add: TPMProject;
    property FileName: TPMStr read FFileName write FFileName;
    property Count: integer read GetCount;
    property Projects[i: integer]: TPMProject read GetProject; default;
  end;

const
  { Human readable names, also used as keywords inside the script. }
  ProjectKindNames: array [TPMProjectKind] of string =
    ('console', 'vcl', 'fmx', 'lcl');

function ProjectKindOf(const s: TPMStr; var ok: boolean): TPMProjectKind;
function PlatformName(p: TPMPlatform): string;
function PlatformOfName(const s: TPMStr; var ok: boolean): TPMPlatform;

implementation

function ProjectKindOf(const s: TPMStr; var ok: boolean): TPMProjectKind;
var
  t: TPMStr;
  k: TPMProjectKind;
begin
  ok := true;
  t := LowerCase(Trim(s));
  for k := Low(TPMProjectKind) to High(TPMProjectKind) do
    if t = ProjectKindNames[k] then
      exit(k);
  ok := false;
  Result := ppkConsole;
end;

function PlatformName(p: TPMPlatform): string;
begin
  if p = pfWin32 then
    Result := 'Win32'
  else
    Result := 'Win64';
end;

function PlatformOfName(const s: TPMStr; var ok: boolean): TPMPlatform;
var
  t: TPMStr;
begin
  ok := true;
  t := LowerCase(Trim(s));
  if (t = 'win32') or (t = 'x86') or (t = '32') then
    exit(pfWin32);
  if (t = 'win64') or (t = 'x64') or (t = '64') then
    exit(pfWin64);
  ok := false;
  Result := pfWin64;
end;

{ TPMProject }

constructor TPMProject.Create;
begin
  inherited Create;
  FName := '';
  FKind := ppkConsole;
  FDelphiSource := '';
  FLazarusSource := '';
  FUnits := TStringList.Create;
  FUnits.CaseSensitive := false;
  FUnits.Duplicates := dupIgnore;
  FUnitPaths := TStringList.Create;
  FUnitPaths.CaseSensitive := false;
  FUnitPaths.Duplicates := dupIgnore;
  FDefines := TStringList.Create;
  FDefines.CaseSensitive := false;
  FDefines.Duplicates := dupIgnore;
  FRequires := TStringList.Create;
  FRequires.CaseSensitive := false;
  FRequires.Duplicates := dupIgnore;
  FOutputDir := '';
  FIntDir := '';
  FIcon := '';
  FPlatforms := [pfWin32, pfWin64];
  FOptimize := -1;
  FDebugInfo := -1;
  FEmitPaths := peAuto;
  FScan := false;
  FScanDepth := 6;
  FScanSkip := TStringList.Create;
  FScanSkip.CaseSensitive := false;
  FScanSkip.Duplicates := dupIgnore;
  FScanDir := '';
  FModes := TStringList.Create;
  FModes.CaseSensitive := false;
  FModes.Duplicates := dupIgnore;
  FModes.Add('Debug');
  FModes.Add('Release');
  FDefaultMode := 'Debug';
  FDpi := '';
  FPackages := -1;
  FGraphicApp := -1;
  FScriptFile := '';
  FLineNo := 0;
  FKindAuto := false;
  FTesters := ptmOff;
  FTesterDir := '';
  FTesterName := 'tester';
  FAdopt := false;
  FAdoptGenerate := true;
  FAdoptExisting := aexCorrect;
  FAdoptDepth := 4;
  FAdoptKinds := [potDelphi, potLazarus];
end;

destructor TPMProject.Destroy;
begin
  DisposeObject(FUnits);
  DisposeObject(FUnitPaths);
  DisposeObject(FDefines);
  DisposeObject(FRequires);
  DisposeObject(FScanSkip);
  DisposeObject(FModes);
  inherited Destroy;
end;

procedure TPMProject.AssignFrom(const src: TPMProject);
begin
  FKind := src.FKind;
  FUnits.Assign(src.FUnits);
  FUnitPaths.Assign(src.FUnitPaths);
  FDefines.Assign(src.FDefines);
  FRequires.Assign(src.FRequires);
  FOutputDir := src.FOutputDir;
  FIntDir := src.FIntDir;
  FIcon := src.FIcon;
  FPlatforms := src.FPlatforms;
  FOptimize := src.FOptimize;
  FDebugInfo := src.FDebugInfo;
  FEmitPaths := src.FEmitPaths;
  FScan := src.FScan;
  FScanDepth := src.FScanDepth;
  FScanSkip.Assign(src.FScanSkip);
  FScanDir := src.FScanDir;
  FModes.Assign(src.FModes);
  FDefaultMode := src.FDefaultMode;
  FDpi := src.FDpi;
  FPackages := src.FPackages;
  FGraphicApp := src.FGraphicApp;
  FKindAuto := src.FKindAuto;
  FTesters := src.FTesters;
  FTesterDir := src.FTesterDir;
  FTesterName := src.FTesterName;
  FAdopt := src.FAdopt;
  FAdoptGenerate := src.FAdoptGenerate;
  FAdoptExisting := src.FAdoptExisting;
  FAdoptDepth := src.FAdoptDepth;
  FAdoptKinds := src.FAdoptKinds;
end;

function TPMProject.Targets: TPMTargets;
begin
  Result := [];
  if FDelphiSource <> '' then
    include(Result, potDelphi);
  if FLazarusSource <> '' then
    include(Result, potLazarus);
end;

function TPMProject.TesterTargets: TPMTargets;
begin
  Result := [];
  case FTesters of
    ptmOff: exit;
    ptmDelphi: Result := [potDelphi];
    ptmLazarus: Result := [potLazarus];
    ptmBoth: Result := [potDelphi, potLazarus];
    ptmAuto:
      begin
        Result := Targets;
        if Result = [] then
          Result := [potDelphi, potLazarus];
      end;
  end;
end;

function TPMProject.TesterDirFor(t: TPMOutTarget): TPMStr;
begin
  if FTesterDir <> '' then
    Result := FTesterDir
  else if SourceOf(t) <> '' then
    Result := PParentDir(SourceOf(t))
  else if FScriptFile <> '' then
    Result := FScriptFile
  else
    Result := PAbsolute('.');
  if (Result <> '') and (Result[Length(Result)] <> PSep) then
    Result := Result + PSep;
end;

function TPMProject.TesterSourceFor(t: TPMOutTarget): TPMStr;
var
  n: TPMStr;
begin
  n := Trim(FTesterName);
  if n = '' then
    n := 'tester';
  if t = potDelphi then
    Result := PCombine(TesterDirFor(t), n + '.dpr')
  else
    Result := PCombine(TesterDirFor(t), n + '.lpr');
end;

function TPMProject.TesterProjectFor(t: TPMOutTarget): TPMStr;
begin
  if t = potDelphi then
    Result := PSwapExt(TesterSourceFor(t), '.dproj')
  else
    Result := PSwapExt(TesterSourceFor(t), '.lpi');
end;

function TPMProject.SourceOf(t: TPMOutTarget): TPMStr;
begin
  if t = potDelphi then
    Result := FDelphiSource
  else
    Result := FLazarusSource;
end;

function TPMProject.ProjectDirOf(t: TPMOutTarget): TPMStr;
var
  s: TPMStr;
begin
  s := SourceOf(t);
  { The project file always lives next to its main source, which is what the
    task requires: .dproj beside .dpr, .lpi beside .lpr. }
  Result := PParentDir(s);
  { Keep the trailing separator, using the platform separator so the POSIX
    build does not glue "\" onto a '/'-terminated directory. }
  if (Result <> '') and (Result[Length(Result)] <> PSep) then
    Result := Result + PSep;
end;

function TPMProject.NeedsLCL: boolean;
begin
  Result := FKind = ppkLCL;
end;

function TPMProject.AddUnitFile(const absFile: TPMStr): boolean;
var
  p: TPMStr;
  i: integer;
begin
  Result := false;
  if Trim(absFile) = '' then
    exit;
  p := PUnify(absFile);
  { TStringList.Duplicates is ignored unless Sorted is set, so guard against a
    repeated entry here; a duplicate is not an error, it is simply skipped. }
  for i := 0 to FUnits.Count - 1 do
    if SameText(FUnits[i], p) then
      exit(true);
  FUnits.Add(p);
  Result := true;
end;

function TPMProject.AddUnitPath(const dir: TPMStr): boolean;
var
  p: TPMStr;
  i: integer;
begin
  Result := false;
  p := PUnify(dir);
  if p = '' then
    exit;
  for i := 0 to FUnitPaths.Count - 1 do
    if PSameDir(FUnitPaths[i], p) then
      exit(true);
  FUnitPaths.Add(p);
  Result := true;
end;

function TPMProject.GetUnit(i: integer): TPMStr;
begin
  Result := FUnits[i];
end;

function TPMProject.GetUnitCount: integer;
begin
  Result := FUnits.Count;
end;

function TPMProject.GetUnitPath(i: integer): TPMStr;
begin
  Result := FUnitPaths[i];
end;

function TPMProject.GetUnitPathCount: integer;
begin
  Result := FUnitPaths.Count;
end;

function TPMProject.GetDefine(i: integer): TPMStr;
begin
  Result := FDefines[i];
end;

function TPMProject.GetDefineCount: integer;
begin
  Result := FDefines.Count;
end;

function TPMProject.UnitList: TStringList;
begin
  Result := FUnits;
end;

function TPMProject.UnitPathList: TStringList;
begin
  Result := FUnitPaths;
end;

function TPMProject.DefineList: TStringList;
begin
  Result := FDefines;
end;

function TPMProject.GetRequire(i: integer): TPMStr;
begin
  Result := FRequires[i];
end;

function TPMProject.GetRequireCount: integer;
begin
  Result := FRequires.Count;
end;

function TPMProject.RequireList: TStringList;
begin
  Result := FRequires;
end;

function TPMProject.GetMode(i: integer): TPMStr;
begin
  Result := FModes[i];
end;

function TPMProject.GetModeCount: integer;
begin
  Result := FModes.Count;
end;

function TPMProject.ModeList: TStringList;
begin
  Result := FModes;
end;

function TPMProject.SkipList: TStringList;
begin
  Result := FScanSkip;
end;

function TPMProject.IsDefaultMode(const modeName: TPMStr): boolean;
begin
  Result := SameText(modeName, FDefaultMode);
end;

procedure TPMProject.SetKind(const v: TPMProjectKind);
begin
  FKind := v;
end;

{ TPMScript }

constructor TPMScript.Create;
begin
  inherited Create;
  FProjects := TCore_ObjectList.Create(true);
  FFileName := '';
end;

destructor TPMScript.Destroy;
begin
  DisposeObject(FProjects);
  inherited Destroy;
end;

function TPMScript.Add: TPMProject;
begin
  Result := TPMProject.Create;
  FProjects.Add(Result);
end;

function TPMScript.GetProject(i: integer): TPMProject;
begin
  Result := TPMProject(FProjects[i]);
end;

function TPMScript.GetCount: integer;
begin
  Result := FProjects.Count;
end;

end.
