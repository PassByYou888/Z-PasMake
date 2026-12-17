# autogen_pack: a demo pack without project files

This pack exists to exercise `pmmake`'s **`discover`** pass:

- `projects\` holds **source only** (`.lpr` / `.dpr` / `.pas` / `.lfm` / `.dfm`);
  there is not a single `.lpi` or `.dproj` in the checked-in tree;
- `autogen.script` consists of one `discover 'projects'` block, which walks
  every folder that holds a main source;
- when the script runs, `pmmake` generates an `.lpi` for each `.lpr` and a
  `.dproj` for each `.dpr`, then compiles them with `lazbuild` / `msbuild`;
- the script comments use all four comment styles (`#`, `//`, `(* *)`, `{ }`)
  to show that the parser ignores them.

## One command

`make.cmd all` (run in the repository root) builds the tool into
`%PMMAKE_OUT%\bin\pmmake.exe` (default `C:\Temp\Z-PasMake\bin\pmmake.exe`).
From the repository root:

```powershell
C:\Temp\Z-PasMake\bin\pmmake.exe examples\autogen_pack\autogen.script --build --mode=Release
```

Preview what would be generated without writing anything:

```powershell
C:\Temp\Z-PasMake\bin\pmmake.exe examples\autogen_pack\autogen.script --dry-run
```

The generated `.lpi` / `.dproj` files appear next to each main source under
`src\`; executables land in `bin\`.  To restore the pure-source state, delete
the generated `.lpi` / `.dproj` files plus `build\` and `bin\` folders.

## The demo projects (14 projects)

| Folder | Sources | Generated | What it proves |
|---|---|---|---|
| `01_hello_fpc` | `hello_fpc.lpr` | `.lpi` | smallest FPC console program |
| `02_args_fpc` | `args_fpc.lpr` + `lib\util\ArgsUtil.pas` | `.lpi` | command line arguments + nested unit |
| `03_math_fpc` | `math_fpc.lpr` + `lib\core` + `lib\core\deep` | `.lpi` | two levels of nested units found by scan |
| `04_text_fpc` | `text_fpc.lpr` + `lib\text\TextTool.pas` | `.lpi` | string helpers with self check |
| `05_oop_fpc` | `oop_fpc.lpr` + `lib\shape\Shapes.pas` | `.lpi` | classes, inheritance, virtual methods |
| `06_scan_fpc` | `scan_fpc.lpr` + 4 units up to 4 folders deep | `.lpi` | recursive scan of `a`, `a\b`, `c`, `c\d\e` |
| `07_hello_delphi` | `hello_delphi.dpr` | `.dproj` | smallest Delphi console program |
| `08_args_delphi` | `args_delphi.dpr` + `lib\util\ArgsUtilD.pas` | `.dproj` | Delphi nested unit + `emitpaths` |
| `09_units_delphi` | `units_delphi.dpr` + `lib\core`, `lib\core\deep`, `lib\extra` | `.dproj` | three branches of nested unit folders |
| `10_math_delphi` | `math_delphi.dpr` + `lib\algo\AlgoDelphi.pas` | `.dproj` | algorithm self check |
| `11_shared_both` | `shared_fpc.lpr` + `shared_delphi.dpr` + `common\Shared.Core.pas` | `.lpi` + `.dproj` | both main sources in one folder sharing a unit |
| `12_lcl_gui` | `lcl_demo.lpr` + `LclDemo.Main.pas/.lfm` | `.lpi` | LCL form recognised from the `.lfm` |
| `13_vcl_gui` | `vcl_demo.dpr` + `VclDemo.Main.pas/.dfm` | `.dproj` | VCL form recognised from the `.dfm` |

Console programs print `RESULT: PASS` on their last line; the two form demos
accept `--auto` for an unattended self test and write a log next to the
executable (`<exe>.auto.log`).

## Script comment syntax

A `.script` file accepts four comment styles; the parser skips all of them:

| Form | Example |
|---|---|
| `#` line comment (CMake style) | `# this line is a comment` |
| `//` line comment (Pascal style) | `// this line is a comment too` |
| `(* *)` block comment | `(* may span lines *)` |
| `{ }` block comment | `{ may span lines, but must not contain "}" }` |

Notes:

- a `#` inside a quoted string is data: `output = 'out#dir';` is not truncated;
- block comments do not nest; do not write a closing brace inside `{ ... }`;
- comments are skipped by the lexer and never reach the generated project files.