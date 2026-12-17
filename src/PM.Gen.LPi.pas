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
unit PM.Gen.LPi;

{ ============================================================================
  pascal_make_tool - Lazarus .lpi writer.

  Structure follows what Lazarus 4.x itself writes (measured on the templates
  in Q:\Render_Demo): ProjectOptions/Version=12, CompilerOptions/Version=11,
  every node in the <Node Value="..."/> attribute form.

  Two details that silently break a generated .lpi:
    * writing <Node>value</Node> instead of <Node Value="value"/> is accepted
      by the XML parser and then ignored by Lazarus, so the setting "does not
      apply" with no message at all;
    * a unit that owns a .lfm needs <HasResources> and <ResourceBaseClass>,
      otherwise the program dies at runtime with "Resource TForm1 not found".

  Unit paths are always written relative to the .lpi directory.  lazbuild has
  no global library path comparable to Delphi's, so this node is what makes the
  generated project buildable at all.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common, PM.Model, PM.XmlText;

type
  TPMLPiWriter = class(TCore_Object)
  private
    FLog: TPMLogger;
    FLines: TPMLines;
    FProjDir: TPMStr;
    FProject: TPMProject;
    FDroppedPaths: integer;
    function RelPath(const absPath: TPMStr; out rel: TPMStr): boolean;
    function OtherUnitFilesValue: TPMStr;
    procedure WriteProjectOptions;
    procedure WriteBuildModes;
    procedure WriteCompilerOptions;
    procedure WriteCompilerOptionsBody(const modeName: TPMStr; useModeOverride: boolean);
    procedure WriteUnitNode(const absFile: TPMStr; mainSource: boolean);
    function ModeSettings(const modeName: TPMStr; out optLevel, dbgInfo: integer;
      out strip: boolean): boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Write(p: TPMProject; const outFile: TPMStr): boolean;
    { The exact text Write would put on disk, without touching the disk.
      The corrector patches an existing project file with these values, so
      generated and corrected files cannot drift apart.  Empty means the
      project could not be rendered; the reason is already in the log. }
    function TextOf(p: TPMProject): TPMStr;
    property Log: TPMLogger read FLog write FLog;
    property DroppedPaths: integer read FDroppedPaths;
  end;

implementation

{ Lazarus records the separator it must expect inside the .lpi in a
  <PathDelim> element.  Writing a backslash there on Linux makes the IDE
  reinterpret every relative path, so the value has to be the one this file
  actually uses. }
function PathDelimLine: TPMStr;
begin
  Result := '<PathDelim Value="' + PSep + '"/>';
end;

{ True when p names a drive root ("X:\") or a UNC share root ("\\srv\share\")
  and no folder below it.  Used only to warn; the generator never rewrites such
  a path, because it is exactly what the script asked for. }
function IsDriveRootPath(const p: TPMStr): boolean;
var
  s: TPMStr;
  i, n: integer;
begin
  Result := false;
{$IFDEF MSWINDOWS}
  s := PUnify(p);
  while (Length(s) > 3) and (s[Length(s)] = PSep) do
    SetLength(s, Length(s) - 1);
  if (Length(s) = 3) and (s[2] = ':') and (s[3] = PSep) then
    exit(true);
  if Copy(s, 1, 2) = '\\' then
    begin
      { UNC root: three separators in total, e.g. \\srv\share\ }
      n := 0;
      for i := 1 to Length(s) do
        if s[i] = PSep then
          inc(n);
      Result := n = 3;
    end;
{$ENDIF}
end;

constructor TPMLPiWriter.Create;
begin
  inherited Create;
  FLog := nil;
  FLines := TPMLines.Create;
  FProjDir := '';
  FProject := nil;
  FDroppedPaths := 0;
end;

destructor TPMLPiWriter.Destroy;
begin
  DisposeObject(FLines);
  inherited Destroy;
end;

function TPMLPiWriter.RelPath(const absPath: TPMStr; out rel: TPMStr): boolean;
begin
  rel := PRelative(FProjDir, absPath);
  Result := rel <> '';
  if not Result then
    begin
      inc(FDroppedPaths);
      if FLog <> nil then
        FLog.Warn('path dropped (different volume, no relative form): ' + absPath);
    end;
end;

function TPMLPiWriter.OtherUnitFilesValue: TPMStr;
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
          { fpc cannot search a bare drive root: it strips the trailing
            separator and "X:" then means "the current directory on X:", so
            every unit there is invisible and the build fails with a misleading
            "unit not found".  The path is still written - it is the honest
            relative form - but the user is told what to change. }
          if IsDriveRootPath(PAbsolute(PCombine(FProjDir, rel))) then
            if FLog <> nil then
              FLog.Warn('unitpath "' + rel + '" resolves to a drive root; fpc ' +
                'cannot search a drive root - point unitpath at the folder that ' +
                'holds the units instead');
          if sb.Length > 0 then
            sb.Append(';');
          sb.Append(rel);
        end;
    Result := sb.ToString;
  finally
    DisposeObject(sb);
  end;
end;

procedure TPMLPiWriter.WriteUnitNode(const absFile: TPMStr; mainSource: boolean);
var
  rel, lfm, inst: TPMStr;
begin
  if not RelPath(absFile, rel) then
    exit;
  FLines.OpenTag('Unit');
  FLines.Add('<Filename Value="' + XEscape(rel) + '"/>');
  if not mainSource then
    begin
      lfm := PSwapExt(absFile, '.lfm');
      if SysUtils.FileExists(lfm) then
        begin
          inst := FormInstanceName(lfm);
          if inst <> '' then
            FLines.Add('<ComponentName Value="' + XEscape(inst) + '"/>');
          FLines.Add('<HasResources Value="True"/>');
          FLines.Add('<ResourceBaseClass Value="Form"/>');
        end;
    end;
  FLines.Add('<IsPartOfProject Value="True"/>');
  FLines.CloseTag('Unit');
end;

procedure TPMLPiWriter.WriteProjectOptions;
var
  i: integer;
begin
  FLines.OpenTag('ProjectOptions');
  FLines.Add('<Version Value="12"/>');
  FLines.Add(PathDelimLine);

  FLines.OpenTag('General');
  FLines.Add('<SessionStorage Value="InProjectDir"/>');
  FLines.Add('<Title Value="' + XEscape(FProject.Name) + '"/>');
  FLines.Add('<Scaled Value="True"/>');
  FLines.Add('<ResourceType Value="res"/>');
  FLines.Add('<Icon Value="0"/>');
  FLines.CloseTag('General');

  WriteBuildModes;

  FLines.OpenTag('RunParams');
  FLines.Add('<FormatVersion Value="2"/>');
  FLines.CloseTag('RunParams');

  if FProject.NeedsLCL or (FProject.RequireCount > 0) then
    begin
      FLines.OpenTag('RequiredPackages');
      { LCL is what makes Forms/Controls visible to the compiler; it is implicit
        for a GUI project and pointless for a bare console, so it is emitted from
        the kind, not from the script. }
      if FProject.NeedsLCL then
        begin
          FLines.OpenTag('Item');
          FLines.Add('<PackageName Value="LCL"/>');
          FLines.CloseTag('Item');
        end;
      for i := 0 to FProject.RequireCount - 1 do
        begin
          FLines.OpenTag('Item');
          FLines.Add('<PackageName Value="' + XEscape(FProject.Requires[i]) + '"/>');
          FLines.CloseTag('Item');
        end;
      FLines.CloseTag('RequiredPackages');
    end;

  FLines.OpenTag('Units');
  WriteUnitNode(FProject.LazarusSource, true);
  for i := 0 to FProject.UnitCount - 1 do
    WriteUnitNode(FProject.Units[i], false);
  FLines.CloseTag('Units');

  FLines.CloseTag('ProjectOptions');
end;

function TPMLPiWriter.ModeSettings(const modeName: TPMStr; out optLevel, dbgInfo: integer;
  out strip: boolean): boolean;
begin
  { Only the two conventional names get canned settings.  Any other mode name
    simply repeats the project settings, which is what the IDE does when a mode
    is created without touching an option. }
  Result := true;
  if SameText(modeName, 'release') then
    begin
      optLevel := 3;
      dbgInfo := 0;
      strip := true;
    end
  else if SameText(modeName, 'debug') then
    begin
      optLevel := 0;
      dbgInfo := 1;
      strip := false;
    end
  else
    Result := false;
end;

procedure TPMLPiWriter.WriteBuildModes;
var
  i, k, n: integer;
  names: array of TPMStr;
  modeName: TPMStr;

  procedure AddMode(const Value: TPMStr);
  begin
    SetLength(names, Length(names) + 1);
    names[High(names)] := Value;
  end;

begin
  { A generated project that only carries the default mode is what makes "there
    is no Debug/Release" surprise users, so the script's mode list is written in
    full here.

    Measured facts (Lazarus 4.8, lazbuild, verified by diffing the fpc command
    line, not by reading project.pp):
      * the mode Lazarus picks when no --bm= is given is Items[1], so the
        default mode has to be written FIRST;
      * an item written as <Item2 Name="Release" Default="True"/> with no
        CompilerOptions subtree makes lazbuild ignore the project level block
        completely: no -Fu, no -FEnnn, -O1 -g -gl instead of -Xs, and the exe
        lands beside the .lpr.  The Default attribute does not help.
      * therefore EVERY item, the default one included, carries its own complete
        option block, and the default mode also appears at project level so the
        IDE shows the same settings. }
  n := FProject.ModeCount;
  if n <= 0 then
    AddMode('Default')
  else
    begin
      for i := 0 to n - 1 do
        if FProject.IsDefaultMode(FProject.Modes[i]) then
          AddMode(FProject.Modes[i]);
      for i := 0 to n - 1 do
        if not FProject.IsDefaultMode(FProject.Modes[i]) then
          AddMode(FProject.Modes[i]);
    end;

  FLines.OpenTag('BuildModes Count="' + IntToStr(Length(names)) + '"');
  for k := 0 to High(names) do
    begin
      modeName := names[k];
      if k = 0 then
        FLines.OpenTag('Item' + IntToStr(k + 1) + ' Name="' + XEscape(modeName) +
          '" Default="True"')
      else
        FLines.OpenTag('Item' + IntToStr(k + 1) + ' Name="' + XEscape(modeName) + '"');
      FLines.OpenTag('CompilerOptions');
      FLines.Add('<Version Value="11"/>');
      FLines.Add(PathDelimLine);
      WriteCompilerOptionsBody(modeName, true);
      FLines.CloseTag('CompilerOptions');
      FLines.CloseTag('Item' + IntToStr(k + 1));
    end;
  FLines.CloseTag('BuildModes');
end;

procedure TPMLPiWriter.WriteCompilerOptionsBody(const modeName: TPMStr;
  useModeOverride: boolean);
var
  target, exeName, outrel, intdir, unitfiles: TPMStr;
  optLevel, dbgInfo: integer;
  strip: boolean;
begin
  optLevel := FProject.Optimize;
  if optLevel < 0 then
    optLevel := 2;
  dbgInfo := FProject.DebugInfo;
  if dbgInfo < 0 then
    dbgInfo := 1;
  strip := dbgInfo = 0;
  if useModeOverride then
    if ModeSettings(modeName, optLevel, dbgInfo, strip) then
      { the mode decides }
    else
      begin
        { unknown mode name: keep the project values computed above }
        optLevel := FProject.Optimize;
        if optLevel < 0 then
          optLevel := 2;
        dbgInfo := FProject.DebugInfo;
        if dbgInfo < 0 then
          dbgInfo := 1;
        strip := dbgInfo = 0;
      end;

  { Target: the executable name without extension; lazbuild appends .exe.
    The base name of the .lpr is used, never the display name, so the result
    matches what Delphi produces for the sibling .dpr. }
  exeName := ChangeFileExt(PFileName(FProject.LazarusSource), '');
  target := exeName;
  if FProject.OutputDir <> '' then
    if RelPath(FProject.OutputDir, outrel) then
      target := outrel + PSep + exeName;
  FLines.OpenTag('Target');
  FLines.Add('<Filename Value="' + XEscape(target) + '"/>');
  FLines.CloseTag('Target');

  FLines.OpenTag('SearchPaths');
  FLines.Add('<IncludeFiles Value="$(ProjOutDir)"/>');
  unitfiles := OtherUnitFilesValue;
  if unitfiles <> '' then
    FLines.Add('<OtherUnitFiles Value="' + XEscape(unitfiles) + '"/>');
  if FProject.IntDir = '' then
    { PSep, not a backslash: this .lpi is also generated on Linux, where
      'build\x86_64-linux' is one odd file name and every -FU fails with
      "Can't create object file". }
    intdir := 'build' + PSep + '$(TargetCPU)-$(TargetOS)'
  else if PIsAbs(FProject.IntDir) then
    begin
      if not RelPath(FProject.IntDir, intdir) then
        intdir := 'build' + PSep + '$(TargetCPU)-$(TargetOS)';
    end
  else
    intdir := PUnify(FProject.IntDir);
  FLines.Add('<UnitOutputDirectory Value="' + XEscape(intdir) + '"/>');
  FLines.CloseTag('SearchPaths');

  FLines.OpenTag('CodeGeneration');
  FLines.OpenTag('Optimizations');
  FLines.Add('<OptimizationLevel Value="' + IntToStr(optLevel) + '"/>');
  FLines.CloseTag('Optimizations');
  FLines.CloseTag('CodeGeneration');

  FLines.OpenTag('Linking');
  FLines.OpenTag('Debugging');
  if dbgInfo = 1 then
    begin
      FLines.Add('<GenerateDebugInfo Value="True"/>');
      FLines.Add('<StripSymbols Value="False"/>');
    end
  else
    begin
      FLines.Add('<GenerateDebugInfo Value="False"/>');
      if strip then
        FLines.Add('<StripSymbols Value="True"/>');
    end;
  FLines.CloseTag('Debugging');
  FLines.OpenTag('Options');
  FLines.OpenTag('Win32');
  if FProject.GraphicApp = 1 then
    FLines.Add('<GraphicApplication Value="True"/>')
  else
    FLines.Add('<GraphicApplication Value="False"/>');
  FLines.CloseTag('Win32');
  FLines.CloseTag('Options');
  FLines.CloseTag('Linking');
end;

procedure TPMLPiWriter.WriteCompilerOptions;
begin
  { This block is the *default* build mode's option set, exactly like the IDE
    writes it: ProjectOptions/CompilerOptions/ without a mode name.  The mode
    override is applied here too, otherwise "Release" would be declared as the
    default mode while the project block still said Debug. }
  FLines.OpenTag('CompilerOptions');
  FLines.Add('<Version Value="11"/>');
  FLines.Add(PathDelimLine);
  WriteCompilerOptionsBody(FProject.DefaultMode, true);
  FLines.CloseTag('CompilerOptions');
end;

function TPMLPiWriter.TextOf(p: TPMProject): TPMStr;
begin
  Result := '';
  FProject := p;
  { The project file always lives beside its main source, so the directory
    is derived from the source and not from a caller supplied path. }
  FProjDir := PParentDir(PSwapExt(p.LazarusSource, '.lpi'));
  FDroppedPaths := 0;

  if not SysUtils.FileExists(p.LazarusSource) then
    begin
      if FLog <> nil then
        FLog.Error('main source not found: ' + p.LazarusSource);
      exit;
    end;

  DisposeObject(FLines);
  FLines := TPMLines.Create;

  FLines.Add('<?xml version="1.0" encoding="UTF-8"?>');
  FLines.OpenTag('CONFIG');
  WriteProjectOptions;
  WriteCompilerOptions;

  { The exception list is not cosmetic: it tells the Lazarus debugger which
    exceptions are handled by the program itself. }
  FLines.OpenTag('Debugging');
  FLines.OpenTag('Exceptions');
  FLines.OpenTag('Item');
  FLines.Add('<Name Value="EAbort"/>');
  FLines.CloseTag('Item');
  FLines.OpenTag('Item');
  FLines.Add('<Name Value="EFOpenError"/>');
  FLines.CloseTag('Item');
  FLines.CloseTag('Exceptions');
  FLines.CloseTag('Debugging');

  FLines.CloseTag('CONFIG');
  Result := FLines.Text;
end;

function TPMLPiWriter.Write(p: TPMProject; const outFile: TPMStr): boolean;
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
    FLog.Info('lpi: ' + PDisplay(outFile));
end;

end.
