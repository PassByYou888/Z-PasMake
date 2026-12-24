# Z-PasMake Usage Guide

> Related docs: [English README](README_en.md) | [中文 README](README.md) | [Build Guide](BUILD_en.md) | [构建文档（中文）](BUILD.md) | [使用指南（中文）](USAGE.md) | [LLM entry point](llm.txt)

This is the practical manual for `pmmake`: building the tool, writing your first script, generating and compiling projects, using the GUI, batch building, troubleshooting, and integrating it into your own projects. Every command and output below was verified on Windows with Lazarus 4.8 / FPC 3.2.2 and Delphi 37.0.

## Contents

1. [Quick start in five minutes](#1-quick-start-in-five-minutes)
2. [Building pmmake itself](#2-building-pmmake-itself)
3. [Toolchain check: --doctor](#3-toolchain-check---doctor)
4. [Your first script](#4-your-first-script)
5. [Script language essentials](#5-script-language-essentials)
6. [Path semantics and output directories](#6-path-semantics-and-output-directories)
7. [Command line options and exit codes](#7-command-line-options-and-exit-codes)
8. [GUI (pmmake_gui.exe)](#8-gui-pmmake_guiexe)
9. [Running the examples](#9-running-the-examples)
10. [Using pmmake in your own projects](#10-using-pmmake-in-your-own-projects)
11. [Troubleshooting and common errors](#11-troubleshooting-and-common-errors)
12. [Design constraints and notes](#12-design-constraints-and-notes)

---

## 1. Quick start in five minutes

Prerequisites: Windows; Lazarus 4.x (with FPC 3.2.2) and/or Delphi (with msbuild) installed.

```bat
rem 1) Build pmmake.exe as described in BUILD_en.md, then set the path
set PM=<temp>\Z-PasMake\bin\pmmake.exe

rem 2) Check the local toolchain
"%PM%" --doctor

rem 3) Try the smallest shipped example: preview, then generate + build
"%PM%" examples\hello\script\hello.pms --dry-run
"%PM%" examples\hello\script\hello.pms --build --mode=Release

rem 4) Run the two generated programs
examples\hello\bin\hello.exe
examples\hello\bin\delphi\hello.exe
```


Expected summary:

```
projects=2 dproj=1 lpi=1 failed=0 warnings=0
builds=2 buildfailed=0
```

The two programs print `lazarus build ok, tokens=15 from hello_util` and `delphi build ok, tokens=15 from hello_util` respectively.

---

## 2. Building pmmake itself

See [BUILD_en.md](BUILD_en.md) for the full environment requirements, official download links, dependencies, and line-by-line commands.

After building, the CLI and GUI are in `<temp>\Z-PasMake\bin\`:

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" pmmake.pms
```

`pmmake.pms` refreshes `cli\pmmake.lpi`, `cli\pmmake.dproj`, and `gui\pmmake_gui.lpi` in place. Repeated runs are byte-identical (GUIDs are derived from the project path, no timestamps).

---

## 3. Toolchain check: --doctor

```bat
%PM% --doctor
%PM% --doctor --report=<temp>\pmmake-doctor.txt
```

Verified output sample:

```
Verdict
  lpi         READY    lazbuild 4.8 + fpc 3.2.2
  dproj       READY    dcc 37.0 + rsvars.bat
  overall     PASS
```

- Exit code is 0 when at least one toolchain is usable.
- When a toolchain is missing, pmmake **refuses** to write that kind of project file (environment gate) unless `--ignore-env` is passed.
- On clean machines or CI, run `--doctor` first and decide whether to continue.

---

## 4. Your first script

Suppose the layout is:

```
myproj\
  app\
    main.lpr
    main.dpr
    util.pas
  scripts\
    build.pms
```

`scripts\build.pms`:

```
// Minimal script: one source tree, two generated project files
defaults begin
  kind        = console;
  apptype     = console;
  optimize    = 2;
  debuginfo   = on;
  modes       = Debug, Release;
  defaultmode = Release;
end

project MyAppFpc begin
  source = '..\app\main.lpr';
  unit   = '..\app\util.pas';
  output = '..\bin';
  intdir = '..\build\fpc';
end

project MyAppDelphi begin
  source    = '..\app\main.dpr';
  unit      = '..\app\util.pas';
  emitpaths = on;
  output    = '..\bin\delphi';
  intdir    = '..\build\delphi';
  platforms = win64;
end
```

Run from the `myproj` root:

```bat
%PM% scripts\build.pms --dry-run
%PM% scripts\build.pms
%PM% scripts\build.pms --build --mode=Release
```

- Output: `app\main.lpi` (beside `main.lpr`) and `app\main.dproj` (beside `main.dpr`).
- `--dry-run` prints the plan without touching disk.
- Without `--build` only project files are written; with `--build` each project is compiled through lazbuild / msbuild.
- Keep FPC and Delphi output folders apart (`bin` vs `bin\delphi`), otherwise the two same-named `.exe` files overwrite each other.

---

## 5. Script language essentials

### 5.1 Statements and comments

- Statements end with a newline or `;`; an empty `;` is legal.
- Four comment styles: `// ...`, `# ...`, `(* ... *)`, `{ ... }` (a brace comment must not contain another `}`).
- Top level statements: `include`, `set`, `defaults`, `project`, `enumerate`, `discover`.

### 5.2 Variables and include

```
set out = '..\bin';             // string variable
include 'common.pms';        // pull in shared settings
```

- Referenced as `${name}`; an unknown variable is kept verbatim and reported, never silently replaced by an empty string.
- Relative paths inside an `include` file are resolved against the **included file's own** directory, not the top-level script.
- Variables expand as text; if the expanded value is relative, it is then resolved against the directory of the script that uses it.

### 5.3 Built-in variable `${zlib}`

When parsing a script, pmmake detects the runtime library root (the directory that holds `PM.Define.inc`, while still accepting the legacy `Z.Define.inc` layout):

1. Start at the script's directory.
2. For each ancestor directory `d`: if `<d>\src\PM.Define.inc` exists, use `<d>\src`; otherwise if `<d>\PM.Define.inc` exists, use `d`; then check `<d>\src\Z.Define.inc` / `<d>\Z.Define.inc` for compatibility.
3. Walk up until the volume root.

So `unitpath = '${zlib}';` works in both layouts:

- Published repository: `<repo>\examples\...` walks up to `<repo>\src\PM.Define.inc` → `<repo>\src`.
- Authoring tree: `<core-lib>\pascal_make_tool\examples\...` walks up to `<core-lib>\Z.Define.inc` → `<core-lib>` (legacy layout compatible).

Override explicitly when the library lives elsewhere: `set zlib = '..\third_party\zlib';`.

Note: FPC rejects a drive root as a unit path (`-FuX:\` fails with `Path "<core-lib>" not found`); point at a real subdirectory or a directory link.

### 5.4 defaults and inheritance

`defaults begin ... end` defines the initial values inherited by every following project (including included files and projects produced by `discover`); any attribute can be overridden inside a `project`. Attribute assignments are also allowed inside a `discover` block and apply to each discovered project.

### 5.5 Key attributes

| Attribute | Meaning |
|---|---|
| `source` | Entry source. `*.lpr` → `.lpi`, `*.dpr` → `.dproj`; several may be listed. |
| `unit` / `units` | Extra source units registered in the project file (their same-named `.lfm` resource node is added as well). |
| `unitpath` / `unitpaths` / `searchpath` | Unit search directories; duplicates are collapsed. Lazarus always writes them into `.lpi`; Delphi writes them into `.dproj` only with `emitpaths = on`. |
| `emitpaths` | `auto` (default: Delphi omits the search path) / `on` (write relative `unitpath`) / `off` (never write). Use `on` when msbuild has no global Delphi library path. |
| `kind` / `apptype` | `console` / `vcl` / `fmx` / `lcl` / `auto`; GUI projects pair with `apptype = gui`. |
| `scan` / `scandepth` / `scanskip` / `scandir` | Recursively scan source folders and append every folder containing units to the search path. |
| `modes` / `defaultmode` | Default modes are `Debug, Release`; when `defaultmode` is omitted the first mode `Debug` is the default — every shipped example sets `defaultmode = Release` explicitly. |
| `optimize` / `debuginfo` | Optimization 0..3; debug info `on`/`off`/0..3. |
| `output` / `intdir` | Output directory / intermediate directory. |
| `requires` / `packages` / `define` | Extra Lazarus packages / Delphi packages / conditional defines. |
| `platforms` | Delphi targets `win32, win64` (both by default). |
| `dpi` | Design-time DPI written to `.lpi`. |
| `tester` | `off` (default) / `on` / `both` / `delphi` / `lazarus`: generate compile-only testers (`tester.dpr`+`.dproj` and/or `tester.lpr`+`.lpi`, never run). |
| `testerdir` / `testername` | Tester output directory (relative to the script) / base file name (default `tester`). |

Full attribute table: [README_en.md](README_en.md#project-attributes).

### 5.6 discover: take over a whole source tree

```
discover 'projects' begin
  depth    = 6;
  kinds    = both;
  missing  = generate;
  existing = correct;
  kind     = auto;
end
```

- Walks `.lpr` / `.dpr` below `projects`; missing project files are generated under the `missing` policy, existing ones handled under `existing`.
- `kind = auto`: `.lpr` beside `.lfm` → LCL form; `.dpr` beside `.dfm` → VCL form; everything else → console.
- `existing = correct` rewrites only the parts owned by the script (compiler options, build modes, tool paths) and keeps icons, version info, extra units and hand edits; an already correct file is left untouched (counted as `kept`).
- A second run is idempotent.

---

## 6. Path semantics and output directories

- **Relative paths in scripts** are always resolved against the directory of the `.pms` file that contains them.
- **In generated project files** every path is converted to be relative to the project file's own folder. A path that cannot be relativised produces a warning instead of a hard-coded drive path.
- **`output`**: resolved against the script, then rebased relative to the project file when written.
- **`intdir`**: written verbatim into the project file, i.e. relative to the `.lpi`/`.dproj` folder. Give each project its own intermediate directory so `.ppu` / `.dcu` files never mix.
- **Recommended layout**: sources in `src\`, scripts in `scripts\`, binaries in `bin\` (FPC) and `bin\delphi\` (Delphi), intermediates in `build\<name>`; add those output folders to `.gitignore`.

---

## 7. Command line options and exit codes

```
pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]
                [--ignore-env] [--verbose] [--quiet]
pmmake --doctor [--report=<file>]
pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]
                [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]
pmmake --tester=<dir> [--target=lpi|dproj|both] [--mode=NAME] [--tester-keep]
pmmake --help
```

- `--dry-run`: parse and report only, write nothing.
- `--dump`: print the parsed project model (handy for checking variable expansion, e.g. `modes = Debug (default), Release`).
- `--build`: compile each project right after writing; combine with `--mode=Release`, `--rebuild`.
- `--build-tree=<dir>`: build every `.lpi` / `.dproj` below a directory without a script; add `--jobs=N` for parallelism, `--target` to restrict kinds, `--depth` to limit walk depth, `--log-dir` to save one full log per project.
- `--tester=<dir>`: silent compile-only verification. Scan the directory for `.pas` / `.pp`, generate temporary testers, invoke Delphi / Lazarus compilers (compile only, never run) and remove the temporary files afterwards. `--target` restricts to `lpi` / `dproj` / `both`; `--tester-keep` keeps the temporary directory. No `.pms` script is required.
- Exit codes: `0` success; `1` at least one write/build failure; `2` usage error.

Explicit tester generation from a script (compile only, never run):

```
project MyLib begin
  kind     = console;
  tester   = both;       // off | on | both | delphi | lazarus
  unit     = 'src\MyUnit.pas';
  unitpath = 'src';
end
```

A unit-only library needs no `.dpr` / `.lpr`: register `unit` entries or `scan = on` and set `tester`. `tester = on` follows the project's targets; `both` forces Delphi and Lazarus testers. With `--build` the testers are compiled too and still never run.

Script plus tree build:

```bat
%PM% examples\autogen_pack\autogen.pms
%PM% --build-tree=examples\autogen_pack --mode=Release --jobs=4
```

---

## 8. GUI (pmmake_gui.exe)

```bat
<temp>\Z-PasMake\bin\pmmake_gui.exe
```

A Chinese-language visual workbench. The layout is in `gui\PM.UI.Main.lfm` (four tabs), the logic in `PM.UI.Main.pas`,
`PM.UI.Session.pas`, `PM.UI.Worker.pas`, and the guide text in `PM.UI.Guide.inc`; every control uses `Anchors`, so resizing reflows the layout.

**First run in four steps:**

1. Look at the compiler indicator in the header; press the environment check button for the full report.
2. On tab 1 press **Add folder...** and pick a source root. The right side shows only four basic settings with defaults already filled;
   unit search paths are detected automatically (subfolders within two levels that contain `.pas`, `src` first) and can be extended with
   **Detect unit paths** or the **Browse...** button. Press **Save changes to list** (top right) after every edit; open the
   **Advanced options** section only when you need depth, output dirs, modes, tester or emitpaths.
3. Open tab 2 and review the generated `.pms` script. It defaults to `pmmake.pms` in the first folder and can be moved with the browse button.
4. Open tab 3: press **Dry-run preview** to confirm how many projects were detected, then **Generate project files** or **Generate and build**.

**Tab highlights:**

- Tab 1: add any number of folders; removing a folder never deletes files; save/load the whole list as a `.pmw` file.
  Only basic settings (source folder, kind, targets, existing-project policy) are visible by default; browse buttons next to the source folder,
  unit path, output dir and intermediate dir convert a picked folder into a path relative to the source root.
  Unit paths are detected on add and can be rescanned with **Detect unit paths**. Depth, output/intermediate dirs, build modes, tester,
  emitpaths, defines and scan live in the collapsed **Advanced options** panel; **Reset recommended defaults** restores them while keeping
  the source folder and unit paths.
- Tab 2: refresh, copy and save the script; **Open external script...** switches to a hand-written `.pms` and **Back to list mode** returns.
  The generated script carries Chinese comments and is fully compatible with the `pmmake.exe` command line.
- Tab 3: dry run (`--dry-run`), generate, generate and build, build existing projects in a folder (`--build-tree`),
  syntax check with a compile-only tester (`--tester`), environment check (`--doctor`). Options cover build mode, rebuild,
  parallel jobs, keeping the tester temp folder, the environment gate and the working folder. The log can be copied, saved or cleared.
- Tab 4: the built-in guide (96 lines): what the tool does, the four-step first run, every parameter, buttons versus switches, FAQ and tips.

Unattended use (automated verification / screenshot self-tests):

```bat
pmmake_gui.exe --doctor --shot=<temp>\gui_doctor.bmp
pmmake_gui.exe --add-dir=examples\hello --out=<temp>\pmmake.pms --write-script --run=dry --page=0 --shot=<temp>\gui_dirs.bmp
pmmake_gui.exe --generate=examples\pack\pack.pms --run=build --mode=Release --ignore-env --page=2 --shot=<temp>\gui_run.bmp
```

- **`--doctor`**: run the environment check and fill the log with the report.
- **`--report=<file>`**: save the whole log to a file (implies `--doctor`).
- **`--generate=<script>`**: switch to external script mode, load `<script>` and run `--run=` (generate by default).
- **`--preview` / `--build`**: same as `--run=dry` / `--run=build`.
- **`--mode=<name>`**: select the build mode (`Debug` / `Release`).
- **`--ignore-env`**: bypass the environment gate.
- **`--add-dir=<dir>`**: add one folder; may be repeated.
- **`--out=<file.pms>`**: set the script save path.
- **`--write-script`**: write the script to disk.
- **`--run=dry|gen|build|tree|tester|doctor`**: run the matching button action.
- **`--rundir=<dir>`**: working folder for tree / tester.
- **`--load-session=<file.pmw>` / `--save-session=<file.pmw>`**: load / save the workbench configuration.
- **`--page=<0..3>`**: switch to a tab at the end.
- **`--show-adv`**: expand the Advanced options panel automatically (used to screenshot the expanded layout).
- **`--shot=<file.bmp>`**: save a screenshot plus `<file.bmp>.txt` trace, then exit.
- **`--wait=<ms>`**: keep the window on screen for `<ms>` ms before exiting.

---

## 9. Running the examples

Build pmmake first as described in [BUILD_en.md](BUILD_en.md), then set `set PM=<temp>\Z-PasMake\bin\pmmake.exe`.

| Example | Command | Generates | Expected |
|---|---|---|---|
| `examples\hello` | `%PM% examples\hello\script\hello.pms --build --mode=Release` | 1 `.lpi` + 1 `.dproj` | 2 projects build; the two exes print `lazarus build ok...` / `delphi build ok...` |
| `examples\lclapp` | `%PM% examples\lclapp\script\lclapp.pms --build --mode=Release` | 1 `.lpi` | LCL window builds |
| `examples\vclapp` | `%PM% examples\vclapp\script\vclapp.pms --build --mode=Release` | 1 `.lpi` + 2 `.dproj` | VCL window and console tool build |
| `examples\pack` | `%PM% examples\pack\pack.pms --build --mode=Release` | 5 `.lpi` + 2 `.dproj` | 7 projects build; console programs print `RESULT: PASS` |
| `examples\autogen_pack` | `%PM% examples\autogen_pack\autogen.pms --build --mode=Release` | 8 `.lpi` + 6 `.dproj` | 14 source-only projects discovered, generated and built |

Console self-tests:

```bat
examples\pack\bin\pack_hello.exe
examples\pack\bin\delphi\pack_hello.exe
examples\pack\bin\pack_args.exe --n=7 --selftest
examples\pack\bin\pack_scan.exe
examples\pack\bin\pack_zlib.exe
```

GUI self-tests (click their own button, take a screenshot, print `RESULT: PASS`):

```bat
examples\pack\bin\pack_lcl.exe        --auto --log=..\shots\lcl.log --shot=..\shots\lcl.bmp
examples\pack\bin\delphi\pack_vcl.exe --auto --log=..\shots\vcl.log --shot=..\shots\vcl.bmp
```

`examples\autogen_pack` is checked in with `.lpr/.dpr/.pas/.lfm/.dfm` only; all `.lpi/.dproj` files are produced by `discover` when the script runs. A second run reports `corrected=0 kept=14`.

---

## 10. Using pmmake in your own projects

1. **Install the tool**: put `pmmake.exe` on `PATH` or in a fixed folder such as `<temp>\Z-PasMake\bin`.
2. **Write scripts**: one `.pms` per product or directory; put shared settings in `common.pms` and pull it in with `include`.
3. **Separate output folders**: FPC → `bin\`, Delphi → `bin\delphi\`; one intermediate folder per project.
4. **Delphi search path**: keep `emitpaths = auto` if you rely on the IDE global library path; set `emitpaths = on` for clean machines and CI so the `.dproj` is self-contained with relative `unitpath`.
5. **Link the runtime library**: `unitpath = '${zlib}';` lets pmmake locate the bundled PM runtime library automatically; if it does not live in an ancestor of the script, set `set zlib = '...'`.
6. **Generate only**: wire `pmmake xxx.pms` into your pre-build step; generate and compile with `--build --mode=Release`.
7. **CI / unattended**: run `--doctor` first, then `pmmake script --build --mode=Release --quiet` and check the exit code.
8. **Do not hand-edit generated files**: the corrector keeps hand edits, but a rerun refreshes compiler options and tool paths.

---

## 11. Troubleshooting and common errors

| Symptom | Cause and fix |
|---|---|
| pmmake refuses to write `.dproj` / `.lpi` | Delphi or Lazarus is missing on this machine. Install the toolchain, or pass `--ignore-env` temporarily (this only skips the check; building still needs a real toolchain). |
| The command line cannot find `lazbuild.exe` / `MSBuild.exe` | Check the install path and `PATH`; use the explicit paths from [BUILD_en.md](BUILD_en.md), or add the tool folder to `PATH`. |
| `lazbuild` reports `Path "<core-lib>" not found` | FPC cannot search a drive root; point `unitpath` at a real subdirectory (or a directory link). |
| `msbuild` cannot find Z units | The `.dproj` has no `DCC_UnitSearchPath`. Add `emitpaths = on` to the Delphi project and regenerate. |
| `lazbuild` cannot find a build mode | The `.lpi` does not declare that mode; regenerate from the script, or use `--bm=Release` matching `defaultmode = Release`. |
| Script error `defaultmode "..." is not one of the declared modes` | `defaultmode` must name an entry of `modes`. |
| Script error `unexpected token` with line number | Script syntax error; check missing quotes, commas or `begin/end`. The error carries script path and line number. |
| Unexpected path resolution | Relative paths resolve against the **script file's directory**, not the current working directory; `include` files resolve against their own directory. |
| Delphi exe overwrites the FPC exe | When building both `.lpi` and `.dproj` from one source folder, separate their `output` folders (see `examples\hello`, `examples\pack\01_hello`). |
| Output differs from the previous run | Check whether the script paths or project files were hand-edited; a clean repeat run is byte-identical (`--dump` helps verify). |
| Garbled non-ASCII paths in console output | Use a terminal whose code page matches UTF-8 / the system; internally pmmake uses `UnicodeString` paths. |

When something looks wrong, leave diagnostics first: run with `--verbose`, `--dry-run`, and `--dump` before changing anything.

---

## 12. Design constraints and notes

- **No absolute paths**: scripts, generated project files and toolchain discovery avoid absolute paths; toolchain paths come only from environment variables or known system defaults.
- **Environment gate**: prevents silently producing unusable project files on machines without compilers.
- **Stable and idempotent**: GUIDs derive from the project path; repeated generation does not touch timestamps or create meaningless diffs.
- **Minimal rewriting**: existing project files are corrected field by field, never reformatted, preserving user customisations.
- **Cross-platform status**: released and verified on Windows with Lazarus 4.8 / FPC 3.2.2 and Delphi 37.0. Path separators in the sources use the platform separator (`PSep`), but actual Linux / macOS builds have not been verified yet.
- **Isolated intermediates**: all compiler intermediates and executables should go to dedicated folders (e.g. `<temp>` or each project's own `build\`), never shared folders.

---

License: MIT (see `LICENSE`).