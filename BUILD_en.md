# Z-PasMake Build Guide

> Languages: [构建文档（中文）](BUILD.md) | [English README](README_en.md) | [Usage Guide](USAGE_en.md) | [LLM entry point](llm.txt)

This guide explains the environment, downloads, dependencies, and line-by-line commands needed to build `pmmake.exe` and `pmmake_gui.exe` from source. `make.cmd` has been removed; run every command below in the Windows Command Prompt (`cmd.exe`).

## 1. Requirements

| Target | Required environment | Notes |
|---|---|---|
| Build `pmmake.exe` (console) | Lazarus 4.x + FPC 3.2.2 | Tested with Lazarus 4.8 / FPC 3.2.2 on 64-bit Windows |
| Build `pmmake_gui.exe` (GUI) | Lazarus 4.x + FPC 3.2.2 + LCL | LCL ships with Lazarus; no extra packages are required |
| Build `.lpi` / Lazarus projects | Lazarus 4.x + FPC 3.2.2 | `lazbuild.exe` is installed with Lazarus |
| Build `.dproj` / Delphi projects | Delphi 10.3+ (tested with 37.0) + MSBuild | Requires Delphi's dcc compilers and `rsvars.bat` |
| Runtime | Windows 10/11 x64 | Generated executables need no extra runtime components |

### 1.1 Download and install Lazarus and FPC

- Official downloads: <https://www.lazarus-ide.org/index.php?page=downloads>
- SourceForge files: <https://sourceforge.net/projects/lazarus/files/>
- Standalone Free Pascal downloads: <https://www.freepascal.org/download.html>

Installation steps:

1. Download the Windows 64-bit Lazarus 4.8 installer from the official page (it includes FPC 3.2.2).
2. Install to the default folder `<Lazarus>`; if you install elsewhere, replace `<Lazarus>\lazbuild.exe` in the commands below with your actual path.
3. Verify the installation:

```bat
<Lazarus>\lazbuild.exe --version
```

### 1.2 Download and install Delphi and MSBuild

- Delphi product page (commercial, trial, or free edition entry points): <https://www.embarcadero.com/products/delphi>
- Visual Studio Build Tools 2022: <https://visualstudio.microsoft.com/visual-cpp-build-tools/>
- Visual Studio downloads: <https://visualstudio.microsoft.com/downloads/>
- MSBuild documentation: <https://learn.microsoft.com/visualstudio/msbuild/msbuild>

Installation steps:

1. Install Delphi 10.3 or later (this repository was tested with Delphi 37.0).
2. Confirm that Delphi's `rsvars.bat` exists. The default versioned path looks like:

```bat
dir "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
```

   If your Delphi is installed under a different version folder, replace `37.0` in the commands below with the actual path.
3. Delphi builds also need `msbuild.exe`. First check whether it is already on `PATH`:

```bat
where msbuild
msbuild -version
```

4. If `msbuild` is missing, install Visual Studio Build Tools 2022 with the build-tools workload that includes MSBuild, then add its folder to `PATH` or invoke `MSBuild.exe` with its full path (see section 3.1).

## 2. Dependencies

1. **PM runtime library is vendored**: the `src\` folder already contains `PM.*.pas` and `PM.Define.inc`. No separate Z library download is needed, and nothing outside the repository is referenced.
2. **Lazarus LCL dependency**: `gui\pmmake_gui.lpi` uses the LCL component library bundled with Lazarus; no extra package manager or third-party component is required. Units used by the workbench such as `PM.PascalStrings` and `PM.Status` ship in the repository `src\` folder, so no separate zCore checkout or global unit path is needed.
3. **Delphi search-path dependency**: `pmmake.pms` sets `emitpaths = on`, so the generated `cli\pmmake.dproj` carries the relative search path `DCC_UnitSearchPath = ..\src`. No global Delphi library path needs to be configured.
4. **No `make.cmd` dependency**: all compile, generate, and check operations are performed with the explicit commands below.
5. **The two toolchains are independent**: Lazarus alone can build `.lpi` files and the Lazarus CLI/GUI; Delphi alone can build `.dproj` files and the Delphi CLI. To generate both kinds of project files without compiling them on a machine with only one toolchain, pass `--ignore-env`.

## 3. Build pmmake itself (line by line)

Open `cmd.exe` and run the following from the repository root, one line at a time:

```bat
cd /d <repos>\Z-PasMake
if not exist <temp>\Z-PasMake\cli\units mkdir <temp>\Z-PasMake\cli\units
if not exist <temp>\Z-PasMake\gui\units mkdir <temp>\Z-PasMake\gui\units
if not exist <temp>\Z-PasMake\bin mkdir <temp>\Z-PasMake\bin
<Lazarus>\lazbuild.exe cli\pmmake.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\cli\units --opt=-FEC:\Temp\Z-PasMake\bin
<Lazarus>\lazbuild.exe gui\pmmake_gui.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\gui\units --opt=-FEC:\Temp\Z-PasMake\bin
dir <temp>\Z-PasMake\bin
```

When finished you should see:

- `<temp>\Z-PasMake\bin\pmmake.exe`
- `<temp>\Z-PasMake\bin\pmmake_gui.exe`

If Lazarus is not installed in `<Lazarus>`, change the path at the start of the two `lazbuild.exe` commands.

### 3.1 Build the console version with Delphi (optional)

If Delphi and MSBuild are installed, continue line by line:

```bat
if not exist <temp>\Z-PasMake\delphi\dcu mkdir <temp>\Z-PasMake\delphi\dcu
if not exist <temp>\Z-PasMake\bin\delphi mkdir <temp>\Z-PasMake\bin\delphi
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
msbuild cli\pmmake.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-PasMake\delphi\dcu /p:DCC_ExeOutput=<temp>\Z-PasMake\bin\delphi /nologo /v:minimal
dir <temp>\Z-PasMake\bin\delphi
```

If line 4 reports that `msbuild` cannot be found, run:

```bat
where msbuild
```

If it is still not found, replace `msbuild` with the full `MSBuild.exe` path, for example:

```bat
"<ProgramFiles>\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe" cli\pmmake.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-PasMake\delphi\dcu /p:DCC_ExeOutput=<temp>\Z-PasMake\bin\delphi /nologo /v:minimal
```

## 4. Check tools and environment (line by line)

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
```

The report should mark installed toolchains as `READY`. With both Lazarus and Delphi installed you will see `lpi READY` and `dproj READY`.

## 5. Generate .lpi and .dproj files (line-by-line commands)

### 5.1 Regenerate the shipped project files

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" pmmake.pms --dry-run
"%PM%" pmmake.pms
```

The second command previews what would be written without changing files; the third writes:

- `cli\pmmake.lpi`
- `cli\pmmake.dproj`
- `gui\pmmake_gui.lpi`

### 5.2 Generate your own .lpi and .dproj files

Rule: in a `.pms` script, a `.lpr` entry in `source` produces a `.lpi` beside it, and a `.dpr` entry produces a `.dproj` beside it; both can appear in the same `source` list. Replace `scripts\myapp.pms` with your script path:

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" scripts\myapp.pms --dry-run
"%PM%" scripts\myapp.pms
```

Generate only, without compiling, even if the other toolchain is missing:

```bat
"%PM%" scripts\myapp.pms --ignore-env
```

Generate and compile immediately (requires the matching compiler toolchain):

```bat
"%PM%" scripts\myapp.pms --build --mode=Release
```

### 5.3 Generate the examples line by line

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" examples\hello\script\hello.pms --dry-run
"%PM%" examples\hello\script\hello.pms
"%PM%" examples\lclapp\script\lclapp.pms
"%PM%" examples\vclapp\script\vclapp.pms
"%PM%" examples\pack\pack.pms
"%PM%" examples\autogen_pack\autogen.pms
```

To compile each example immediately after generating:

```bat
"%PM%" examples\hello\script\hello.pms --build --mode=Release
"%PM%" examples\lclapp\script\lclapp.pms --build --mode=Release
"%PM%" examples\vclapp\script\vclapp.pms --build --mode=Release
"%PM%" examples\pack\pack.pms --build --mode=Release
"%PM%" examples\autogen_pack\autogen.pms --build --mode=Release
```

## 6. Hand over

Stop after the generation commands succeed. Hand the generated `.lpi` / `.dproj` files to the user:

- Lazarus/FPC users open the `.lpi` file directly.
- Delphi users open the `.dproj` file directly.
- `make.cmd` is no longer needed or distributed.

## 7. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `lazbuild.exe` not found | Lazarus is not installed, or it is not under `<Lazarus>`; adjust the path in the command or add Lazarus to `PATH`. |
| `rsvars.bat` not found | Delphi is not installed, or the version folder is not `37.0`; adjust the path in the `call` command. |
| `msbuild` not found | MSBuild is missing or not on `PATH`; install Visual Studio Build Tools or use the full `MSBuild.exe` path. |
| `Cannot find unit ...` | The script is missing `unitpath`; repository scripts should use `unitpath = '${zlib}';` (or point to `src`); Delphi projects should also set `emitpaths = on`. |
| pmmake refuses to write `.lpi` / `.dproj` | The matching toolchain is missing; install it, or add `--ignore-env` when generating only. |
| Relative paths in a script cannot find files | Relative paths resolve against the `.pms` file's folder, not the current working directory; confirm the script and its paths. |
| Regenerating project files changes nothing | Expected: repeated generation is byte-identical (stable GUIDs, no timestamps). |