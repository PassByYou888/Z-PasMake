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
unit PM.Parser;

{ ============================================================================
  pascal_make_tool - script parser.

  The tokenizer is Z.Parsing (TTextParsing, tsPascal), so the script language
  inherits the Pascal lexical rules the whole Z tree already uses:
    * '...' quoted strings (doubled quote escapes a quote),
    * '//' and '#' line comments, brace comments and '(* *)' block comments,
    * numbers and identifiers as separate tokens.

  The grammar is deliberately statement oriented and ';' terminated so that the
  token stream alone is enough — we never have to look at line breaks, which
  TTextParsing does not emit.

      script      := statement*
      statement   := 'include' value ';'
                   | 'set' ident '=' value ';'
                   | 'defaults' 'begin' attribute* 'end'
                   | 'project' [name] 'begin' attribute* 'end'
                   | 'enumerate' mask 'as' ident 'begin' project 'end'
      attribute   := ident '=' value (',' value)* ';'
  'discover' is the statement that makes a whole directory of loose .dpr / .lpr
  files buildable without naming any of them: the body is replayed once per
  source found below the given directory, with the project name and the folder
  relative to that directory bound as 'project' and 'reldir', and every project
  file that is missing gets generated while every one that already exists is
  corrected unless the body says otherwise.

  Every path in the script is relative to the directory of the .pms file it
  appears in (a pushed stack handles 'include'), and is resolved to an absolute
  path right here.  Writers later turn it back into a relative path — the tool
  never stores a "relative from somewhere else" path, because that is where
  path handling usually goes wrong.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes, Types,
  PM.Core, PM.PascalStrings, PM.UPascalStrings, PM.Status, PM.Parsing,
  PM.Common, PM.Model;

type
  EPMScript = class(Exception)
  private
    FFileName: TPMStr;
    FLineNo: integer;
  public
    constructor CreateAt(const fileName: TPMStr; lineNo: integer; const msg: TPMStr);
    property FileName: TPMStr read FFileName;
    property LineNo: integer read FLineNo;
  end;

  TPMScriptParser = class(TCore_Object)
  private
    FScript: TPMScript;
    FDefaults: TPMProject;
    FLog: TPMLogger;
    FBindings: TStringList;
    FDirs: TStringList;
    FParse: TTextParsing;
    FIndex: integer;
    { Last line number of the source currently being parsed; used only to give
      a useful position when the cursor has already reached the end. }
    FTextLastLine: integer;
    { ---- token cursor ---- }
    function CurToken: PTokenData;
    function TokenAt(i: integer): PTokenData;
    function IsNoiseToken(t: PTokenData): boolean;
    function CurText: TPMStr;
    function CurIs(const kw: TPMStr): boolean;
    function CurIsSymbol(const sym: TPMStr): boolean;
    procedure Advance;
    procedure SkipNoise;
    function CurLine: integer;
    procedure Fail(const msg: TPMStr);
    { ---- lexical helpers ---- }
    procedure ReadValueList(dst: TStringList);
    function Unquote(const s: TPMStr): TPMStr;
    function ExpandVars(const s: TPMStr): TPMStr;
    function ResolvePath(const raw: TPMStr): TPMStr;
    function AbsPath(const raw: TPMStr): TPMStr;
    function ScriptDir: TPMStr;
    { ---- grammar ---- }
    procedure ParseSource(const fileName: TPMStr; const text: TPMStr);
    procedure ParseStatements(const stopOnEnd: boolean);
    procedure ParseInclude;
    procedure ParseSet;
    procedure ParseDefaults;
    procedure ParseProject;
    procedure ParseEnumerate;
    procedure ParseDiscover;
    { Directory names the discover walk never enters: the same noise the scan
      skips, so a generated bin\ or build\ can never be adopted as a source. }
    function DiscoverSkip(const dirName: TPMStr): boolean;
    { kind = auto: console / lcl / vcl / fmx from the form file that sits beside
      the main source.  A discovered project is the reason this exists. }
    function AutoKindOf(p: TPMProject): TPMProjectKind;
    { A discovered form based project has to carry its form unit in <Units>,
      otherwise the project builds but the IDE shows a program with no files. }
    procedure AddFormUnits(p: TPMProject);
    procedure ParseAttributes(p: TPMProject);
    procedure FinishProject(p: TPMProject);
    procedure CollectScanUnits(p: TPMProject; const dir: TPMStr);
    function ScanSkipName(p: TPMProject; const dirName: TPMStr): boolean;
  public
    constructor Create;
    destructor Destroy; override;
    { Parses one script file (plus whatever it includes) into a TPMScript. }
    function Load(const fileName: TPMStr): TPMScript;
    { Convenience for the GUI: parse literal text, baseDir resolves paths. }
    function LoadText(const text, baseDir: TPMStr): TPMScript;
    property Log: TPMLogger read FLog write FLog;
  end;

function ExpandMask(const mask: TPMStr): TStringList;

implementation

{ ============================================================================
  EPMScript
  ============================================================================ }

constructor EPMScript.CreateAt(const fileName: TPMStr; lineNo: integer; const msg: TPMStr);
begin
  inherited Create(string(msg));
  FFileName := fileName;
  FLineNo := lineNo;
end;

{ ============================================================================
  mask expansion: 'dir\*\*.lpr' walks matching directories recursively.
  Only '*' is supported (no '?' or character classes) — that is all a batch
  script needs and it keeps the matcher readable.
  ============================================================================ }

function WildMatch(const name, mask: TPMStr): boolean;
var
  n, m: integer;
  nx, mx: TPMStr;
begin
  { Recursive wildcard match on a single path component. }
  if mask = '' then
    exit(name = '');
  if mask = '*' then
    exit(true);
  n := Pos('*', mask);
  if n = 0 then
    exit(SameText(name, mask));
  nx := Copy(mask, 1, n - 1);
  mx := Copy(mask, n + 1, MaxInt);
  if Length(name) < Length(nx) then
    exit(false);
  if not SameText(Copy(name, 1, Length(nx)), nx) then
    exit(false);
  { Try every split of the remainder; masks here are short so this is cheap. }
  inc(n);
  while n <= Length(name) + 1 do
    begin
      if WildMatch(Copy(name, n, MaxInt), mx) then
        exit(true);
      inc(n);
    end;
  Result := false;
end;

procedure ExpandMaskLevel(const dir, restMask: TPMStr; out_: TStringList);
var
  comp: TPMStr;
  i: integer;
  sr: TSearchRec;
  sub: TPMStr;
begin
  { restMask arrives from PUnify(), so its separator is PSep, not a literal
    backslash; hard-coding '\' broke wildcard expansion on POSIX. }
  i := Pos(PSep, restMask);
  if i = 0 then
    begin
      { Last component: list files in dir. }
      if FindFirst(PCombine(dir, restMask), faAnyFile, sr) = 0 then
        begin
          repeat
            if (sr.Name <> '.') and (sr.Name <> '..') and ((sr.Attr and faDirectory) = 0) then
              out_.Add(PCombine(dir, sr.Name));
          until FindNext(sr) <> 0;
          FindClose(sr);
        end;
      exit;
    end;

  comp := Copy(restMask, 1, i - 1);
  sub := Copy(restMask, i + 1, MaxInt);
  if Pos('*', comp) = 0 then
    begin
      ExpandMaskLevel(PCombine(dir, comp), sub, out_);
      exit;
    end;

  if FindFirst(PCombine(dir, '*'), faAnyFile, sr) = 0 then
    begin
      repeat
        if (sr.Name <> '.') and (sr.Name <> '..') and ((sr.Attr and faDirectory) <> 0) then
          if WildMatch(sr.Name, comp) then
            ExpandMaskLevel(PCombine(dir, sr.Name), sub, out_);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
end;

function ExpandMask(const mask: TPMStr): TStringList;
var
  m, head: TPMStr;
  i: integer;
begin
  Result := TStringList.Create;
  Result.CaseSensitive := false;
  Result.Duplicates := dupIgnore;
  m := PUnify(mask);
  i := Length(m);
  { Split the fixed directory prefix from the wildcard part. }
  while i > 0 do
    begin
      if m[i] = PSep then
        begin
          head := Copy(m, 1, i - 1);
          if Pos('*', head) = 0 then
            begin
              ExpandMaskLevel(head, Copy(m, i + 1, MaxInt), Result);
              exit;
            end;
        end;
      dec(i);
    end;
  { No directory part at all: treat as a plain file name in the current dir. }
  if Pos(PSep, m) = 0 then
    ExpandMaskLevel('', m, Result);
end;

{ Auto-detects the root directory of the bundled PM runtime library for the
  built-in zlib script variable.  A script must work in two layouts without
  edits: the author's library tree (Z.Define.inc sits beside pascal_make_tool
  in an ancestor directory) and the published repository (PM.Define.inc is
  vendored into <root>\src after the PM.* rename).  Starting at the script
  directory and walking up, the first ancestor holding either
  <dir>\src\PM.Define.inc, <dir>\PM.Define.inc, <dir>\src\Z.Define.inc or
  <dir>\Z.Define.inc wins.  The value is absolute, so scripts no longer
  hard-code a relative depth that differs per example.  A script may still
  override it with an explicit "set zlib = ...". }
function DetectZLibRoot(const startDir: TPMStr): TPMStr;
var
  d, parent: TPMStr;
  guard: integer;
begin
  Result := '';
  d := PUnify(startDir);
  if d = '' then
    exit;
  d := PAbsolute(d);
  guard := 0;
  while (d <> '') and (guard < 64) do
    begin
      if SysUtils.FileExists(PCombine(d, 'src\PM.Define.inc')) then
        exit(PCombine(d, 'src'));
      if SysUtils.FileExists(PCombine(d, 'PM.Define.inc')) then
        exit(d);
      if SysUtils.FileExists(PCombine(d, 'src\Z.Define.inc')) then
        exit(PCombine(d, 'src'));
      if SysUtils.FileExists(PCombine(d, 'Z.Define.inc')) then
        exit(d);
      parent := PParentDir(d);
      if (parent = '') or (parent = d) then
        break;
      d := parent;
      inc(guard);
    end;
end;

{ ============================================================================
  TPMScriptParser
  ============================================================================ }

constructor TPMScriptParser.Create;
begin
  inherited Create;
  FScript := nil;
  FDefaults := nil;
  FLog := nil;
  FBindings := TStringList.Create;
  FBindings.NameValueSeparator := '=';
  FDirs := TStringList.Create;
  FParse := nil;
  FIndex := 0;
end;

destructor TPMScriptParser.Destroy;
begin
  DisposeObject(FBindings);
  DisposeObject(FDirs);
  DisposeObject(FParse);
  if FDefaults <> nil then
    DisposeObject(FDefaults);
  if FScript <> nil then
    DisposeObject(FScript);
  inherited Destroy;
end;

function TPMScriptParser.ScriptDir: TPMStr;
begin
  if FDirs.Count = 0 then
    Result := ''
  else
    Result := FDirs[FDirs.Count - 1];
end;

{ Turns a script authored path into a normalised absolute path.  The model keeps
  absolute paths only; the project writers relativise them against the folder of
  the .dproj/.lpi, which is the one place where a relative form is meaningful. }
function TPMScriptParser.AbsPath(const raw: TPMStr): TPMStr;
begin
  Result := PAbsolute(raw);
end;

function TPMScriptParser.TokenAt(i: integer): PTokenData;
begin
  Result := nil;
  if (FParse = nil) or (i < 0) or (i >= FParse.Count) then
    exit;
  Result := FParse[i];
  { Z.Parsing may leave an empty trailing token; treat it as end of input. }
  if (Result <> nil) and (ToU(Result^.Text) = '') then
    Result := nil;
end;

function TPMScriptParser.IsNoiseToken(t: PTokenData): boolean;
var
  s: TPMStr;
  i: integer;
begin
  Result := false;
  if t = nil then
    exit;
  if t^.tokenType = ttComment then
    exit(true);
  { The Pascal style lexer emits the line break that terminates a "//" comment
    as its own token. Those carry no grammar meaning, so they are noise too. }
  s := ToU(t^.Text);
  if s = '' then
    exit(true);
  Result := true;
  for i := 1 to Length(s) do
    if not (s[i] in [#9, #10, #13, ' ']) then
      exit(false);
end;

function TPMScriptParser.CurToken: PTokenData;
begin
  Result := TokenAt(FIndex);
  { Step over comments and bare line breaks transparently so every caller of
    CurToken sees the next token that actually matters. }
  while (Result <> nil) and IsNoiseToken(Result) do
    begin
      inc(FIndex);
      Result := TokenAt(FIndex);
    end;
end;

function TPMScriptParser.CurText: TPMStr;
var
  t: PTokenData;
begin
  t := CurToken;
  if t = nil then
    Result := ''
  else
    Result := ToU(t^.Text);
end;

function TPMScriptParser.CurIs(const kw: TPMStr): boolean;
var
  t: PTokenData;
begin
  t := CurToken;
  Result := (t <> nil) and (t^.tokenType in [ttAscii]) and SameText(ToU(t^.Text), kw);
end;

function TPMScriptParser.CurIsSymbol(const sym: TPMStr): boolean;
var
  t: PTokenData;
begin
  t := CurToken;
  Result := (t <> nil) and SameText(ToU(t^.Text), sym);
end;

procedure TPMScriptParser.SkipNoise;
var
  t: PTokenData;
begin
  while true do
    begin
      t := CurToken;
      if t = nil then
        exit;
      if t^.tokenType = ttComment then
        begin
          inc(FIndex);
          continue;
        end;
      exit;
    end;
end;

procedure TPMScriptParser.Advance;
begin
  SkipNoise;
  if CurToken <> nil then
    inc(FIndex);
end;

function TPMScriptParser.CurLine: integer;
var
  t: PTokenData;
  p: TPoint;
begin
  Result := 0;
  t := CurToken;
  if (t = nil) or (FParse = nil) then
    exit;
  p := FParse.GetPoint(t^.bPos);
  Result := p.Y;
end;

procedure TPMScriptParser.Fail(const msg: TPMStr);
var
  fn: TPMStr;
  ln: integer;
begin
  fn := '';
  if FDirs.Count > 0 then
    fn := FDirs[FDirs.Count - 1];
  { When the cursor already ran past the last token (an unterminated block for
    example) CurLine has nothing to read, and reporting "line 0" hides the real
    place.  Fall back to the last line of the current source text. }
  ln := CurLine;
  if ln <= 0 then
    ln := FTextLastLine;
  raise EPMScript.CreateAt(fn, ln, msg);
end;

function TPMScriptParser.Unquote(const s: TPMStr): TPMStr;
begin
  Result := Trim(s);
  if (Length(Result) >= 2) and (Result[1] = '''') and (Result[Length(Result)] = '''') then
    begin
      Result := Copy(Result, 2, Length(Result) - 2);
      { Undo the doubled quote escape that Pascal strings use. }
      Result := StringReplace(Result, '''''', '''', [rfReplaceAll]);
    end;
end;

function TPMScriptParser.ExpandVars(const s: TPMStr): TPMStr;
var
  i, j: integer;
  name, value: TPMStr;
begin
  if Pos('${', s) = 0 then
    exit(s);
  Result := '';
  i := 1;
  while i <= Length(s) do
    begin
      if (s[i] = '$') and (i < Length(s)) and (s[i + 1] = '{') then
        begin
          j := i + 2;
          while (j <= Length(s)) and (s[j] <> '}') do
            inc(j);
          if j > Length(s) then
            begin
              { Unterminated placeholder: keep it verbatim instead of guessing. }
              Result := Result + Copy(s, i, MaxInt);
              break;
            end;
          name := Copy(s, i + 2, j - i - 2);
          value := FBindings.Values[string(name)];
          if value = '' then
            { Unknown variables are left untouched so the writer can report the
              unresolved token instead of writing an empty path. }
            Result := Result + '${' + name + '}'
          else
            Result := Result + value;
          i := j + 1;
          continue;
        end;
      Result := Result + s[i];
      inc(i);
    end;
end;

function TPMScriptParser.ResolvePath(const raw: TPMStr): TPMStr;
var
  v: TPMStr;
begin
  v := PUnify(ExpandVars(Unquote(raw)));
  if v = '' then
    exit('');
  if not PIsAbs(v) then
    v := PCombine(ScriptDir, v);
  Result := PAbsolute(v);
end;

procedure TPMScriptParser.ReadValueList(dst: TStringList);
var
  sb: TStringBuilder;
  t: PTokenData;
  seg: TPMStr;
  depth: integer;

  procedure Flush;
  begin
    seg := Trim(sb.ToString);
    if seg <> '' then
      dst.Add(Unquote(seg));
    sb.Clear;
  end;

begin
  dst.Clear;
  sb := TStringBuilder.Create;
  try
    depth := 0;
    while true do
      begin
        t := CurToken;
        if t = nil then
          Fail('unexpected end of script inside a value');
        if (depth = 0) and (t^.tokenType = ttSymbol) and (ToU(t^.Text) = ';') then
          break;
        if (depth = 0) and (t^.tokenType = ttSymbol) and (ToU(t^.Text) = ',') then
          begin
            Flush;
            inc(FIndex);
            continue;
          end;
        if t^.tokenType = ttComment then
          begin
            inc(FIndex);
            continue;
          end;
        { Depth tracking keeps $(Name) and similar constructs in one piece even
          though they contain separators inside parentheses. }
        if (t^.tokenType = ttSymbol) and (ToU(t^.Text) = '(') then
          inc(depth)
        else if (t^.tokenType = ttSymbol) and (ToU(t^.Text) = ')') then
          begin
            if depth > 0 then
              dec(depth);
          end;
        sb.Append(ToU(t^.Text));
        inc(FIndex);
      end;
    Flush;
  finally
    DisposeObject(sb);
  end;
end;

{ CMake style line comments.

  The tokenizer is a Pascal lexer, so '//', brace comments and '(* *)'
  already work.  '#' is the comment marker every CMake user reaches for
  first, so scripts may use it too: everything from '#' to the end of the
  line is blanked before tokenizing.  The scan is quote and comment aware -
  a '#' inside a string literal or inside a Pascal comment is data, not a
  comment - and every removed character becomes a space, so line numbers in
  parse errors still match the file the author is looking at. }
function StripHashComments(const text: TPMStr): TPMStr;
type
  TScanMode = (smNormal, smString, smBrace, smStar, smLine);
var
  i, n: integer;
  mode: TScanMode;
begin
  Result := text;
  n := Length(Result);
  i := 1;
  mode := smNormal;
  while i <= n do
    begin
      case mode of
        smNormal:
          begin
            if Result[i] = '''' then
              begin
                mode := smString;
                inc(i);
              end
            else if (Result[i] = '/') and (i < n) and (Result[i + 1] = '/') then
              begin
                mode := smLine;
                inc(i, 2);
              end
            else if Result[i] = '{' then
              begin
                mode := smBrace;
                inc(i);
              end
            else if (Result[i] = '(') and (i < n) and (Result[i + 1] = '*') then
              begin
                mode := smStar;
                inc(i, 2);
              end
            else if Result[i] = '#' then
              begin
                while (i <= n) and (Result[i] <> #10) and (Result[i] <> #13) do
                  begin
                    Result[i] := ' ';
                    inc(i);
                  end;
              end
            else
              inc(i);
          end;
        smString:
          if Result[i] = '''' then
            begin
              if (i < n) and (Result[i + 1] = '''') then
                inc(i, 2)
              else
                begin
                  mode := smNormal;
                  inc(i);
                end;
            end
          else
            inc(i);
        smBrace:
          begin
            if Result[i] = '}' then
              mode := smNormal;
            inc(i);
          end;
        smStar:
          begin
            if (Result[i] = '*') and (i < n) and (Result[i + 1] = ')') then
              begin
                mode := smNormal;
                inc(i, 2);
              end
            else
              inc(i);
          end;
        smLine:
          begin
            if (Result[i] = #10) or (Result[i] = #13) then
              mode := smNormal
            else
              inc(i);
          end;
      end;
    end;
end;

procedure TPMScriptParser.ParseSource(const fileName: TPMStr; const text: TPMStr);
var
  prevParse: TTextParsing;
  prevIndex, prevLastLine: integer;
  d: TPMStr;
  i: integer;
begin
  prevParse := FParse;
  prevIndex := FIndex;
  prevLastLine := FTextLastLine;
  { Relative paths in a script are resolved against the directory of the
    file that contains them, not against the top level script.  The directory is
    always absolute so that include chains stay stable. }
  d := PAbsolute(PParentDir(fileName));
  if (d <> '') and (d[Length(d)] <> PSep) then
    d := d + PSep;
  FDirs.Add(d);

  { Remember the last line so an "unexpected end of script" error still points
    at a real position instead of line 0. }
  FTextLastLine := 1;
  for i := 1 to Length(text) do
    if text[i] = #10 then
      inc(FTextLastLine);

  FParse := TTextParsing.Create(ZS(StripHashComments(text)), tsPascal);
  FIndex := 0;
  try
    ParseStatements(false);
  finally
    DisposeObject(FParse);
    FParse := prevParse;
    FIndex := prevIndex;
    FTextLastLine := prevLastLine;
    FDirs.Delete(FDirs.Count - 1);
  end;
end;

function TPMScriptParser.Load(const fileName: TPMStr): TPMScript;
var
  abs_: TPMStr;
  text: TPMStr;
  zroot: TPMStr;
begin
  if FScript <> nil then
    DisposeObject(FScript);
  if FDefaults <> nil then
    DisposeObject(FDefaults);
  FScript := TPMScript.Create;
  FDefaults := TPMProject.Create;
  abs_ := PAbsolute(fileName);
  FScript.FileName := abs_;
  if not SysUtils.FileExists(abs_) then
    raise EPMScript.CreateAt(abs_, 0, 'script file not found');
  text := ReadTextFile(abs_);
  if Trim(text) = '' then
    raise EPMScript.CreateAt(abs_, 0, 'script file is empty');

  FBindings.Clear;
  FDirs.Clear;
  zroot := DetectZLibRoot(PParentDir(abs_));
  if zroot <> '' then
    FBindings.Values['zlib'] := zroot;
  ParseSource(abs_, text);

  Result := FScript;
  FScript := nil; // ownership moved to the caller
  if FDefaults <> nil then
    DisposeObject(FDefaults);
  FDefaults := nil;
end;

function TPMScriptParser.LoadText(const text, baseDir: TPMStr): TPMScript;
var
  fake: TPMStr;
  zroot: TPMStr;
begin
  if FScript <> nil then
    DisposeObject(FScript);
  if FDefaults <> nil then
    DisposeObject(FDefaults);
  FScript := TPMScript.Create;
  FDefaults := TPMProject.Create;
  fake := PAbsolute(PCombine(baseDir, 'memory.pms'));
  FScript.FileName := fake;

  FBindings.Clear;
  FDirs.Clear;
  zroot := DetectZLibRoot(baseDir);
  if zroot <> '' then
    FBindings.Values['zlib'] := zroot;
  ParseSource(fake, text);

  Result := FScript;
  FScript := nil;
  if FDefaults <> nil then
    DisposeObject(FDefaults);
  FDefaults := nil;
end;

procedure TPMScriptParser.ParseStatements(const stopOnEnd: boolean);
var
  t: TPMStr;
begin
  while true do
    begin
      SkipNoise;
      if CurToken = nil then
        begin
          if stopOnEnd then
            Fail('unexpected end of script, "end" expected');
          exit;
        end;
      t := CurText;
      { A stray ";" is an empty statement, not a syntax error.  A script written
        by hand almost always carries one after "end", out of Pascal habit, and
        rejecting it would be a pointless paper cut. }
      if CurIsSymbol(';') then
        begin
          Advance;
          continue;
        end;
      if stopOnEnd and SameText(t, 'end') then
        begin
          inc(FIndex);
          exit;
        end;
      if CurIs('include') then
        ParseInclude
      else if CurIs('set') then
        ParseSet
      else if CurIs('defaults') then
        ParseDefaults
      else if CurIs('project') then
        ParseProject
      else if CurIs('enumerate') then
        ParseEnumerate
      else if CurIs('discover') then
        ParseDiscover
      else
        Fail('unexpected token "' + t + '" at script level');
    end;
end;

procedure TPMScriptParser.ParseInclude;
var
  fn: TPMStr;
  text: TPMStr;
begin
  Advance; // 'include'
  fn := ResolvePath(CurText);
  Advance;
  if fn = '' then
    Fail('include needs a file name');
  if not SysUtils.FileExists(fn) then
    Fail('included script not found: ' + fn);
  if not CurIsSymbol(';') then
    Fail('";" expected after include');
  Advance;
  text := ReadTextFile(fn);
  ParseSource(fn, text);
end;

procedure TPMScriptParser.ParseSet;
var
  name, value: TPMStr;
  list: TStringList;
begin
  Advance; // 'set'
  name := CurText;
  if name = '' then
    Fail('set needs a variable name');
  Advance;
  if not CurIsSymbol('=') then
    Fail('"=" expected after the variable name');
  Advance;
  list := TStringList.Create;
  try
    ReadValueList(list);
    value := '';
    if list.Count > 0 then
      value := list[0];
    if list.Count > 1 then
      Fail('set takes exactly one value, "' + name + '" got ' + IntToStr(list.Count));
    FBindings.Values[name] := ExpandVars(value);
  finally
    DisposeObject(list);
  end;
  if not CurIsSymbol(';') then
    Fail('";" expected after set');
  Advance;
end;

procedure TPMScriptParser.ParseDefaults;
begin
  Advance; // 'defaults'
  if not CurIs('begin') then
    Fail('"begin" expected after defaults');
  Advance;
  ParseAttributes(FDefaults);
end;

procedure TPMScriptParser.ParseProject;
var
  p: TPMProject;
  nameTok: TPMStr;
begin
  Advance; // 'project'
  nameTok := CurText;
  if CurIs('begin') then
    nameTok := ''
  else
    Advance;
  if not CurIs('begin') then
    Fail('"begin" expected after the project name');
  Advance;

  p := FScript.Add;
  p.AssignFrom(FDefaults);
  p.Name := Unquote(nameTok);
  p.ScriptFile := ScriptDir;
  p.LineNo := CurLine;

  ParseAttributes(p);
  FinishProject(p);
end;

{ enumerate <mask> as <var> begin project ... end

  The inner project block is re-parsed once per matched file: the cursor is
  rewound to the body start and the loop variable is rebound before each pass.
  Values are expanded while parsing, so the binding is enough — no AST rewrite
  and no temporary file is involved. }
procedure TPMScriptParser.ParseEnumerate;
var
  mask, varName: TPMStr;
  files: TStringList;
  bodyStart, bodyEnd: integer;
  i: integer;
  p: TPMProject;
  nameTok: TPMStr;
  depth: integer;
  t: PTokenData;
begin
  Advance; // 'enumerate'
  mask := ResolvePath(CurText);
  Advance;
  if not CurIs('as') then
    Fail('"as" expected after the enumerate mask');
  Advance;
  varName := CurText;
  Advance;
  if varName = '' then
    Fail('enumerate needs a variable name after "as"');
  if not CurIs('begin') then
    Fail('"begin" expected after the enumerate variable');
  Advance;

  bodyStart := FIndex;
  { Find the matching 'end' so the body can be replayed per file. }
  depth := 1;
  t := CurToken;
  while t <> nil do
    begin
      if SameText(ToU(t^.Text), 'begin') then
        inc(depth)
      else if SameText(ToU(t^.Text), 'end') then
        begin
          dec(depth);
          if depth = 0 then
            break;
        end;
      inc(FIndex);
      t := CurToken;
    end;
  if t = nil then
    Fail('"end" expected to close enumerate');
  bodyEnd := FIndex;
  FIndex := bodyStart;

  files := ExpandMask(mask);
  try
    if files.Count = 0 then
      FLog.Warn('enumerate matched no file: ' + mask);
    for i := 0 to files.Count - 1 do
      begin
        FBindings.Values[varName] := PUnify(files[i]);
        FIndex := bodyStart;
        if not CurIs('project') then
          Fail('enumerate body must contain a project block');
        Advance;
        nameTok := CurText;
        if CurIs('begin') then
          nameTok := ''
        else
          Advance;
        if not CurIs('begin') then
          Fail('"begin" expected after the project name');
        Advance;
        p := FScript.Add;
        p.AssignFrom(FDefaults);
        p.Name := Unquote(nameTok);
        p.ScriptFile := ScriptDir;
        p.LineNo := CurLine;
        ParseAttributes(p);
        FinishProject(p);
      end;
  finally
    DisposeObject(files);
  end;
  FBindings.Values[varName] := '';
  FIndex := bodyEnd + 1;
end;

{ discover <dir> begin <attributes> end

  The body is parsed twice on purpose:

    * once into a probe project, to learn depth and kinds - the walk has to know
      both before it can decide what to look for;
    * once per found main source, with the project name and the folder relative
      to the discover root bound as 'project' and 'reldir', exactly the way
      enumerate replays its body.

  The source itself is not written in the body: it is the file that was found,
  which is the whole point of the statement. }
procedure TPMScriptParser.ParseDiscover;
var
  root, rel, name, ext: TPMStr;
  bodyStart, bodyEnd, depth, i: integer;
  t: PTokenData;
  probe: TPMProject;
  found: TStringList;
  p: TPMProject;

  { Collects main sources below dir.  level is the distance from the root:
    0 = the root itself.  Only the two extensions that own a project file are
    interesting here. }
  procedure Walk(const dir: TPMStr; level: integer; dst: TStringList);
  var
    sr: TSearchRec;
    sub: TPMStr;
    subs, files: TStringList;
    k: integer;
  begin
    if level > probe.AdoptDepth then
      exit;
    files := TStringList.Create;
    subs := TStringList.Create;
    try
      if FindFirst(PCombine(dir, '*'), faAnyFile, sr) = 0 then
        try
          repeat
            if (sr.Name = '.') or (sr.Name = '..') then
              continue;
            if (sr.Attr and faDirectory) <> 0 then
              subs.Add(sr.Name)
            else
              begin
                ext := LowerCase(ExtractFileExt(sr.Name));
                if (ext = '.dpr') and (potDelphi in probe.AdoptKinds) then
                  files.Add(PCombine(dir, sr.Name))
                else if (ext = '.lpr') and (potLazarus in probe.AdoptKinds) then
                  files.Add(PCombine(dir, sr.Name));
              end;
          until FindNext(sr) <> 0;
        finally
          FindClose(sr);
        end;
      { Sorted, so two runs of the same script always walk in the same order and
        a batch is reproducible. }
      files.Sort;
      for k := 0 to files.Count - 1 do
        dst.Add(files[k]);
      subs.Sort;
      for k := 0 to subs.Count - 1 do
        begin
          if DiscoverSkip(subs[k]) then
            continue;
          sub := PCombine(dir, subs[k]);
          Walk(sub, level + 1, dst);
        end;
    finally
      DisposeObject(files);
      DisposeObject(subs);
    end;
  end;

begin
  Advance; // 'discover'
  root := PUnify(ResolvePath(CurText));
  Advance;
  if not CurIs('begin') then
    Fail('"begin" expected after the discover path');
  Advance;
  if not DirectoryExists(root) then
    Fail('discover path not found: ' + PDisplay(root));

  bodyStart := FIndex;
  depth := 1;
  t := CurToken;
  while t <> nil do
    begin
      if SameText(ToU(t^.Text), 'begin') then
        inc(depth)
      else if SameText(ToU(t^.Text), 'end') then
        begin
          dec(depth);
          if depth = 0 then
            break;
        end;
      inc(FIndex);
      t := CurToken;
    end;
  if t = nil then
    Fail('"end" expected to close discover');
  bodyEnd := FIndex;

  { Pass 1: what does the body ask the walk to do?  Values are expanded with no
    project binding here, which is fine - only depth and kinds are read from
    this pass. }
  probe := TPMProject.Create;
  try
    probe.AssignFrom(FDefaults);
    FIndex := bodyStart;
    ParseAttributes(probe);

    found := TStringList.Create;
    try
      Walk(root, 0, found);
      FLog.Detail('discover: root=' + PDisplay(root) + ' depth=' +
        IntToStr(probe.AdoptDepth) + ' sources=' + IntToStr(found.Count));
      if found.Count = 0 then
        FLog.Warn('discover found no .dpr/.lpr under ' + PDisplay(root));

      for i := 0 to found.Count - 1 do
        begin
          name := ChangeFileExt(PFileName(found[i]), '');
          rel := PRelative(root, PParentDir(found[i]));
          if rel = '' then
            rel := '.';
          FBindings.Values['project'] := name;
          FBindings.Values['reldir'] := rel;

          FIndex := bodyStart;
          p := FScript.Add;
          p.AssignFrom(FDefaults);
          p.Name := name;
          p.ScriptFile := ScriptDir;
          p.LineNo := CurLine;
          p.Adopt := true;
          { kind = auto unless the body names a kind: a discovered source has not
            been described anywhere, so the form file beside it is the only
            evidence of what it is. }
          p.KindAuto := true;
          if SameText(ExtractFileExt(found[i]), '.dpr') then
            p.DelphiSource := found[i]
          else
            p.LazarusSource := found[i];
          ParseAttributes(p);
          if p.Name = '' then
            p.Name := name;
          FinishProject(p);
          AddFormUnits(p);
        end;
    finally
      DisposeObject(found);
    end;
  finally
    DisposeObject(probe);
  end;

  FBindings.Values['project'] := '';
  FBindings.Values['reldir'] := '';
  FIndex := bodyEnd + 1;
end;
procedure TPMScriptParser.ParseAttributes(p: TPMProject);
var
  attrName: TPMStr;
  key: TPMStr;
  v: TPMStr;
  pf: TPMPlatform;
  plats: TPMPlatforms;
  kinds: TPMTargets;
  list: TStringList;
  i: integer;
  ok: boolean;
  tm: TPMTesterMode;
  sawOff, sawAuto, wantD, wantL: boolean;

  { Every single-valued attribute goes through here so that the "wrong number
    of values" message is produced in one place. }
  procedure TakeSingle(out v: TPMStr);
  begin
    if list.Count <> 1 then
      Fail('attribute "' + key + '" takes exactly one value');
    v := list[0];
  end;

begin
  list := TStringList.Create;
  try
    while true do
      begin
        SkipNoise;
        if CurToken = nil then
          Fail('unexpected end of script, "end" expected');
        if CurIs('end') then
          begin
            inc(FIndex);
            exit;
          end;
        attrName := LowerCase(CurText);
        Advance; // consume the attribute name
        if not CurIsSymbol('=') then
          Fail('"=" expected after attribute "' + attrName + '"');
        Advance; // consume '='
        ReadValueList(list);
        if not CurIsSymbol(';') then
          Fail('";" expected after attribute "' + attrName + '"');
        Advance;
        key := attrName;

        if key = 'kind' then
          begin
            if list.Count <> 1 then
              Fail('attribute "kind" takes exactly one value');
            if SameText(Trim(list[0]), 'auto') then
              p.KindAuto := true
            else
              begin
                p.Kind := ProjectKindOf(list[0], ok);
                p.KindAuto := false;
                if not ok then
                  Fail('unknown kind "' + list[0] + '" (console, vcl, fmx, lcl, auto)');
              end;
          end
        else if key = 'source' then
          begin
            for i := 0 to list.Count - 1 do
              begin
                { Variables are expanded before the extension is inspected, so a
                  source value written as a variable reference works inside an
                  enumerate block. }
                v := PUnify(ExpandVars(Unquote(list[i])));
                if SameText(ExtractFileExt(v), '.dpr') then
                  p.DelphiSource := ResolvePath(v)
                else if SameText(ExtractFileExt(v), '.lpr') then
                  p.LazarusSource := ResolvePath(v)
                else
                  Fail('source must be a .dpr or .lpr file: ' + v);
              end;
          end
        else if key = 'delphi' then
          begin
            TakeSingle(key);
            v := PUnify(ExpandVars(Unquote(key)));
            if not SameText(ExtractFileExt(v), '.dpr') then
              Fail('"delphi" needs a .dpr file: ' + v);
            p.DelphiSource := ResolvePath(v);
          end
        else if key = 'lazarus' then
          begin
            TakeSingle(key);
            v := PUnify(ExpandVars(Unquote(key)));
            if not SameText(ExtractFileExt(v), '.lpr') then
              Fail('"lazarus" needs a .lpr file: ' + v);
            p.LazarusSource := ResolvePath(v);
          end
        else if (key = 'unit') or (key = 'units') then
          begin
            for i := 0 to list.Count - 1 do
              if not p.AddUnitFile(ResolvePath(list[i])) then
                Fail('bad unit path');
          end
        else if (key = 'unitpath') or (key = 'unitpaths') or (key = 'searchpath') then
          begin
            for i := 0 to list.Count - 1 do
              begin
                v := ResolvePath(list[i]);
                if v <> '' then
                  p.AddUnitPath(v);
              end;
          end
        else if (key = 'define') or (key = 'defines') then
          begin
            for i := 0 to list.Count - 1 do
              p.DefineList.Add(list[i]);
          end
        else if (key = 'requires') or (key = 'lclpackages') then
          begin
            { Extra Lazarus packages; the value is a package name, never a path,
              so it is not resolved. }
            for i := 0 to list.Count - 1 do
              if Trim(list[i]) <> '' then
                p.RequireList.Add(Trim(list[i]));
          end
        else if (key = 'output') or (key = 'outdir') then
          begin
            if list.Count <> 1 then
              Fail('attribute "output" takes exactly one value');
            p.OutputDir := ResolvePath(list[0]);
          end
        else if (key = 'intdir') or (key = 'dcuout') or (key = 'unitout') then
          begin
            if list.Count <> 1 then
              Fail('attribute "intdir" takes exactly one value');
            { Intentionally not path-resolved: Lazarus/Delphi expand
              $(...) macros inside it, so it must stay literal text. }
            p.IntDir := PUnify(ExpandVars(Unquote(list[0])));
          end
        else if key = 'icon' then
          begin
            if list.Count <> 1 then
              Fail('attribute "icon" takes exactly one value');
            p.IconFile := ResolvePath(list[0]);
          end
        else if key = 'platforms' then
          begin
            { Build into a local set first: Include() needs a variable, not a
              property. }
            plats := [];
            for i := 0 to list.Count - 1 do
              begin
                key := list[i];
                pf := PlatformOfName(key, ok);
                include(plats, pf);
                if not ok then
                  Fail('unknown platform "' + list[i] + '" (win32, win64)');
              end;
            p.Platforms := plats;
          end
        else if key = 'optimize' then
          begin
            TakeSingle(key);
            if SameText(key, 'on') then
              p.Optimize := 2
            else if SameText(key, 'off') then
              p.Optimize := 0
            else
              p.Optimize := StrToIntDef(key, -1);
            if (p.Optimize < 0) or (p.Optimize > 3) then
              Fail('optimize must be 0..3, on or off');
          end
        else if key = 'debuginfo' then
          begin
            TakeSingle(key);
            if StrToBoolDef(key, false) then
              p.DebugInfo := 1
            else
              p.DebugInfo := 0;
          end
        else if key = 'emitpaths' then
          begin
            TakeSingle(key);
            if SameText(key, 'auto') then
              p.EmitPaths := peAuto
            else if StrToBoolDef(key, true) then
              p.EmitPaths := peOn
            else
              p.EmitPaths := peOff;
          end
        else if key = 'scan' then
          begin
            { "deep" is accepted as a synonym of "on" so a script can say what it
              means without inventing a second attribute. }
            TakeSingle(key);
            if SameText(key, 'deep') then
              p.Scan := true
            else
              p.Scan := StrToBoolDef(key, false);
          end
        else if (key = 'scandepth') or (key = 'scan-depth') then
          begin
            TakeSingle(key);
            p.ScanDepth := StrToIntDef(key, -1);
            if (p.ScanDepth < 0) or (p.ScanDepth > 32) then
              Fail('scandepth must be 0..32');
          end
        else if (key = 'scanskip') or (key = 'scan-skip') then
          begin
            { Directory names that must never be entered, e.g. a vendored copy of
              an unrelated tree. }
            for i := 0 to list.Count - 1 do
              if Trim(list[i]) <> '' then
                p.SkipList.Add(Trim(list[i]));
          end
        else if (key = 'scandir') or (key = 'scan-dir') then
          begin
            TakeSingle(key);
            p.ScanDir := ResolvePath(PUnify(ExpandVars(Unquote(key))));
          end
        else if (key = 'modes') or (key = 'configs') or (key = 'buildmodes') then
          begin
            p.ModeList.Clear;
            for i := 0 to list.Count - 1 do
              if Trim(list[i]) <> '' then
                p.ModeList.Add(Trim(Unquote(list[i])));
            if p.ModeList.Count = 0 then
              Fail('"modes" needs at least one configuration name');
          end
        else if (key = 'defaultmode') or (key = 'default-mode') or
          (key = 'defaultconfig') then
          begin
            TakeSingle(key);
            p.DefaultMode := Trim(Unquote(key));
          end
        else if key = 'dpi' then
          begin
            TakeSingle(key);
            p.Dpi := LowerCase(key);
          end
        else if key = 'packages' then
          begin
            TakeSingle(key);
            if StrToBoolDef(key, false) then
              p.Packages := 1
            else
              p.Packages := 0;
          end
        else if key = 'apptype' then
          begin
            TakeSingle(key);
            if SameText(key, 'gui') then
              p.GraphicApp := 1
            else if SameText(key, 'console') then
              p.GraphicApp := 0
            else
              Fail('apptype must be console or gui');
          end
        else if key = 'tester' then
          begin
            { tester = off | on | both | delphi | lazarus
              on/auto follows the project's own compiler targets; both forces a
              Delphi and a Lazarus/FPC tester even for a unit-only project. }
            sawOff := false;
            sawAuto := false;
            wantD := false;
            wantL := false;
            for i := 0 to list.Count - 1 do
              begin
                v := LowerCase(Trim(Unquote(list[i])));
                if (v = 'off') or (v = 'none') or (v = 'no') or (v = 'false') then
                  sawOff := true
                else if (v = 'on') or (v = 'auto') or (v = 'yes') or (v = 'true') then
                  sawAuto := true
                else if (v = 'delphi') or (v = 'dpr') or (v = 'dproj') then
                  wantD := true
                else if (v = 'lazarus') or (v = 'lpr') or (v = 'lpi') or (v = 'fpc') then
                  wantL := true
                else if (v = 'both') or (v = 'all') then
                  begin
                    wantD := true;
                    wantL := true;
                  end
                else
                  Fail('tester values must be off, on, auto, both, delphi or lazarus');
              end;
            if sawOff and (sawAuto or wantD or wantL) then
              Fail('tester: off cannot be combined with other values');
            if sawAuto and (wantD or wantL) then
              Fail('tester: on/auto cannot be combined with delphi/lazarus/both');
            if sawOff then
              tm := ptmOff
            else if sawAuto then
              tm := ptmAuto
            else if wantD and wantL then
              tm := ptmBoth
            else if wantD then
              tm := ptmDelphi
            else if wantL then
              tm := ptmLazarus
            else
              Fail('tester needs at least one value: off, on, both, delphi or lazarus');
            p.Testers := tm;
          end
        else if (key = 'testerdir') or (key = 'tester-dir') then
          begin
            TakeSingle(key);
            v := Trim(Unquote(ExpandVars(key)));
            if v = '' then
              p.TesterDir := ''
            else
              p.TesterDir := ResolvePath(PUnify(v));
          end
        else if (key = 'testername') or (key = 'tester-name') then
          begin
            TakeSingle(key);
            v := Trim(Unquote(ExpandVars(key)));
            if v = '' then
              v := 'tester';
            if (Pos('\', v) > 0) or (Pos('/', v) > 0) or (Pos(':', v) > 0) then
              Fail('testername must be a plain file name without path separators');
            p.TesterName := v;
          end
        else if (key = 'depth') or (key = 'discoverdepth') then
          begin
            { Only 'discover' looks at this, but accepting it anywhere costs
              nothing and lets a defaults block set the default for every find. }
            TakeSingle(key);
            p.AdoptDepth := StrToIntDef(key, -1);
            if (p.AdoptDepth < 0) or (p.AdoptDepth > 32) then
              Fail('depth must be 0..32');
          end
        else if key = 'kinds' then
          begin
            kinds := [];
            for i := 0 to list.Count - 1 do
              begin
                v := LowerCase(Trim(Unquote(list[i])));
                if (v = 'lpi') or (v = 'lazarus') then
                  include(kinds, potLazarus)
                else if (v = 'dproj') or (v = 'delphi') then
                  include(kinds, potDelphi)
                else if (v = 'auto') or (v = 'both') or (v = 'all') then
                  kinds := [potDelphi, potLazarus]
                else
                  Fail('kinds values must be lpi, dproj, both or auto');
              end;
            if kinds = [] then
              Fail('kinds needs at least one value (lpi, dproj, both, auto)');
            p.AdoptKinds := kinds;
          end
        else if (key = 'missing') or (key = 'whenmissing') then
          begin
            TakeSingle(key);
            if SameText(key, 'skip') or SameText(key, 'off') or
              SameText(key, 'no') then
              p.AdoptGenerate := false
            else if SameText(key, 'generate') or SameText(key, 'on') or
              SameText(key, 'yes') then
              p.AdoptGenerate := true
            else
              Fail('missing must be generate or skip');
          end
        else if (key = 'existing') or (key = 'whenexisting') then
          begin
            TakeSingle(key);
            if SameText(key, 'correct') or SameText(key, 'fix') then
              p.AdoptExisting := aexCorrect
            else if SameText(key, 'keep') or SameText(key, 'none') then
              p.AdoptExisting := aexKeep
            else if SameText(key, 'replace') or SameText(key, 'overwrite') then
              p.AdoptExisting := aexReplace
            else
              Fail('existing must be correct, keep or replace');
          end
        else
          Fail('unknown attribute "' + key + '"');
      end;
  finally
    DisposeObject(list);
  end;
end;

procedure TPMScriptParser.FinishProject(p: TPMProject);
var
  t: TPMTargets;
  i: integer;
  scanRoot: TPMStr;
  modeFound: boolean;
begin
  { kind = auto has to be resolved before the kind/source compatibility checks
    below, otherwise a discovered .lpr that owns a form would be rejected as a
    console project that asks for a .lpi. }
  if p.KindAuto then
    p.Kind := AutoKindOf(p);
  t := p.Targets;
  if (t = []) and (p.TesterTargets = []) then
    Fail('project "' + p.Name + '" has no source (.dpr or .lpr) and tester = off');
  { Tester files are projects of their own: a Delphi tester on an LCL project
    is just as invalid as a normal .dproj on one.  Validate the union. }
  t := t + p.TesterTargets;

  if p.Name = '' then
    begin
      { Derive the name from whichever source exists; the two must agree. }
      if p.DelphiSource <> '' then
        p.Name := ChangeFileExt(PFileName(p.DelphiSource), '')
      else if p.LazarusSource <> '' then
        p.Name := ChangeFileExt(PFileName(p.LazarusSource), '');
      if p.Name = '' then
        Fail('a project without a .dpr/.lpr source needs an explicit project name');
    end;

  if (potLazarus in t) and (p.Kind in [ppkVCL, ppkFMX]) then
    Fail('project "' + p.Name + '" asks for a .lpi but kind is ' +
      ProjectKindNames[p.Kind] + '; FPC only builds console or lcl');
  if (potDelphi in t) and (p.Kind = ppkLCL) then
    Fail('project "' + p.Name + '" asks for a .dproj but kind is lcl');

  { The GUI decision defaults from the kind, the script may override. }
  if p.GraphicApp < 0 then
    if p.Kind = ppkConsole then
      p.GraphicApp := 0
    else
      p.GraphicApp := 1;

  { A configuration name that is not in the list would produce a project file
    announcing a mode whose option block never appears, so it is rejected here
    instead of at build time. }
  modeFound := false;
  for i := 0 to p.ModeCount - 1 do
    if SameText(p.Modes[i], p.DefaultMode) then
      modeFound := true;
  if not modeFound then
    Fail('defaultmode "' + p.DefaultMode + '" is not one of the declared modes');

  if p.Scan then
    begin
      { The scan must work for a Lazarus-only project too: taking the directory
        from the .dpr alone left the root empty and silently collected nothing. }
      scanRoot := p.ScanDir;
      if scanRoot = '' then
        if p.DelphiSource <> '' then
          scanRoot := PParentDir(p.DelphiSource)
        else if p.LazarusSource <> '' then
          scanRoot := PParentDir(p.LazarusSource)
        else
          scanRoot := p.ScriptFile;
      if scanRoot <> '' then
        CollectScanUnits(p, scanRoot);
    end;

  if (p.TesterTargets <> []) and (p.UnitCount = 0) then
    Fail('project "' + p.Name + '" requests tester but has no units; ' +
      'add unit = ''...'' or scan = on');
  FLog.Detail('project "' + p.Name + '" parsed, units=' + IntToStr(p.UnitCount) +
    ' unitpaths=' + IntToStr(p.UnitPathCount) + ' modes=' + IntToStr(p.ModeCount));
end;

function TPMScriptParser.DiscoverSkip(const dirName: TPMStr): boolean;
begin
  { Same noise list the scan uses, minus the script supplied one (the discover
    body is parsed after the walk).  A generated build\ or bin\ directory must
    never be walked into: the sources there are copies. }
  Result := SameText(dirName, '.git') or SameText(dirName, '.svn') or
    SameText(dirName, '.hg') or SameText(dirName, '__history') or
    SameText(dirName, '__recovery') or SameText(dirName, 'dcu') or
    SameText(dirName, 'build') or SameText(dirName, 'bin') or
    SameText(dirName, 'backup') or SameText(dirName, '.idea') or
    SameText(dirName, '__pycache__');
end;

{ True when the directory holds at least one file with the given extension. }
function FormFileIn(const dir, ext: TPMStr): boolean;
var
  sr: TSearchRec;
begin
  Result := false;
  if not DirectoryExists(dir) then
    exit;
  if FindFirst(PCombine(dir, '*'), faAnyFile, sr) = 0 then
    begin
      try
        repeat
          if (sr.Attr and faDirectory) = 0 then
            if SameText(ExtractFileExt(sr.Name), ext) then
              begin
                Result := true;
                break;
              end;
        until FindNext(sr) <> 0;
      finally
        FindClose(sr);
      end;
    end;
end;

{ The form file decides the kind: a .lpr next to a .lfm is an LCL program, a
  .dpr next to a .fmx is FireMonkey, one next to a .dfm is VCL, and a source
  with no form at all is a console program.  Nothing is guessed beyond that.

  The form is looked up twice: first beside the program (foo.lpr + foo.lfm, the
  shape this tool generates), then anywhere in the folder, because a real
  Lazarus project names the form after its UNIT - foo.lpr + UMain.pas +
  umain.lfm - and the first lookup alone classified every such project as a
  console program. }
function TPMScriptParser.AutoKindOf(p: TPMProject): TPMProjectKind;
var
  src, dir: TPMStr;
begin
  Result := ppkConsole;
  if p.LazarusSource <> '' then
    begin
      src := p.LazarusSource;
      dir := PParentDir(src);
      if SysUtils.FileExists(PSwapExt(src, '.lfm')) or FormFileIn(dir, '.lfm') then
        Result := ppkLCL;
      exit;
    end;
  if p.DelphiSource <> '' then
    begin
      src := p.DelphiSource;
      dir := PParentDir(src);
      if SysUtils.FileExists(PSwapExt(src, '.fmx')) or FormFileIn(dir, '.fmx') then
        Result := ppkFMX
      else if SysUtils.FileExists(PSwapExt(src, '.dfm')) or FormFileIn(dir, '.dfm') then
        Result := ppkVCL
      else
        Result := ppkConsole;
    end;
end;
{ Registers the unit that owns each form of a discovered project: foo.lpr +
  uMain.pas + umain.lfm is the shape every Lazarus/VCL project has, and the
  script says nothing about it because the folder is the only evidence. }
procedure TPMScriptParser.AddFormUnits(p: TPMProject);
var
  dir, ext, pasFile: TPMStr;
  sr: TSearchRec;
begin
  case p.Kind of
    ppkLCL: ext := '.lfm';
    ppkVCL: ext := '.dfm';
    ppkFMX: ext := '.fmx';
  else
    exit;
  end;
  if p.DelphiSource <> '' then
    dir := PParentDir(p.DelphiSource)
  else
    dir := PParentDir(p.LazarusSource);
  if not DirectoryExists(dir) then
    exit;
  if FindFirst(PCombine(dir, '*'), faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Attr and faDirectory) = 0 then
          if SameText(ExtractFileExt(sr.Name), ext) then
            begin
              pasFile := PCombine(dir, ChangeFileExt(sr.Name, '.pas'));
              if SysUtils.FileExists(pasFile) then
                begin
                  p.AddUnitFile(pasFile);
                  FLog.Detail('discover: form unit ' + PDisplay(pasFile));
                end;
            end;
      until FindNext(sr) <> 0;
    finally
      FindClose(sr);
    end;
end;
function TPMScriptParser.ScanSkipName(p: TPMProject; const dirName: TPMStr): boolean;
var
  i: integer;
begin
  { Names that are never source: version control, IDE history, build output.
    They are cheap to skip and expensive to walk when a library is large. }
  Result := true;
  if SameText(dirName, '.git') or SameText(dirName, '.svn') or
    SameText(dirName, '.hg') or SameText(dirName, '__history') or
    SameText(dirName, '__recovery') or SameText(dirName, 'dcu') or
    SameText(dirName, 'build') or SameText(dirName, 'bin') or
    SameText(dirName, 'backup') or SameText(dirName, '.idea') then
    exit;
  for i := 0 to p.SkipList.Count - 1 do
    if SameText(p.SkipList[i], dirName) then
      exit;
  Result := false;
end;

procedure TPMScriptParser.CollectScanUnits(p: TPMProject; const dir: TPMStr);
var
  seenUnits: integer;
  seenDirs: integer;

  { Walks one directory.  Returns the number of unit files found below it.
    Only the scan root contributes project units: everything deeper is a
    library directory, and what a library needs is a search path entry, not a
    five hundred entry file list in the project. }
  function Walk(const d: TPMStr; level: integer; isRoot: boolean): integer;
  var
    sr: TSearchRec;
    sub, name: TPMStr;
    files, subs: TStringList;
    i, found: integer;
  begin
    Result := 0;
    files := TStringList.Create;
    subs := TStringList.Create;
    try
      if FindFirst(PCombine(d, '*'), faAnyFile, sr) = 0 then
        try
          repeat
            name := sr.Name;
            if (name = '.') or (name = '..') then
              continue;
            if (sr.Attr and faDirectory) <> 0 then
              subs.Add(name)
            else if SameText(ExtractFileExt(name), '.pas') or
              SameText(ExtractFileExt(name), '.pp') then
              files.Add(PCombine(d, name));
          until FindNext(sr) <> 0;
        finally
          FindClose(sr);
        end;

      found := files.Count;
      Result := found;
      if found > 0 then
        begin
          inc(seenDirs);
          inc(seenUnits, found);
          if isRoot then
            for i := 0 to files.Count - 1 do
              p.AddUnitFile(files[i])
          else
            { A directory that owns at least one unit is what the compiler has
              to search; this is the whole point of the recursive scan. }
            p.AddUnitPath(d);
        end;

      if level >= p.ScanDepth then
        exit;
      for i := 0 to subs.Count - 1 do
        begin
          if ScanSkipName(p, subs[i]) then
            continue;
          sub := PCombine(d, subs[i]);
          Result := Result + Walk(sub, level + 1, false);
        end;
    finally
      DisposeObject(files);
      DisposeObject(subs);
    end;
  end;

begin
  if Trim(dir) = '' then
    begin
      FLog.Warn('scan requested but the scan root is empty, nothing collected');
      exit;
    end;
  if not DirectoryExists(PUnify(dir)) then
    begin
      FLog.Warn('scan root does not exist: ' + dir);
      exit;
    end;
  seenUnits := 0;
  seenDirs := 0;
  Walk(PUnify(dir), 0, true);
  FLog.Detail('scan: root=' + PDisplay(dir) + ' depth=' + IntToStr(p.ScanDepth) +
    ' dirs=' + IntToStr(seenDirs) + ' units=' + IntToStr(seenUnits) +
    ' searchpaths=' + IntToStr(p.UnitPathCount));
end;

end.
