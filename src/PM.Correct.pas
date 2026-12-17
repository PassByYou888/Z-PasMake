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
unit PM.Correct;

{ ============================================================================
  pascal_make_tool - correcting a project file that already exists.

  A 'discover' block meets two kinds of directories: ones where the project
  file is missing (the writers generate it) and ones where it is already there.
  For the second kind the file must not be thrown away - it may carry icons,
  version info, packages and units the script knows nothing about - so only the
  parts the script owns are replaced:

      .lpi    ProjectOptions/PathDelim
              ProjectOptions/CompilerOptions      (whole subtree)
              ProjectOptions/BuildModes          (whole subtree)
              ProjectOptions/Units               (missing entries appended)
              ProjectOptions/RequiredPackages    (missing entries appended)

      .dproj  the DCC_* leaves and AppType in every PropertyGroup the generator
              also writes, matched by the group Condition so Debug and Release
              keep their own value

  Values are never re-invented here: the caller hands over the text the
  generator would have written (PM.Gen.LPi.TextOf / PM.Gen.DProj.TextOf) and
  this unit copies nodes out of it.  One definition of "what the values are",
  two consumers, no drift between a generated file and a corrected one.

  Everything works on the text with a small XML scanner, so anything this unit
  does not recognise is returned unchanged instead of being flattened into a
  canonical form nobody asked for.

  No TStringList is used anywhere: TPMStr is UnicodeString and TStringList is
  an AnsiString container, so a project living in a directory with a non-ASCII
  name would lose characters on the way through.  Paths keep their identity.
  ============================================================================ }

{$DEFINE FPC_DELPHI_MODE}
{$I PM.Define.inc}

interface

uses
  SysUtils, Classes,
  PM.Core, PM.PascalStrings, PM.Status,
  PM.Common;

const
  { Both project formats are consumed on Windows; the writers emit CRLF and so
    does everything this unit inserts. }
  PMCrLf = #13#10;

{ Returns 'existing' with the owned parts replaced by the ones from 'desired'.
  edits counts the places that really changed; 0 means the file is already
  correct and must not be rewritten. }
function CorrectLpiText(const existing, desired: TPMStr; out edits: integer): TPMStr;
function CorrectDProjText(const existing, desired: TPMStr; out edits: integer): TPMStr;

implementation

type
  TPMXmlNode = record
    Name: TPMStr;
    Attrs: TPMStr;      // raw text between the name and the closing '>'
    StartPos: integer;  // index of '<'
    BodyPos: integer;   // index just after '>' of the opening tag
    EndPos: integer;    // index just after '>' of the closing tag (or of '/>')
    SelfClosed: boolean;
    Parent: integer;    // -1 for a root element
  end;

  TPMXmlNodes = array of TPMXmlNode;
  TPMStrArr = array of TPMStr;

{ ---------------------------------------------------------------------------
  string helpers that keep the Unicode payload intact
  --------------------------------------------------------------------------- }

{ Folds only A..Z.  Element names, attribute names and the words in a condition
  are ASCII, so comparing folded copies is enough for matching while the values
  themselves stay untouched. }
function AsciiLower(const s: TPMStr): TPMStr;
var
  i: integer;
begin
  Result := s;
  for i := 1 to Length(Result) do
    if (Result[i] >= 'A') and (Result[i] <= 'Z') then
      Result[i] := Chr(Ord(Result[i]) + 32);
end;

function SameTextA(const a, b: TPMStr): boolean;
begin
  if Length(a) <> Length(b) then
    exit(false);
  Result := AsciiLower(a) = AsciiLower(b);
end;

function SplitBy(const s: TPMStr; delim: char): TPMStrArr;
var
  i, start, n: integer;
begin
  Result := nil;
  SetLength(Result, 0);
  n := Length(s);
  start := 1;
  i := 1;
  while i <= n + 1 do
    begin
      if (i > n) or (s[i] = delim) then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := Copy(s, start, i - start);
          start := i + 1;
        end;
      inc(i);
    end;
end;

function KeyIndex(const arr: TPMStrArr; const key: TPMStr): integer;
var
  i: integer;
begin
  Result := -1;
  for i := 0 to High(arr) do
    if SameTextA(arr[i], key) then
      exit(i);
end;

procedure AddKey(var arr: TPMStrArr; const key: TPMStr);
begin
  SetLength(arr, Length(arr) + 1);
  arr[High(arr)] := key;
end;

function StringOfSpaces(n: integer): TPMStr;
var
  i: integer;
begin
  Result := '';
  if n <= 0 then
    exit;
  SetLength(Result, n);
  for i := 1 to n do
    Result[i] := ' ';
end;

{ ---------------------------------------------------------------------------
  scanner
  --------------------------------------------------------------------------- }

{ Fills nodes in document order.  False means an unterminated tag was found and
  every caller then leaves the file alone. }
function ScanXml(const text: TPMStr; out nodes: TPMXmlNodes): boolean;
var
  i, len, close, stackTop, nameEnd: integer;
  name, attrs, quoteCh: TPMStr;
  stack: array of integer;
  isClose, selfClosed: boolean;
begin
  Result := false;
  SetLength(nodes, 0);
  SetLength(stack, 0);
  stackTop := -1;
  len := Length(text);
  i := 1;
  while i <= len do
    begin
      if text[i] <> '<' then
        begin
          inc(i);
          continue;
        end;

      if Copy(text, i, 4) = '<!--' then
        begin
          close := Pos('-->', Copy(text, i, len - i + 1));
          if close = 0 then
            exit;
          inc(i, close + 2);
          continue;
        end;
      if Copy(text, i, 9) = '<![CDATA[' then
        begin
          close := Pos(']]>', Copy(text, i, len - i + 1));
          if close = 0 then
            exit;
          inc(i, close + 2);
          continue;
        end;
      if Copy(text, i, 2) = '<?' then
        begin
          close := Pos('?>', Copy(text, i, len - i + 1));
          if close = 0 then
            exit;
          inc(i, close + 1);
          continue;
        end;

      isClose := (i + 1 <= len) and (text[i + 1] = '/');

      { end of this tag; a quoted value may legally contain '>' }
      close := i + 1;
      while close <= len do
        begin
          if (text[close] = '"') or (text[close] = '''') then
            begin
              quoteCh := text[close];
              inc(close);
              while (close <= len) and (text[close] <> quoteCh) do
                inc(close);
              inc(close);
              continue;
            end;
          if text[close] = '>' then
            break;
          inc(close);
        end;
      if close > len then
        exit;

      if isClose then
        begin
          if stackTop >= 0 then
            begin
              nodes[stack[stackTop]].EndPos := close + 1;
              dec(stackTop);
            end;
          i := close + 1;
          continue;
        end;

      selfClosed := text[close - 1] = '/';
      nameEnd := Pos(' ', Copy(text, i + 1, close - i - 1));
      if nameEnd = 0 then
        begin
          name := Copy(text, i + 1, close - i - 1);
          attrs := '';
        end
      else
        begin
          name := Copy(text, i + 1, nameEnd - 1);
          attrs := Trim(Copy(text, i + 1 + nameEnd, close - i - nameEnd));
        end;
      while (attrs <> '') and (attrs[Length(attrs)] = '/') do
        SetLength(attrs, Length(attrs) - 1);
      attrs := Trim(attrs);
      { "<BuildModes/>" has no attribute at all, so the name came out as
        "BuildModes/" and every path lookup missed it. }
      if (name <> '') and (name[Length(name)] = '/') then
        SetLength(name, Length(name) - 1);
      if name = '' then
        exit;

      SetLength(nodes, Length(nodes) + 1);
      nodes[High(nodes)].Name := name;
      nodes[High(nodes)].Attrs := attrs;
      nodes[High(nodes)].StartPos := i;
      nodes[High(nodes)].BodyPos := close + 1;
      nodes[High(nodes)].EndPos := close + 1;
      nodes[High(nodes)].SelfClosed := selfClosed;
      if stackTop >= 0 then
        nodes[High(nodes)].Parent := stack[stackTop]
      else
        nodes[High(nodes)].Parent := -1;

      if not selfClosed then
        begin
          inc(stackTop);
          if stackTop >= Length(stack) then
            SetLength(stack, stackTop + 16);
          stack[stackTop] := High(nodes);
        end;
      i := close + 1;
    end;
  Result := true;
end;

function AttrOf(const attrs, attrName: TPMStr): TPMStr;
var
  p, q: integer;
  folded: TPMStr;
begin
  Result := '';
  folded := AsciiLower(attrs);
  p := Pos(AsciiLower(attrName) + '=', folded);
  if p = 0 then
    exit;
  p := p + Length(attrName) + 1;
  if (p > Length(attrs)) or ((attrs[p] <> '"') and (attrs[p] <> '''')) then
    exit;
  q := Pos(attrs[p], Copy(attrs, p + 1, MaxInt));
  if q = 0 then
    exit;
  Result := Copy(attrs, p + 1, q - 1);
end;

{ Walks a slash separated element path from the document roots. -1 = absent. }
function FindPath(const nodes: TPMXmlNodes; const path: TPMStr): integer;
var
  parts: TPMStrArr;
  i, k, cur: integer;
  found: boolean;
begin
  Result := -1;
  parts := SplitBy(path, '/');
  if Length(parts) = 0 then
    exit;
  cur := -2; // "the document" itself
  for i := 0 to High(parts) do
    begin
      found := false;
      for k := 0 to High(nodes) do
        begin
          if cur = -2 then
            begin
              if nodes[k].Parent <> -1 then
                continue;
            end
          else if nodes[k].Parent <> cur then
            continue;
          if not SameTextA(nodes[k].Name, parts[i]) then
            continue;
          cur := k;
          found := true;
          break;
        end;
      if not found then
        exit;
    end;
  Result := cur;
end;

function HasPath(const text, path: TPMStr): boolean;
var
  nodes: TPMXmlNodes;
begin
  Result := ScanXml(text, nodes) and (FindPath(nodes, path) >= 0);
end;

function LineIndentOf(const text: TPMStr; pos: integer): integer;
var
  i: integer;
begin
  Result := 0;
  i := pos - 1;
  while (i >= 1) and (text[i] <> #10) do
    dec(i);
  inc(i);
  while (i < pos) and ((text[i] = ' ') or (text[i] = #9)) do
    begin
      inc(Result);
      inc(i);
    end;
end;

{ Shifts every line but the first by delta columns, so a subtree copied out of
  one file keeps the indentation of the file it lands in.  Cosmetic: XML does
  not care, but a file a human opens should not look spliced. }
function ReindentBlock(const block: TPMStr; delta: integer): TPMStr;
var
  n, i, lineStart, lineEnd, cut: integer;
  res, line: TPMStr;
begin
  if delta = 0 then
    exit(block);
  res := '';
  n := Length(block);
  { the first line keeps its own indentation, the caller places it }
  i := 1;
  while (i <= n) and (block[i] <> #10) do
    inc(i);
  res := Copy(block, 1, i - 1);
  while i <= n do
    begin
      lineStart := i + 1;
      lineEnd := lineStart;
      while (lineEnd <= n) and (block[lineEnd] <> #10) do
        inc(lineEnd);
      line := Copy(block, lineStart, lineEnd - lineStart);
      if delta > 0 then
        res := res + #10 + StringOfSpaces(delta) + line
      else
        begin
          cut := 0;
          while (cut < -delta) and (cut < Length(line)) and (line[cut + 1] = ' ') do
            inc(cut);
          res := res + #10 + Copy(line, cut + 1, MaxInt);
        end;
      i := lineEnd;
    end;
  Result := res;
end;

function ReplaceRange(const text: TPMStr; fromPos, toPos: integer;
  const withText: TPMStr): TPMStr;
begin
  Result := Copy(text, 1, fromPos - 1) + withText + Copy(text, toPos, MaxInt);
end;

function NodeText(const text: TPMStr; const node: TPMXmlNode): TPMStr;
begin
  Result := Copy(text, node.StartPos, node.EndPos - node.StartPos);
end;

{ Indentation used by the existing children of a container.  A .lpi written by
  Lazarus uses four columns per level, the generator uses four as well, but a
  file that came from an older tool may not - so the file itself is the source
  of truth, never a constant. }
function ChildIndentOf(const text, containerPath: TPMStr): integer;
var
  nodes: TPMXmlNodes;
  di, i: integer;
begin
  Result := 0;
  if not ScanXml(text, nodes) then
    exit;
  di := FindPath(nodes, containerPath);
  if di < 0 then
    exit;
  for i := 0 to High(nodes) do
    if nodes[i].Parent = di then
      exit(LineIndentOf(text, nodes[i].StartPos));
  Result := LineIndentOf(text, nodes[di].StartPos) + 4;
end;

{ Index of the '</name>' of a node, i.e. where its children go. }
function CloseTagPos(const text: TPMStr; const node: TPMXmlNode): integer;
begin
  Result := node.EndPos - (Length(node.Name) + 3);
  if Result < node.BodyPos then
    Result := -1;
end;

function InnerText(const text: TPMStr; const node: TPMXmlNode): TPMStr;
var
  stop: integer;
begin
  stop := CloseTagPos(text, node);
  if stop < 0 then
    exit('');
  Result := Copy(text, node.BodyPos, stop - node.BodyPos);
end;

{ Replaces the subtree at path in work with the subtree at the same path of
  sourceText, reindented.  One edit, and only when the text really differs. }
function ReplaceSubtree(const sourceText: TPMStr; const path: TPMStr;
  var work: TPMStr; var edits: integer): boolean;
var
  srcNodes, dstNodes: TPMXmlNodes;
  si, di: integer;
  block: TPMStr;
begin
  Result := false;
  if not ScanXml(sourceText, srcNodes) then
    exit;
  if not ScanXml(work, dstNodes) then
    exit;
  si := FindPath(srcNodes, path);
  di := FindPath(dstNodes, path);
  if (si < 0) or (di < 0) then
    exit;
  block := NodeText(sourceText, srcNodes[si]);
  { The shift has to happen BEFORE the comparison.  A file written by another
    tool indents differently, so the raw block from the generator never matches
    it; comparing first made every run rewrite the same bytes again (edits > 0,
    file unchanged), which is worse than useless: it touches the timestamp of a
    file the user is editing. }
  block := ReindentBlock(block,
    LineIndentOf(work, dstNodes[di].StartPos) - LineIndentOf(sourceText, srcNodes[si].StartPos));
  if block = NodeText(work, dstNodes[di]) then
    exit;
  work := ReplaceRange(work, dstNodes[di].StartPos, dstNodes[di].EndPos, block);
  inc(edits);
  Result := true;
end;

{ Appends the subtree that starts at srcNodes[srcIdx] as the last child of the
  node at containerPath.  Used when the target file has no such block at all
  (.lpi files written by older tools have no BuildModes).

  Two indentation facts have to be honoured:
    - the copied lines carry the indentation of the file they came from, so
      shift them by (child indent - their original indent);
    - the insertion point is the closing tag, which sits one step to the left,
      so the first line needs padding to reach the child indent. }
function InsertChildNode(const sourceText: TPMStr; const srcNodes: TPMXmlNodes;
  srcIdx: integer; const containerPath: TPMStr;
  var work: TPMStr; var edits: integer): boolean;
var
  dstNodes: TPMXmlNodes;
  di, at, childIndent, closeIndent, pad: integer;
  block: TPMStr;
begin
  Result := false;
  if not ScanXml(work, dstNodes) then
    exit;
  di := FindPath(dstNodes, containerPath);
  if di < 0 then
    exit;
  at := CloseTagPos(work, dstNodes[di]);
  if at < 0 then
    exit;

  childIndent := ChildIndentOf(work, containerPath);
  if childIndent <= LineIndentOf(work, dstNodes[di].StartPos) then
    childIndent := LineIndentOf(work, dstNodes[di].StartPos) + 4;
  closeIndent := LineIndentOf(work, at);
  pad := childIndent - closeIndent;
  if pad < 0 then
    pad := 0;

  block := ReindentBlock(NodeText(sourceText, srcNodes[srcIdx]),
    childIndent - LineIndentOf(sourceText, srcNodes[srcIdx].StartPos));
  { the trailing spaces belong to the closing tag, which must not move }
  work := ReplaceRange(work, at, at,
    StringOfSpaces(pad) + block + PMCrLf + StringOfSpaces(closeIndent));
  inc(edits);
  Result := true;
end;

{ Identity of one child element of a .lpi container.  The name is not on the
  child itself: a unit is
      <Unit><Filename Value="hello.lpr"/><IsPartOfProject Value="True"/></Unit>
  and a required package is
      <Item><PackageName Value="LCL"/></Item>
  so the identity lives one level down.  Reading only the child's own attributes
  made every merge append the same unit again on every run. }
function ChildKeyOf(const nodes: TPMXmlNodes; idx: integer): TPMStr;
var
  j: integer;
  v: TPMStr;
begin
  Result := AttrOf(nodes[idx].Attrs, 'Value');
  if Result <> '' then
    exit;
  for j := 0 to High(nodes) do
    begin
      if nodes[j].Parent <> idx then
        continue;
      if not (SameTextA(nodes[j].Name, 'Filename') or SameTextA(nodes[j].Name, 'PackageName')) then
        continue;
      v := AttrOf(nodes[j].Attrs, 'Value');
      if v <> '' then
        exit(v);
    end;
  Result := '';
end;

function ChildKeys(const text, containerPath: TPMStr): TPMStrArr;
var
  nodes: TPMXmlNodes;
  base, i: integer;
begin
  Result := nil;
  SetLength(Result, 0);
  if not ScanXml(text, nodes) then
    exit;
  base := FindPath(nodes, containerPath);
  if base < 0 then
    exit;
  for i := 0 to High(nodes) do
    if nodes[i].Parent = base then
      AddKey(Result, ChildKeyOf(nodes, i));
end;

{ Appends every child of the source container that the target does not have.
  Nothing is removed: a unit the script did not scan is still a unit the
  project needs. }
function MergeChildren(const sourceText, containerPath: TPMStr;
  var work: TPMStr; var edits: integer): boolean;
var
  srcNodes, dstNodes: TPMXmlNodes;
  sb, db, i, indent, at, added, pad: integer;
  have: TPMStrArr;
  key, block, all: TPMStr;
begin
  Result := false;
  if not ScanXml(sourceText, srcNodes) then
    exit;
  if not ScanXml(work, dstNodes) then
    exit;
  sb := FindPath(srcNodes, containerPath);
  db := FindPath(dstNodes, containerPath);
  if (sb < 0) or (db < 0) then
    exit;
  have := ChildKeys(work, containerPath);
  indent := ChildIndentOf(work, containerPath);
  if indent <= LineIndentOf(work, dstNodes[db].StartPos) then
    indent := LineIndentOf(work, dstNodes[db].StartPos) + 4;
  at := CloseTagPos(work, dstNodes[db]);
  if at < 0 then
    exit;
  all := '';
  added := 0;
  for i := 0 to High(srcNodes) do
    begin
      if srcNodes[i].Parent <> sb then
        continue;
      key := ChildKeyOf(srcNodes, i);
      if (key <> '') and (KeyIndex(have, key) >= 0) then
        continue;
      block := ReindentBlock(NodeText(sourceText, srcNodes[i]),
        indent - LineIndentOf(sourceText, srcNodes[i].StartPos));
      if added = 0 then
        begin
          { the first child is placed at the closing tag, so it needs the pad }
          pad := indent - LineIndentOf(work, at);
          if pad > 0 then
            block := StringOfSpaces(pad) + block;
        end;
      all := all + block + PMCrLf + StringOfSpaces(indent);
      AddKey(have, key);
      inc(added);
    end;
  if added > 0 then
    begin
      { the run ends at the closing tag, so the last set of spaces is the one
        the closing tag sits on }
      pad := indent - LineIndentOf(work, at);
      if pad > 0 then
        all := Copy(all, 1, Length(all) - pad) + StringOfSpaces(LineIndentOf(work, at));
      work := ReplaceRange(work, at, at, all);
      inc(edits, added);
      Result := true;
    end;
end;

{ ---------------------------------------------------------------------------
  .lpi
  --------------------------------------------------------------------------- }

{ ProjectOptions/PathDelim tells Lazarus how to read every relative path in the
  file, so a stale value breaks the build without a message.  Fixed first. }
function FixLpiPathDelim(const desired: TPMStr; var work: TPMStr;
  var edits: integer): boolean;
var
  sn, dn: TPMXmlNodes;
  si, ti, indent: integer;
  value: TPMStr;
begin
  Result := false;
  if not ScanXml(desired, sn) then
    exit;
  if not ScanXml(work, dn) then
    exit;
  si := FindPath(sn, 'CONFIG/ProjectOptions/PathDelim');
  if si < 0 then
    exit;
  value := AttrOf(sn[si].Attrs, 'Value');
  ti := FindPath(dn, 'CONFIG/ProjectOptions/PathDelim');
  if ti >= 0 then
    begin
      if AttrOf(dn[ti].Attrs, 'Value') = value then
        exit;
      work := ReplaceRange(work, dn[ti].StartPos, dn[ti].EndPos,
        '<PathDelim Value="' + value + '"/>');
      inc(edits);
      exit(true);
    end;
  ti := FindPath(dn, 'CONFIG/ProjectOptions');
  if ti < 0 then
    exit;
  indent := ChildIndentOf(work, 'CONFIG/ProjectOptions');
  if indent <= LineIndentOf(work, dn[ti].StartPos) then
    indent := LineIndentOf(work, dn[ti].StartPos) + 4;
  work := ReplaceRange(work, dn[ti].BodyPos, dn[ti].BodyPos,
    PMCrLf + StringOfSpaces(indent) + '<PathDelim Value="' + value + '"/>');
  inc(edits);
  Result := true;
end;

function CorrectLpiText(const existing, desired: TPMStr; out edits: integer): TPMStr;
var
  sn: TPMXmlNodes;
  si: integer;
begin
  edits := 0;
  Result := existing;

  FixLpiPathDelim(desired, Result, edits);
  { The generator writes <CompilerOptions> as a child of <CONFIG>, which is the
    shape Lazarus itself uses for the shared options; the per mode blocks live
    inside BuildModes.  A file written by another tool sometimes nests it under
    ProjectOptions, so both places are tried and the one that is absent is a
    no-op. }
  ReplaceSubtree(desired, 'CONFIG/CompilerOptions', Result, edits);
  ReplaceSubtree(desired, 'CONFIG/ProjectOptions/CompilerOptions', Result, edits);

  { The script defines which build configurations exist, so the whole block is
    script property.  A file written by an older generator has no BuildModes at
    all, in which case the block is inserted. }
  if HasPath(Result, 'CONFIG/ProjectOptions/BuildModes') then
    ReplaceSubtree(desired, 'CONFIG/ProjectOptions/BuildModes', Result, edits)
  else if ScanXml(desired, sn) then
    begin
      si := FindPath(sn, 'CONFIG/ProjectOptions/BuildModes');
      if si >= 0 then
        InsertChildNode(desired, sn, si, 'CONFIG/ProjectOptions', Result, edits);
    end;

  MergeChildren(desired, 'CONFIG/ProjectOptions/Units', Result, edits);
  MergeChildren(desired, 'CONFIG/ProjectOptions/RequiredPackages', Result, edits);
end;

{ ---------------------------------------------------------------------------
  .dproj
  --------------------------------------------------------------------------- }

const
  OwnedDProjNode: array [0 .. 9] of TPMStr = (
    'DCC_UnitSearchPath', 'DCC_DcuOutput', 'DCC_ExeOutput', 'DCC_Namespace',
    'DCC_Define', 'DCC_UsePackage', 'DCC_Optimize', 'DCC_DebugInfoInExe',
    'DCC_SymbolReferenceInfo', 'AppType');

function IsOwnedName(const name: TPMStr): boolean;
var
  i: integer;
begin
  Result := false;
  for i := Low(OwnedDProjNode) to High(OwnedDProjNode) do
    if SameTextA(name, OwnedDProjNode[i]) then
      exit(true);
end;

{ key = "<Condition of the enclosing PropertyGroup>|<node name>" }
function GroupKey(const nodes: TPMXmlNodes; idx: integer): TPMStr;
var
  p: integer;
begin
  p := nodes[idx].Parent;
  if p < 0 then
    exit('|' + nodes[idx].Name);
  Result := AttrOf(nodes[p].Attrs, 'Condition') + '|' + nodes[idx].Name;
end;

{ Puts a leaf into the PropertyGroup that carries the given Condition.  A group
  that is not in the file is not invented here: the caller reports it and
  "existing = replace" is how a script asks for a whole new file. }
function InsertLeaf(const condition, name, value: TPMStr;
  var work: TPMStr; var edits: integer): boolean;
var
  nodes: TPMXmlNodes;
  i, j, at, indent, pad: integer;
begin
  Result := false;
  if not ScanXml(work, nodes) then
    exit;
  for i := 0 to High(nodes) do
    begin
      if not SameTextA(nodes[i].Name, 'PropertyGroup') then
        continue;
      if AttrOf(nodes[i].Attrs, 'Condition') <> condition then
        continue;
      at := CloseTagPos(work, nodes[i]);
      if at < 0 then
        exit;
      { a PropertyGroup is addressed by Condition, not by path, so its child
        indentation is computed here: the first element inside the group }
      indent := 0;
      for j := 0 to High(nodes) do
        if nodes[j].Parent = i then
          begin
            indent := LineIndentOf(work, nodes[j].StartPos);
            break;
          end;
      if indent <= LineIndentOf(work, nodes[i].StartPos) then
        indent := LineIndentOf(work, nodes[i].StartPos) + 2;
      pad := indent - LineIndentOf(work, at);
      if pad < 0 then
        pad := 0;
      work := ReplaceRange(work, at, at,
        StringOfSpaces(pad) + '<' + name + '>' + value + '</' + name + '>' + PMCrLf +
        StringOfSpaces(LineIndentOf(work, at)));
      inc(edits);
      exit(true);
    end;
end;

function CorrectDProjText(const existing, desired: TPMStr; out edits: integer): TPMStr;
var
  srcNodes, dstNodes: TPMXmlNodes;
  i, bar, at: integer;
  key, value, cond, nodeName: TPMStr;
  keys, values, seen: TPMStrArr;
begin
  edits := 0;
  Result := existing;
  if not ScanXml(desired, srcNodes) then
    exit;
  if not ScanXml(existing, dstNodes) then
    exit;

  SetLength(keys, 0);
  SetLength(values, 0);
  for i := 0 to High(srcNodes) do
    if IsOwnedName(srcNodes[i].Name) and (not srcNodes[i].SelfClosed) then
      begin
        key := GroupKey(srcNodes, i);
        at := KeyIndex(keys, key);
        if at < 0 then
          begin
            AddKey(keys, key);
            SetLength(values, Length(keys));
            at := High(values);
          end;
        values[at] := InnerText(desired, srcNodes[i]);
      end;

  SetLength(seen, 0);

  { pass 1: same (group, name) on both sides -> replace the inner text only, so
    attributes and indentation of the existing element survive }
  for i := 0 to High(dstNodes) do
    begin
      if (not IsOwnedName(dstNodes[i].Name)) or dstNodes[i].SelfClosed then
        continue;
      key := GroupKey(dstNodes, i);
      at := KeyIndex(keys, key);
      if at < 0 then
        continue;
      AddKey(seen, key);
      value := values[at];
      if InnerText(existing, dstNodes[i]) = value then
        continue;
      Result := ReplaceRange(Result, dstNodes[i].BodyPos,
        CloseTagPos(existing, dstNodes[i]), value);
      inc(edits);
    end;

  { pass 2: the group exists but the leaf does not -> add the leaf }
  for i := 0 to High(keys) do
    begin
      if KeyIndex(seen, keys[i]) >= 0 then
        continue;
      bar := Pos('|', keys[i]);
      if bar = 0 then
        continue;
      cond := Copy(keys[i], 1, bar - 1);
      nodeName := Copy(keys[i], bar + 1, MaxInt);
      InsertLeaf(cond, nodeName, values[i], Result, edits);
    end;
end;

end.
