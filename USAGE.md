# Z-PasMake 使用指南

> 相关文档：[中文 README](README.md) ｜ [English README](README_en.md) ｜ [构建文档](BUILD.md) ｜ [Build Guide (English)](BUILD_en.md) ｜ [Usage Guide (English)](USAGE_en.md) ｜ [LLM 入口](llm.txt)

本文是 `pmmake` 的实战手册：从构建工具、写第一份脚本、生成并编译工程，到 GUI 使用、批处理、排错和在自己项目里落地。全部命令与输出均在 Windows + Lazarus 4.8 / FPC 3.2.2 + Delphi 37.0 上实测。

## 目录

1. [五分钟快速上手](#1-五分钟快速上手)
2. [构建 pmmake 本身](#2-构建-pmmake-本身)
3. [工具链体检：--doctor](#3-工具链体检--doctor)
4. [第一份脚本](#4-第一份脚本)
5. [脚本语言要点](#5-脚本语言要点)
6. [路径语义与输出目录](#6-路径语义与输出目录)
7. [命令行选项与退出码](#7-命令行选项与退出码)
8. [图形界面（pmmake_gui.exe）](#8-图形界面pmmake_guiexe)
9. [示例工程逐个跑](#9-示例工程逐个跑)
10. [在自己的项目里使用](#10-在自己的项目里使用)
11. [故障排查与常见错误](#11-故障排查与常见错误)
12. [设计约束与注意事项](#12-设计约束与注意事项)

---

## 1. 五分钟快速上手

前提：Windows；已安装 Lazarus 4.x（自带 FPC 3.2.2）和/或 Delphi（自带 msbuild）。

```bat
rem 1) 先按 BUILD.md 第 3 节编译出 pmmake.exe，然后设置路径
set PM=<temp>\Z-PasMake\bin\pmmake.exe

rem 2) 检查本机工具链
"%PM%" --doctor

rem 3) 用仓库自带的最小示例体验生成 + 编译
"%PM%" examples\hello\script\hello.pms --dry-run
"%PM%" examples\hello\script\hello.pms --build --mode=Release

rem 4) 运行生成的两个程序
examples\hello\bin\hello.exe
examples\hello\bin\delphi\hello.exe
```


预期输出摘要：

```
projects=2 dproj=1 lpi=1 failed=0 warnings=0
builds=2 buildfailed=0
```

两个程序分别打印 `lazarus build ok, tokens=15 from hello_util` 和 `delphi build ok, tokens=15 from hello_util`。

---

## 2. 构建 pmmake 本身

完整环境要求、官方下载地址、依赖说明与逐行命令见[构建文档](BUILD.md)。

构建完成后，CLI/GUI 位于 `<temp>\Z-PasMake\bin\`，接下来使用：

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" pmmake.pms
```

`pmmake.pms` 会原地刷新 `cli\pmmake.lpi`、`cli\pmmake.dproj`、`gui\pmmake_gui.lpi`。重复执行结果逐字节一致（GUID 由工程路径推导，无时间戳）。

---

## 3. 工具链体检：--doctor

```bat
%PM% --doctor
%PM% --doctor --report=<temp>\pmmake-doctor.txt
```

实测输出示例：

```
Verdict
  lpi         READY    lazbuild 4.8 + fpc 3.2.2
  dproj       READY    dcc 37.0 + rsvars.bat
  overall     PASS
```

- 至少一种工具链可用时退出码为 0。
- 环境不可用时，pmmake 默认**拒绝**写出对应类型的工程文件（环境闸门），除非加 `--ignore-env`。
- 在干净机器上部署脚本/CI 时，先跑 `--doctor` 再决定是否继续。

---

## 4. 第一份脚本

假设目录如下：

```
myproj\
  app\
    main.lpr
    main.dpr
    util.pas
  scripts\
    build.pms
```

`scripts\build.pms`：

```
// 最小脚本：同一份源码分别生成 Lazarus 和 Delphi 工程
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

在 `myproj` 根目录执行：

```bat
%PM% scripts\build.pms --dry-run
%PM% scripts\build.pms
%PM% scripts\build.pms --build --mode=Release
```

- 生成：`app\main.lpi`（在 `main.lpr` 旁）、`app\main.dproj`（在 `main.dpr` 旁）。
- `--dry-run` 只打印计划，不落盘。
- 不带 `--build` 只写工程文件；`--build` 逐个调用 lazbuild / msbuild。
- FPC 与 Delphi 的输出目录分开（`bin` 与 `bin\delphi`），否则同名 `.exe` 会互相覆盖。

---

## 5. 脚本语言要点

### 5.1 语句与注释

- 语句以换行或 `;` 结束；空语句 `;` 合法。
- 四种注释：`// ...`、`# ...`、`(* ... *)`、`{ ... }`（花括号注释内不能再出现 `}`）。
- 顶层语句：`include`、`set`、`defaults`、`project`、`enumerate`、`discover`。

### 5.2 变量与 include

```
set out = '..\bin';             // 字符串变量
include 'common.pms';        // 引入共享设置
```

- 用 `${name}` 引用；未知变量原样保留并报告，不会静默变空串。
- `include` 文件里的相对路径相对于**被包含文件自身**的目录解析，而不是顶层脚本。
- 变量按文本展开，展开结果若为相对路径，再按使用处脚本的目录解析。

### 5.3 内置变量 `${zlib}`

pmmake 解析脚本时自动探测基础库根目录（包含 `PM.Define.inc` 的目录，兼容旧版 `Z.Define.inc`）：

1. 从脚本所在目录开始。
2. 对每个祖先目录 `d`：先看 `<d>\src\PM.Define.inc` 是否存在，存在则取 `<d>\src`；否则看 `<d>\PM.Define.inc`，存在则取 `d`；然后兼容检查 `<d>\src\Z.Define.inc` / `<d>\Z.Define.inc`。
3. 一直向上直到卷根。

因此脚本里写 `unitpath = '${zlib}';` 即可在两种布局下通用：

- 发布仓库：`<repo>\examples\...` → 向上命中 `<repo>\src\PM.Define.inc` → 取 `<repo>\src`。
- 作者工作树：`<core-lib>\pascal_make_tool\examples\...` → 向上命中 `<core-lib>\Z.Define.inc` → 取 `<core-lib>`（旧布局兼容）。

需要指向别处时显式覆盖：`set zlib = '..\third_party\zlib';`。

注意：FPC 不接受盘符根目录作为 unit path（`-FuX:\` 会报 `Path "<core-lib>" not found`），请指向具体子目录或链接目录。

### 5.4 defaults 与继承

`defaults begin ... end` 定义后续所有工程（包括 `include` 进来的、`discover` 生成的）继承的初始值；每个 `project` 内可覆盖任意属性。`discover` 块体内部也可以写属性，作用于它发现的每个工程。

### 5.5 关键属性速查

| 属性 | 说明 |
|---|---|
| `source` | 入口源码。`*.lpr` → `.lpi`，`*.dpr` → `.dproj`；可同时列多个。 |
| `unit` / `units` | 登记进工程文件的额外单元（同时会带上同名 `.lfm` 资源节点）。 |
| `unitpath` / `unitpaths` / `searchpath` | 单元搜索路径；重复目录自动去重。Lazarus 总是写入 `.lpi`；Delphi 只有 `emitpaths = on` 才写入 `.dproj`。 |
| `emitpaths` | `auto`（默认，Delphi 不写搜索路径）/ `on`（写相对 `unitpath`）/ `off`（永不写）。没有全局 Delphi 库路径时必须用 `on`。 |
| `kind` / `apptype` | `console` / `vcl` / `fmx` / `lcl` / `auto`；GUI 工程配 `apptype = gui`。 |
| `scan` / `scandepth` / `scanskip` / `scandir` | 递归扫描源码目录，把含单元的文件夹追加为搜索路径。 |
| `modes` / `defaultmode` | 默认生成 `Debug, Release`；`defaultmode` 未写时默认第一个模式 `Debug`，随仓库示例都显式写 `defaultmode = Release`。 |
| `optimize` / `debuginfo` | 优化等级 0..3；调试信息 `on`/`off`/0..3。 |
| `output` / `intdir` | 输出目录 / 中间目录。 |
| `requires` / `packages` / `define` | 额外 Lazarus 包 / Delphi 包 / 条件定义。 |
| `platforms` | Delphi 目标平台 `win32, win64`（默认两者）。 |
| `dpi` | 写进 `.lpi` 的设计期 DPI。 |
| `tester` | `off`（默认）/ `on` / `both` / `delphi` / `lazarus`：自动生成只编译不运行的 tester（`tester.dpr`+`.dproj` 与/或 `tester.lpr`+`.lpi`）。 |
| `testerdir` / `testername` | tester 输出目录（相对脚本）/ tester 文件基名（默认 `tester`）。 |

完整属性表见 [README.md](README.md#工程属性)。

### 5.6 discover：自动接管整棵目录树

```
discover 'projects' begin
  depth    = 6;
  kinds    = both;
  missing  = generate;
  existing = correct;
  kind     = auto;
end
```

- 遍历 `projects` 下的 `.lpr` / `.dpr`，为缺失的生成工程文件；已存在的按 `existing` 策略处理。
- `kind = auto`：`.lpr` 旁有 `.lfm` 判为 LCL 窗体，`.dpr` 旁有 `.dfm` 判为 VCL 窗体，否则控制台。
- `existing = correct` 只改脚本负责的部分（编译选项、构建模式、工具路径），保留图标、版本信息、额外单元和手工修改；已经正确的文件保持不动（计入 `kept`）。
- 第二次运行是幂等的。

---

## 6. 路径语义与输出目录

- **脚本里的相对路径**：一律相对于写着它的 `.pms` 文件目录解析。
- **生成的工程文件里**：全部转换为相对于该工程文件所在的目录。无法相对化的路径会告警，不会硬写绝对路径。
- **`output`**：相对脚本解析，写入工程文件时再换算成相对工程文件目录。
- **`intdir`**：按原文写入工程文件，即相对于工程文件（`.lpi`/`.dproj`）所在目录。建议每个工程用独立中间目录，避免不同工程互相污染 `.ppu` / `.dcu`。
- **推荐布局**：源码在 `src\`，构建脚本在 `scripts\`，输出放在 `bin\`（FPC）与 `bin\delphi\`（Delphi），中间文件放在 `build\<name>`，并把这些输出目录写进 `.gitignore`。

---

## 7. 命令行选项与退出码

```
pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]
                [--ignore-env] [--verbose] [--quiet]
pmmake --doctor [--report=<file>]
pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]
                [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]
pmmake --tester=<dir> [--target=lpi|dproj|both] [--mode=NAME] [--tester-keep]
pmmake --help
```

- `--dry-run`：只解析与报告，不写文件。
- `--dump`：打印解析后的工程模型（可用于检查变量展开结果，例如 `modes = Debug (default), Release`）。
- `--build`：写完后逐个编译；配合 `--mode=Release`、`--rebuild`。
- `--build-tree=<dir>`：不写脚本也能批量构建目录树下所有 `.lpi` / `.dproj`；可加 `--jobs=N` 并行、`--target` 限定种类、`--depth` 限制深度、`--log-dir` 保存单工程完整日志。
- `--tester=<dir>`：静默编译验证。扫描指定目录下的 `.pas` / `.pp`，临时生成 tester，调用 Delphi / Lazarus 编译器（只编译，从不运行），结束后清理临时文件。`--target` 限制只测 `lpi` / `dproj` / `both`，`--tester-keep` 保留临时目录。不需要 `.pms` 脚本。
- 退出码：`0` 成功；`1` 至少一个工程写入/构建失败；`2` 用法错误。

脚本里显式生成 tester（只编译不运行）：

```
project MyLib begin
  kind     = console;
  tester   = both;       // off | on | both | delphi | lazarus
  unit     = 'src\MyUnit.pas';
  unitpath = 'src';
end
```

纯单元库可以没有 `.dpr` / `.lpr`，只要登记了 `unit` 或开启 `scan = on` 并设置 `tester` 就能生成；`tester = on` 跟随工程已有目标，`both` 强制生成 Delphi 与 Lazarus 两套。配合 `--build` 时 tester 会被编译，仍不会运行。

脚本 + 树构建组合：

```bat
%PM% examples\autogen_pack\autogen.pms
%PM% --build-tree=examples\autogen_pack --mode=Release --jobs=4
```

---

## 8. 图形界面（pmmake_gui.exe）

```bat
<temp>\Z-PasMake\bin\pmmake_gui.exe
```

中文图形工作台，界面在 `gui\PM.UI.Main.lfm`（四个标签页），逻辑在 `PM.UI.Main.pas`、`PM.UI.Session.pas`、`PM.UI.Worker.pas`，引导文案在 `PM.UI.Guide.inc`；控件全部带 `Anchors`，缩放窗口自动重排。

**第一次用，照着四步走：**

1. 看右上角的“编译器：…”。想知道细节就点 **环境自检**（或到“③ 运行与检查”页点同名按钮）。
2. 到“① 目录与参数”页点 **＋ 添加目录…**，选中源码根目录。左侧会多一行，右侧默认只显示“基础设置”四项且已填好默认值；单元引用路径会自动扫描（两层内含 `.pas` 的子文件夹，优先 `src`），不够就点 **自动识别引用路径** 或行尾 **浏览…** 补。改完任何一项都点右上角 **✔ 保存修改到列表**（需要改高级项时点“高级选项 → 展开 / 收起”）。
3. 切到“② 脚本预览”，看一眼自动生成的 `.pms` 脚本。默认保存在第一个目录下的 `pmmake.pms`，也可点“选择保存位置…”换地方。
4. 切到“③ 运行与检查”：先点 **▶ 试运行预览** 确认识别到的工程数量，再点 **生成工程文件** 或 **生成并编译**。

**各页要点：**

- ① 目录与参数：可连续添加多个目录；**移除所选目录** 只删列表项不删文件；**保存配置… / 载入配置…** 把整个列表存成 `.pmw`。右侧默认只露出基础设置（源码目录、kind、生成对象、已有工程策略），默认值已选好；源码目录、单元引用路径、输出目录、中间目录旁都有 **浏览…**，选文件夹后自动换算成相对源码目录的路径。单元引用路径在添加目录时自动识别，可点 **自动识别引用路径** 重扫；深度、输出/中间目录、构建模式、tester、emitpaths、define、scan 等都收在 **高级选项** 折叠面板里，右上角 **恢复推荐默认值** 可一键还原（保留源码目录和引用路径）。
- ② 脚本预览：**刷新预览**、**复制脚本**、**保存脚本到磁盘**；**打开外部脚本…** 切到一份手写的 `.pms`，**回到目录列表生成** 切回自动模式。生成的脚本带中文注释，与命令行 `pmmake.exe` 完全兼容。
- ③ 运行与检查：**▶ 试运行预览**（`--dry-run`）、**生成工程文件**、**生成并编译**、**编译目录内已有工程**（`--build-tree`）、**语法检查（只编译不运行）**（`--tester`）、**环境自检**（`--doctor`）。可设模式、全量重建、并行任务数、保留 tester 临时目录、忽略环境闸门和操作目录；日志可复制、保存、清空。
- ④ 使用引导：内置 96 行中文说明（三件事、四步走、每个参数、按钮与命令行对照、常见问题、小技巧）。

无人值守（自动化验证 / 截图自检）：

```bat
pmmake_gui.exe --doctor --shot=<temp>\gui_doctor.bmp
pmmake_gui.exe --add-dir=examples\hello --out=<temp>\pmmake.pms --write-script --run=dry --page=0 --shot=<temp>\gui_dirs.bmp
pmmake_gui.exe --generate=examples\pack\pack.pms --run=build --mode=Release --ignore-env --page=2 --shot=<temp>\gui_run.bmp
```

- **`--doctor`**：点“环境自检”并把报告填进日志区。
- **`--report=<file>`**：保存日志全文到文件（隐含 `--doctor`）。
- **`--generate=<script>`**：切到外部脚本并填入 `<script>`，再执行 `--run=`（默认生成）。
- **`--preview` / `--build`**：等价于 `--run=dry` / `--run=build`。
- **`--mode=<name>`**：选择构建模式（`Debug` / `Release`）。
- **`--ignore-env`**：忽略环境闸门。
- **`--add-dir=<dir>`**：添加一个目录，可重复多次。
- **`--out=<file.pms>`**：设置脚本保存位置。
- **`--write-script`**：把脚本写入磁盘。
- **`--run=dry|gen|build|tree|tester|doctor`**：依次执行对应按钮的动作。
- **`--rundir=<dir>`**：设置“操作目录”（给 tree / tester 用）。
- **`--load-session=<file.pmw>` / `--save-session=<file.pmw>`**：载入 / 保存工作台配置。
- **`--page=<0..3>`**：最后切到指定标签页。
- **`--show-adv`**：自动展开“高级选项”面板（用于截图检查展开后的布局）。
- **`--shot=<file.bmp>`**：截图并写 `<file.bmp>.txt` 轨迹后退出。
- **`--wait=<ms>`**：退出前在屏幕停留指定毫秒。

---

## 9. 示例工程逐个跑

先按[构建文档](BUILD.md)构建工具，然后设置 `set PM=<temp>\Z-PasMake\bin\pmmake.exe`。

| 示例 | 命令 | 生成 | 预期 |
|---|---|---|---|
| `examples\hello` | `%PM% examples\hello\script\hello.pms --build --mode=Release` | 1 `.lpi` + 1 `.dproj` | 2 个工程构建成功；两个 exe 分别打印 `lazarus build ok...` / `delphi build ok...` |
| `examples\lclapp` | `%PM% examples\lclapp\script\lclapp.pms --build --mode=Release` | 1 `.lpi` | LCL 窗体程序构建成功 |
| `examples\vclapp` | `%PM% examples\vclapp\script\vclapp.pms --build --mode=Release` | 1 `.lpi` + 2 `.dproj` | VCL 窗体 + 控制台工具构建成功 |
| `examples\pack` | `%PM% examples\pack\pack.pms --build --mode=Release` | 5 `.lpi` + 2 `.dproj` | 7 个工程构建成功；控制台程序输出 `RESULT: PASS` |
| `examples\autogen_pack` | `%PM% examples\autogen_pack\autogen.pms --build --mode=Release` | 8 `.lpi` + 6 `.dproj` | 14 个源码工程被发现、生成并构建成功 |

控制台程序自检：

```bat
examples\pack\bin\pack_hello.exe
examples\pack\bin\delphi\pack_hello.exe
examples\pack\bin\pack_args.exe --n=7 --selftest
examples\pack\bin\pack_scan.exe
examples\pack\bin\pack_zlib.exe
```

GUI 自检（自动点击按钮、截图、打印 `RESULT: PASS`）：

```bat
examples\pack\bin\pack_lcl.exe        --auto --log=..\shots\lcl.log --shot=..\shots\lcl.bmp
examples\pack\bin\delphi\pack_vcl.exe --auto --log=..\shots\vcl.log --shot=..\shots\vcl.bmp
```

`examples\autogen_pack` 签入时只有 `.lpr/.dpr/.pas/.lfm/.dfm`，所有 `.lpi/.dproj` 都是运行脚本时由 `discover` 生成的；再次运行显示 `corrected=0 kept=14`。

---

## 10. 在自己的项目里使用

1. **放置工具**：把 `pmmake.exe` 放到 `PATH` 或固定目录，例如 `<temp>\Z-PasMake\bin`。
2. **写脚本**：每个产品或每个目录一份 `.pms`，公共设置放 `common.pms` 用 `include` 引入。
3. **分输出目录**：FPC 输出 `bin\`，Delphi 输出 `bin\delphi\`，中间目录每个工程独立。
4. **Delphi 搜索路径**：
   - 依赖 IDE 全局库路径时保持 `emitpaths = auto`；
   - 需要在干净机器或 CI 上 msbuild 时设 `emitpaths = on`，让 `.dproj` 自包含相对 `unitpath`。
5. **链接基础库**：`unitpath = '${zlib}';`，让 pmmake 自动定位随仓库分发的 PM 基础库；不放在祖先目录时用 `set zlib = '...'` 指定。
6. **只做生成**：把 `pmmake xxx.pms` 接入你的构建前步骤；要生成+编译就用 `--build --mode=Release`。
7. **CI / 无人值守**：先 `--doctor`，再 `pmmake script --build --mode=Release --quiet`，检查退出码。
8. **不要手改生成文件**：工具只修正自己负责的字段，手改的部分虽能保留，但 `pmmake` 重跑会刷新编译选项和路径。

---

## 11. 故障排查与常见错误

| 现象 | 原因与处理 |
|---|---|
| `pmmake` 拒绝生成 `.dproj` / `.lpi` | 本机缺少 Delphi 或 Lazarus。安装工具链，或临时加 `--ignore-env`（这只跳过检查，编译仍需要真实工具链）。 |
| 命令行报找不到 `lazbuild.exe` / `MSBuild.exe` | 检查安装目录和 `PATH`；按[构建文档](BUILD.md)使用实际完整路径，或把工具目录加入 `PATH`。 |
| `lazbuild` 报 `Path "<core-lib>" not found` | FPC 不能搜索盘符根目录；把 `unitpath` 指向其下的真实子目录（或用目录链接）。 |
| `msbuild` 报找不到 Z 单元 | `.dproj` 未写 `DCC_UnitSearchPath`。在脚本里给 Delphi 工程加 `emitpaths = on` 并重新生成。 |
| `lazbuild` 找不到某个构建模式 | `.lpi` 里没有该模式；重新用脚本生成，或用 `--bm=Release` 对应脚本 `defaultmode = Release`。 |
| 脚本报 `defaultmode "..." is not one of the declared modes` | `defaultmode` 必须是 `modes` 列表中存在的名字。 |
| 脚本报 `unexpected token` / 行号 | 脚本语法错误；检查是否漏了引号、逗号或 `begin/end`；报错带脚本路径与行号。 |
| 路径解析意外 | 记住相对路径按**脚本文件所在目录**解析，不是按当前工作目录；`include` 文件按被包含文件自身目录解析。 |
| Delphi 工程文件名重复覆盖 exe | 同一源码文件夹同时构建 `.lpi` 与 `.dproj` 时，把两个工程的 `output` 分开（参考 `examples\hello`、`examples\pack\01_hello`）。 |
| 生成结果与上次不一致 | 检查是否只改动了脚本路径或手改了工程文件；正常重复生成应逐字节一致（`--dump` 可辅助核对）。 |
| 控制台中文路径乱码 | 使用 UTF-8/系统代码页一致的终端；pmmake 内部路径均为 `UnicodeString`。 |

遇到脚本或生成器行为异常时，按“开 Log 大法”的思路：先用 `--verbose`、`--dry-run`、`--dump` 留下诊断信息，再定位问题。

---

## 12. 设计约束与注意事项

- **零绝对路径**：脚本、生成的工程文件、工具链查找都尽量不含绝对路径；工具链路径只从环境变量或系统默认位置发现。
- **环境闸门**：防止在缺少编译器的机器上悄悄生成无法使用的工程文件。
- **稳定幂等**：GUID 由工程路径推导；重复生成不改文件时间戳、不产生无意义 diff。
- **最小改写**：修正已有工程文件时逐项替换，不整体重排，保留用户自定义内容。
- **跨平台说明**：当前发布与实测环境为 Windows + Lazarus 4.8/FPC 3.2.2 + Delphi 37.0；源码中的路径分隔符已统一为平台分隔符（`PSep`），但 Linux/macOS 上的实际构建仍需自行验证。
- **中间文件隔离**：所有编译中间文件与可执行文件应输出到独立目录（例如 `<temp>` 或各工程自己的 `build\`），不要写进公共目录。

---

许可证：MIT（见 `LICENSE`）。