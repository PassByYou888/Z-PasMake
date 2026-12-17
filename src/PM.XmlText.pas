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
unit PM.XmlText;

{ ============================================================================
  pascal_make_tool - the two line oriented helpers the writers share.

  Both .dproj (MSBuild XML with <Node>value</Node>) and .lpi (<Node Value=".."/>)
  are written as plain text with explicit indentation.  Using a DOM library
  would reorder attributes and rewrite unrelated nodes, and a generated file
  that churns on every run is worse than no generator at all.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common;

type
  TPMLines = class(TCore_Object)
  private
    FSb: TStringBuilder;
    FIndent: integer;
    FStep: integer;
    function Pad: TPMStr;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const line: TPMStr);
    procedure OpenTag(const tag: TPMStr);
    procedure CloseTag(const tag: TPMStr);
    procedure EmptyTag(const tag: TPMStr);
    procedure IndentIn;
    procedure IndentOut;
    property Step: integer read FStep write FStep;
    function Text: TPMStr;
    function Count: integer;
  end;

{ Minimal XML text escaping: only what can legally appear in an attribute or a
  text node of the two file formats we emit. }
function XEscape(const s: TPMStr): TPMStr;

{ Deterministic project GUID: regenerating a project must not change the GUID,
  otherwise the IDE treats it as a different project on every run. }
function MakeProjectGuid(const seed: TPMStr): TPMStr;

{ Reads 'object Form1: TForm1' out of a .dfm / .lfm header.  Returns '' when the
  file has no such line (a data module writes 'object ...' too, which is fine). }
function FormInstanceName(const dfmFile: TPMStr): TPMStr;

implementation

constructor TPMLines.Create;
begin
  inherited Create;
  FSb := TStringBuilder.Create(4096);
  FIndent := 0;
  FStep := 4;
end;

destructor TPMLines.Destroy;
begin
  DisposeObject(FSb);
  inherited Destroy;
end;

function TPMLines.Pad: TPMStr;
var
  i: integer;
begin
  Result := '';
  for i := 1 to FIndent do
    Result := Result + ' ';
end;

procedure TPMLines.Add(const line: TPMStr);
begin
  if line = '' then
    begin
      FSb.Append(#13#10);
      exit;
    end;
  FSb.Append(Pad);
  FSb.Append(line);
  FSb.Append(#13#10);
end;

procedure TPMLines.OpenTag(const tag: TPMStr);
begin
  Add('<' + tag + '>');
  IndentIn;
end;

procedure TPMLines.CloseTag(const tag: TPMStr);
begin
  IndentOut;
  Add('</' + tag + '>');
end;

procedure TPMLines.EmptyTag(const tag: TPMStr);
begin
  Add('<' + tag + '/>');
end;

procedure TPMLines.IndentIn;
begin
  inc(FIndent, FStep);
end;

procedure TPMLines.IndentOut;
begin
  if FIndent >= FStep then
    dec(FIndent, FStep)
  else
    FIndent := 0;
end;

function TPMLines.Text: TPMStr;
begin
  Result := FSb.ToString;
end;

function TPMLines.Count: integer;
begin
  Result := FSb.Length;
end;

function XEscape(const s: TPMStr): TPMStr;
begin
  Result := StringReplace(s, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function MakeProjectGuid(const seed: TPMStr): TPMStr;
var
  h1, h2: UInt64;
  d: array [0 .. 15] of Byte;
  i: integer;
  low: TPMStr;

  { ASCII only folding: the seed is a path and may contain non ASCII folder
    names.  LowerCase() goes through the ANSI code page in FPC, which would make
    the digest depend on the machine locale, so it is done by hand. }
  function AsciiLower(const s: TPMStr): TPMStr;
  var
    k: integer;
  begin
    Result := s;
    for k := 1 to Length(Result) do
      if (Result[k] >= 'A') and (Result[k] <= 'Z') then
        inc(Result[k], 32);
  end;

  procedure Mix(const data: TPMStr; var h: UInt64);
  var
    k: integer;
  begin
    for k := 1 to Length(data) do
      begin
        h := h xor UInt64(Ord(data[k]));
        h := h * UInt64(1099511628211);
      end;
  end;

begin
  h1 := UInt64(14695981039346656037);
  h2 := UInt64(14695981039346656037);
  low := AsciiLower(seed);
  Mix(low, h1);
  Mix('#' + low, h2);

  for i := 0 to 7 do
    d[i] := Byte((h1 shr (56 - i * 8)) and $FF);
  for i := 0 to 7 do
    d[8 + i] := Byte((h2 shr (56 - i * 8)) and $FF);
  { RFC 4122 style: version 4 in the first nibble of byte 6, variant bits in
    byte 8.  Delphi only needs a stable unique string, but matching the format
    the IDE writes keeps the file looking native. }
  d[6] := (d[6] and $0F) or $40;
  d[8] := (d[8] and $3F) or $80;

  Result := '{';
  for i := 0 to 15 do
    begin
      if (i = 4) or (i = 6) or (i = 8) or (i = 10) then
        Result := Result + '-';
      Result := Result + IntToHex(d[i], 2);
    end;
  Result := Result + '}';
end;

function FormInstanceName(const dfmFile: TPMStr): TPMStr;
var
  t: TPMStr;
  i, j: integer;
begin
  Result := '';
  if not SysUtils.FileExists(dfmFile) then
    exit;
  t := ReadTextFile(dfmFile);
  i := Pos('object ', LowerCase(t));
  if i = 0 then
    exit;
  inc(i, Length('object '));
  j := i;
  while (j <= Length(t)) and (t[j] <> ':') and (t[j] > ' ') do
    inc(j);
  Result := Trim(Copy(t, i, j - i));
end;

end.
