# Demo pack — seven real programs, one script

This folder is the "batch" proof of the tool: one script generates five `.lpi`
and two `.dproj`, then builds all seven with `lazbuild` and `msbuild`.

```
pmmake pack.script --build --mode=Release
```

Output (measured on this machine, Lazarus 4.8 / FPC 3.2.2 / Delphi 37.0):

```
lpi:   .\01_hello\src\pack_hello.lpi        build ok (lpi, mode Release): HelloFpc
dproj: .\01_hello\src\pack_hello.dproj      build ok (dproj, Win64, config Release): HelloDelphi
lpi:   .\02_args\src\pack_args.lpi          build ok (lpi, mode Release): Args
lpi:   .\03_scanlib\src\pack_scan.lpi       build ok (lpi, mode Release): ScanLib
lpi:   .\04_zlib\src\pack_zlib.lpi          build ok (lpi, mode Release): ZLib
lpi:   .\05_lcl\src\pack_lcl.lpi            build ok (lpi, mode Release): LclWindow
dproj: .\06_vcl\src\pack_vcl.dproj          build ok (dproj, Win64, config Release): VclWindow
projects=7 dproj=2 lpi=5 failed=0 warnings=0
builds=7 buildfailed=0
```

## The seven programs

| Demo | Kind | Generated file | What it proves |
|---|---|---|---|
| `01_hello` (`.lpr`) | console | `.lpi` | smallest possible FPC program |
| `01_hello` (`.dpr`) | console | `.dproj` | the same program through Delphi |
| `02_args` | console | `.lpi` | a generated project is a normal tool (switches, exit codes) |
| `03_scanlib` | console | `.lpi` | three units in three folders found by `scan = on`, no path written |
| `04_zlib` | console | `.lpi` | `unitpath` really reaches the PM runtime library (`TTextParsing`) |
| `05_lcl` | LCL GUI | `.lpi` | `.lfm` + `.pas`, form resource, self-testing |
| `06_vcl` | VCL GUI | `.dproj` | `.dfm` + `.pas`, self-testing, Delphi only |

Every program ends with `RESULT: PASS` (or `RESULT: FAIL` and exit code 1), so a
batch build is verifiable without a human looking at it:

```
bin\pack_hello.exe                 -> RESULT: PASS
bin\delphi\pack_hello.exe          -> RESULT: PASS
bin\pack_args.exe --n=7 --selftest -> RESULT: PASS
bin\pack_scan.exe                  -> RESULT: PASS
bin\pack_zlib.exe                  -> RESULT: PASS
```

The two GUI demos verify themselves. They click their own button three times,
photograph their own client area and write a trace:

```
bin\pack_lcl.exe        --auto --log=..\shots\lcl.log --shot=..\shots\lcl.bmp
bin\delphi\pack_vcl.exe --auto --log=..\shots\vcl.log --shot=..\shots\vcl.bmp
```

```
demo 05 lcl
clicks=3
label=ping 3
shot=...\lcl.bmp
RESULT: PASS
```

`--auto` waits 350 ms through a `TTimer` instead of doing the work in `OnCreate`:
at create time the window is not mapped yet, so a screenshot taken there is empty.

## First run on another machine

`common.script` holds the only setting worth editing:

```pascal
set out  = 'bin';         // where the executables go
```

`${zlib}` is built into pmmake: it walks up from the script folder and picks
the first directory that holds `PM.Define.inc` or `src\PM.Define.inc` (legacy
`Z.Define.inc` layouts are also recognized), so no
script in this pack hard-codes where the library lives.  If the library sits
somewhere that is not an ancestor of `examples\pack`, add one line to
`common.script` to override it:

```pascal
set zlib = '..\..\src';
```

FPC refuses a **drive root** as a unit path (`-FuX:\` produces
`Path "X:\" not found`), so when the library really is a drive root, give the
pack a local link and point the override at it:

```
mklink /D lib X:\          (run inside examples\pack)
set zlib = 'lib';
```

Nothing else in the pack uses absolute paths: every path in every generated
project file is relative to that project file.