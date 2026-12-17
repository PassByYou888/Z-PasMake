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
unit PM.Gen.DProj;

{ ============================================================================
  pascal_make_tool - Delphi .dproj writer.

  The emitter produces only the groups that actually take part in a Win32 /
  Win64 build.  Facts that were measured on this machine and that drive the
  layout below:

    * <DCC_Namespace> is not optional.  Modern Delphi ships RTL units as
      'System.SysUtils.dcu', so without the namespace list a command line build
      fails with "Unit 'SysUtils' not found" even though the library path is
      correct.
    * Every *SearchPath style value must end with $(DCC_UnitSearchPath) (or the
      matching property), otherwise the value inherited from the IDE is
      replaced instead of extended.
    * <Icon_MainIcon> pointing at a missing file is a hard build error, so the
      node is only written when the script names an icon that exists.
    * No absolute path is ever written: a path that cannot be expressed
      relative to the .dproj directory is dropped with a warning.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.XmlText;

type
  TPMDProjWriter = class(TCore_Object)
  private
    FLog: TPMLogger;
    FLines: TPMLines;
    FProjDir: TPMStr;
    FProject: TPMProject;
    FDroppedPaths: integer;
    function RelPath(const absPath: TPMStr; out rel: TPMStr): boolean;
    function FrameworkTypeText: string;
    function AppTypeText: string;
    function DpiText(const v: TPMStr): string;
    procedure WriteHeader;
    procedure WriteConfigGroups;
    procedure WriteBaseGroup;
    procedure WriteDebugGroup;
    procedure WriteReleaseGroup;
    procedure WriteItems;
    procedure WriteConfigItems;
    procedure WriteFormRef(const unitFile: TPMStr);
    function UnitSearchPathValue: TPMStr;
    function UsePackageValue: TPMStr;
    function NamespaceValue: TPMStr;
  public
    constructor Create;
    destructor Destroy; override;
    { Writes <source dir>\<name>.dproj.  Returns false when the file could not
      be written; every problem is reported through the logger. }
    function Write(p: TPMProject; const outFile: TPMStr): boolean;
    { Same contract as the .lpi writer: the text Write would produce, with
      no file touched, so a correction can reuse the generator's values. }
    function TextOf(p: TPMProject): TPMStr;
    property Log: TPMLogger read FLog write FLog;
    property DroppedPaths: integer read FDroppedPaths;
  end;

implementation

constructor TPMDProjWriter.Create;
begin
  inherited Create;
  FLog := nil;
  FLines := TPMLines.Create;
  FProjDir := '';
  FProject := nil;
  FDroppedPaths := 0;
end;

destructor TPMDProjWriter.Destroy;
begin
  DisposeObject(FLines);
  inherited Destroy;
end;

function TPMDProjWriter.RelPath(const absPath: TPMStr; out rel: TPMStr): boolean;
begin
  rel := PRelative(FProjDir, absPath);
  { A .dproj is consumed by MSBuild on Windows only, so the separator must be
    a backslash even when the file is generated on Linux - the script files are
    shared between machines and a project has to survive the trip. }
  if PSep <> WinSep then
    rel := StringReplace(rel, PSep, WinSep, [rfReplaceAll]);
  Result := rel <> '';
  if not Result then
    begin
      inc(FDroppedPaths);
      if FLog <> nil then
        FLog.Warn('path dropped (different volume, no relative form): ' + absPath);
    end;
end;

function TPMDProjWriter.FrameworkTypeText: string;
begin
  case FProject.Kind of
    ppkVCL: Result := 'VCL';
    ppkFMX: Result := 'FMX';
  else
    Result := 'None';
  end;
end;

function TPMDProjWriter.AppTypeText: string;
begin
  if FProject.GraphicApp = 1 then
    Result := 'Application'
  else
    Result := 'Console';
end;

function TPMDProjWriter.DpiText(const v: TPMStr): string;
begin
  if v = 'unaware' then
    Result := 'Unaware'
  else if (v = 'system') or (v = 'systemaware') then
    Result := 'SystemAware'
  else if v = 'permonitor' then
    Result := 'PerMonitor'
  else if (v = 'permonitorv2') or (v = 'v2') then
    Result := 'PerMonitorV2'
  else if v = 'gdiscaling' then
    Result := 'gdiScaling'
  else
    Result := 'PerMonitorV2';
end;

function TPMDProjWriter.UnitSearchPathValue: TPMStr;
var
  i: integer;
  rel: TPMStr;
  sb: TStringBuilder;
begin
  sb := TStringBuilder.Create;
  try
    for i := 0 to FProject.UnitPathCount - 1 do
      if RelPath(FProject.UnitPaths[i], rel) then
        begin
          sb.Append(rel);
          sb.Append(';');
        end;
    if sb.Length = 0 then
      exit('');
    sb.Append('$(DCC_UnitSearchPath)');
    Result := sb.ToString;
  finally
    DisposeObject(sb);
  end;
end;

function TPMDProjWriter.UsePackageValue: TPMStr;
begin
  { Only the framework and runtime packages are named; any other unit is
    compiled from source, which is what a statically linked build does anyway. }
  case FProject.Kind of
    ppkVCL: Result := 'vcl;rtl;$(DCC_UsePackage)';
    ppkFMX: Result := 'fmx;rtl;$(DCC_UsePackage)';
  else
    Result := 'rtl;$(DCC_UsePackage)';
  end;
end;

function TPMDProjWriter.NamespaceValue: TPMStr;
begin
  { Delphi ships its units with a dotted name (Vcl.Forms.dcu, FMX.Types.dcu),
    and DCC_Namespace is what lets the source write "Vcl.Forms" -- or even
    "Forms"-- and still find them.  The IDE writes the framework scope names for
    the project type, so a console project must not inherit the VCL list: those
    namespaces only resolve when the matching dcu are on the library path. }
  { Winapi is not optional: a library unit that says "uses Windows" only
    resolves when the scope name Winapi is present (Windows is an alias of
    Winapi.Windows).  A real chart demo failed with "Unit 'Windows' not found"
    until it was added, so it belongs to every kind, not just the GUI ones. }
  Result := 'System;System.Win;Xml;Data;Datasnap;Web;Soap;Winapi;';
  case FProject.Kind of
    ppkVCL: Result := Result + 'Vcl;Vcl.Imaging;Vcl.Touch;Vcl.Samples;Vcl.Std;Vcl.Edge;';
    ppkFMX: Result := Result + 'FMX;FMX.Types;FMX.Controls;';
  end;
  Result := Result + '$(DCC_Namespace)';
end;

procedure TPMDProjWriter.WriteHeader;
var
  guid: TPMStr;
  projName: TPMStr;
  targeted: integer;
begin
  { The IDE seeds the GUID from the project name; the file name is added so two
    projects that share a display name in different folders do not collide. }
  guid := MakeProjectGuid(PFileName(FProject.DelphiSource) + '|' + FProject.Name);
  { ProjectName drives the name of the produced .exe in the Delphi targets, so
    it has to be the base name of the .dpr, exactly like the IDE does it. }
  projName := ChangeFileExt(PFileName(FProject.DelphiSource), '');
  targeted := 0;
  if pfWin32 in FProject.Platforms then
    inc(targeted, 1);
  if pfWin64 in FProject.Platforms then
    inc(targeted, 2);

  FLines.Add('<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">');
  FLines.IndentIn;
  FLines.OpenTag('PropertyGroup');
  FLines.Add('<ProjectGuid>' + guid + '</ProjectGuid>');
  FLines.Add('<ProjectVersion>20.4</ProjectVersion>');
  FLines.Add('<FrameworkType>' + FrameworkTypeText + '</FrameworkType>');
  FLines.Add('<Base>True</Base>');
  FLines.Add('<Config Condition="''$(Config)''==''''">Release</Config>');
  if pfWin64 in FProject.Platforms then
    FLines.Add('<Platform Condition="''$(Platform)''==''''">Win64</Platform>')
  else
    FLines.Add('<Platform Condition="''$(Platform)''==''''">Win32</Platform>');
  if targeted <> 0 then
    FLines.Add('<TargetedPlatforms>' + IntToStr(targeted) + '</TargetedPlatforms>');
  FLines.Add('<AppType>' + AppTypeText + '</AppType>');
  FLines.Add('<MainSource>' + XEscape(PFileName(FProject.DelphiSource)) + '</MainSource>');
  FLines.Add('<ProjectName Condition="''$(ProjectName)''==''''">' +
    XEscape(projName) + '</ProjectName>');
  FLines.CloseTag('PropertyGroup');
end;

procedure TPMDProjWriter.WriteConfigGroups;
begin
  FLines.OpenTag('PropertyGroup Condition="''$(Config)''==''Base'' or ''$(Base)''!=''''"');
  FLines.Add('<Base>true</Base>');
  FLines.CloseTag('PropertyGroup');

  if pfWin32 in FProject.Platforms then
    begin
      FLines.OpenTag('PropertyGroup Condition="(''$(Platform)''==''Win32'' and ''$(Base)''==''true'') or ''$(Base_Win32)''!=''''"');
      FLines.Add('<Base_Win32>true</Base_Win32>');
      FLines.Add('<CfgParent>Base</CfgParent>');
      FLines.Add('<Base>true</Base>');
      FLines.CloseTag('PropertyGroup');
    end;

  if pfWin64 in FProject.Platforms then
    begin
      FLines.OpenTag('PropertyGroup Condition="(''$(Platform)''==''Win64'' and ''$(Base)''==''true'') or ''$(Base_Win64)''!=''''"');
      FLines.Add('<Base_Win64>true</Base_Win64>');
      FLines.Add('<CfgParent>Base</CfgParent>');
      FLines.Add('<Base>true</Base>');
      FLines.CloseTag('PropertyGroup');
    end;

  FLines.OpenTag('PropertyGroup Condition="''$(Config)''==''Debug'' or ''$(Cfg_1)''!=''''"');
  FLines.Add('<Cfg_1>true</Cfg_1>');
  FLines.Add('<CfgParent>Base</CfgParent>');
  FLines.Add('<Base>true</Base>');
  FLines.CloseTag('PropertyGroup');

  FLines.OpenTag('PropertyGroup Condition="''$(Config)''==''Release'' or ''$(Cfg_2)''!=''''"');
  FLines.Add('<Cfg_2>true</Cfg_2>');
  FLines.Add('<CfgParent>Base</CfgParent>');
  FLines.Add('<Base>true</Base>');
  FLines.CloseTag('PropertyGroup');
end;

procedure TPMDProjWriter.WriteBaseGroup;
var
  rel, v: TPMStr;
  i: integer;
  defs: TPMStr;
begin
  FLines.OpenTag('PropertyGroup Condition="''$(Base)''!=''''"');

  { Intermediate files: always an isolated directory.  When the script does not
    say anything the .dcu go into dcu\<platform>\<config> beside the project,
    never into a shared directory. }
  if FProject.IntDir = '' then
    v := 'dcu\$(Platform)\$(Config)'
  else if PIsAbs(FProject.IntDir) then
    begin
      if RelPath(FProject.IntDir, rel) then
        v := rel
      else
        v := 'dcu\$(Platform)\$(Config)';
    end
  else
    v := PUnify(FProject.IntDir);
  FLines.Add('<DCC_DcuOutput>' + XEscape(v) + '</DCC_DcuOutput>');

  if FProject.OutputDir <> '' then
    if RelPath(FProject.OutputDir, rel) then
      FLines.Add('<DCC_ExeOutput>' + XEscape(rel) + '</DCC_ExeOutput>');

  { The author builds Delphi projects with a global library path, so unit paths
    are written only when the script asks for them.  "emitpaths=on" is the
    explicit opt-in that writes DCC_UnitSearchPath into the .dproj.  This
    matches TPMPathEmit in PM.Model and the documentation: peAuto was documented
    as "omit for Delphi" but a '!= peOff' test made the default behave like
    peOn. }
  if FProject.EmitPaths = peOn then
    begin
      v := UnitSearchPathValue;
      if v <> '' then
        FLines.Add('<DCC_UnitSearchPath>' + XEscape(v) + '</DCC_UnitSearchPath>');
    end;

  FLines.Add('<DCC_Namespace>' + XEscape(NamespaceValue) + '</DCC_Namespace>');
  FLines.Add('<DCC_E>false</DCC_E>');
  FLines.Add('<DCC_F>false</DCC_F>');
  FLines.Add('<DCC_K>false</DCC_K>');
  FLines.Add('<DCC_N>false</DCC_N>');
  FLines.Add('<DCC_S>false</DCC_S>');

  if FProject.DefineCount > 0 then
    begin
      defs := '';
      for i := 0 to FProject.DefineCount - 1 do
        defs := defs + XEscape(FProject.Defines[i]) + ';';
      FLines.Add('<DCC_Define>' + defs + '$(DCC_Define)</DCC_Define>');
    end;

  if FProject.Dpi <> '' then
    FLines.Add('<AppDPIAwarenessMode>' + DpiText(FProject.Dpi) + '</AppDPIAwarenessMode>');

  if (FProject.IconFile <> '') and SysUtils.FileExists(FProject.IconFile) then
    begin
      if RelPath(FProject.IconFile, rel) then
        FLines.Add('<Icon_MainIcon>' + XEscape(rel) + '</Icon_MainIcon>');
    end
  else if FProject.IconFile <> '' then
    if FLog <> nil then
      FLog.Warn('icon not found, node omitted: ' + FProject.IconFile);

  FLines.CloseTag('PropertyGroup');

  if FProject.Packages = 1 then
    begin
      if pfWin32 in FProject.Platforms then
        begin
          FLines.OpenTag('PropertyGroup Condition="''$(Base_Win32)''!=''''"');
          FLines.Add('<DCC_UsePackage>' + UsePackageValue + '</DCC_UsePackage>');
          FLines.CloseTag('PropertyGroup');
        end;
      if pfWin64 in FProject.Platforms then
        begin
          FLines.OpenTag('PropertyGroup Condition="''$(Base_Win64)''!=''''"');
          FLines.Add('<DCC_UsePackage>' + UsePackageValue + '</DCC_UsePackage>');
          FLines.CloseTag('PropertyGroup');
        end;
    end;
end;

procedure TPMDProjWriter.WriteDebugGroup;
begin
  FLines.OpenTag('PropertyGroup Condition="''$(Cfg_1)''!=''''"');
  FLines.Add('<DCC_Define>DEBUG;$(DCC_Define)</DCC_Define>');
  FLines.Add('<DCC_Optimize>false</DCC_Optimize>');
  if FProject.DebugInfo = 1 then
    FLines.Add('<DCC_DebugInfoInExe>true</DCC_DebugInfoInExe>');
  FLines.CloseTag('PropertyGroup');
end;

procedure TPMDProjWriter.WriteReleaseGroup;
begin
  FLines.OpenTag('PropertyGroup Condition="''$(Cfg_2)''!=''''"');
  { The IDE writes RELEASE next to DEBUG; script defined symbols stay in the
    Base group so both configurations inherit them. }
  FLines.Add('<DCC_Define>RELEASE;$(DCC_Define)</DCC_Define>');
  if FProject.Optimize = 0 then
    FLines.Add('<DCC_Optimize>false</DCC_Optimize>')
  else
    FLines.Add('<DCC_Optimize>true</DCC_Optimize>');
  if FProject.DebugInfo = 0 then
    FLines.Add('<DCC_DebugInfoInExe>false</DCC_DebugInfoInExe>');
  FLines.Add('<DCC_SymbolReferenceInfo>0</DCC_SymbolReferenceInfo>');
  FLines.CloseTag('PropertyGroup');
end;

{ The configuration manager of the IDE reads its list from <BuildConfiguration>
  items, not from the PropertyGroup conditions.  Without them msbuild still
  honours /p:Config=..., but the IDE shows a single configuration and "Build
  configurations" is empty, which is exactly the gap the script is meant to
  close.  The Key values must match the groups written by WriteConfigGroups. }
procedure TPMDProjWriter.WriteConfigItems;
begin
  FLines.OpenTag('ItemGroup');
  FLines.OpenTag('BuildConfiguration Include="Debug"');
  FLines.Add('<Key>Cfg_1</Key>');
  FLines.Add('<CfgParent>Base</CfgParent>');
  FLines.CloseTag('BuildConfiguration');
  FLines.OpenTag('BuildConfiguration Include="Release"');
  FLines.Add('<Key>Cfg_2</Key>');
  FLines.Add('<CfgParent>Base</CfgParent>');
  FLines.CloseTag('BuildConfiguration');
  FLines.CloseTag('ItemGroup');
end;

procedure TPMDProjWriter.WriteFormRef(const unitFile: TPMStr);
var
  rel: TPMStr;
  dfm, fmx: TPMStr;
  inst: TPMStr;
begin
  if not RelPath(unitFile, rel) then
    exit;
  dfm := PSwapExt(unitFile, '.dfm');
  fmx := PSwapExt(unitFile, '.fmx');
  if SysUtils.FileExists(dfm) then
    begin
      inst := FormInstanceName(dfm);
      FLines.OpenTag('DCCReference Include="' + XEscape(rel) + '"');
      if inst <> '' then
        FLines.Add('<Form>' + XEscape(inst) + '</Form>');
      FLines.Add('<FormType>dfm</FormType>');
      FLines.CloseTag('DCCReference');
    end
  else if SysUtils.FileExists(fmx) then
    begin
      inst := FormInstanceName(fmx);
      FLines.OpenTag('DCCReference Include="' + XEscape(rel) + '"');
      if inst <> '' then
        FLines.Add('<Form>' + XEscape(inst) + '</Form>');
      FLines.Add('<FormType>fmx</FormType>');
      FLines.CloseTag('DCCReference');
    end
  else
    FLines.Add('<DCCReference Include="' + XEscape(rel) + '"/>');
end;

procedure TPMDProjWriter.WriteItems;
var
  i: integer;
begin
  FLines.OpenTag('ItemGroup');
  FLines.OpenTag('DelphiCompile Include="$(MainSource)"');
  FLines.Add('<MainSource>MainSource</MainSource>');
  FLines.CloseTag('DelphiCompile');
  FLines.Add('<DCCReference Include="' + XEscape(PFileName(FProject.DelphiSource)) + '"/>');
  for i := 0 to FProject.UnitCount - 1 do
    WriteFormRef(FProject.Units[i]);
  FLines.CloseTag('ItemGroup');
end;

function TPMDProjWriter.TextOf(p: TPMProject): TPMStr;
begin
  Result := '';
  FProject := p;
  FProjDir := PParentDir(PSwapExt(p.DelphiSource, '.dproj'));
  FDroppedPaths := 0;

  if not SysUtils.FileExists(p.DelphiSource) then
    begin
      if FLog <> nil then
        FLog.Error('main source not found: ' + p.DelphiSource);
      exit;
    end;

  { A fresh builder per call, so one writer instance can emit a whole batch. }
  DisposeObject(FLines);
  FLines := TPMLines.Create;

  WriteHeader;
  WriteConfigGroups;
  WriteBaseGroup;
  WriteDebugGroup;
  WriteReleaseGroup;
  WriteItems;
  WriteConfigItems;
  FLines.Add('<Import Project="$(BDS)\Bin\CodeGear.Delphi.Targets" ' +
    'Condition="Exists(''$(BDS)\Bin\CodeGear.Delphi.Targets'')"/>');
  FLines.IndentOut;
  FLines.Add('</Project>');
  Result := FLines.Text;
end;

function TPMDProjWriter.Write(p: TPMProject; const outFile: TPMStr): boolean;
var
  text: TPMStr;
begin
  Result := false;
  text := TextOf(p);
  if text = '' then
    exit;
  Result := WriteTextFile(outFile, text);
  if not Result then
    begin
      if FLog <> nil then
        FLog.Error('cannot write ' + outFile);
      exit;
    end;
  if FLog <> nil then
    FLog.Info('dproj: ' + PDisplay(outFile));
end;

end.
