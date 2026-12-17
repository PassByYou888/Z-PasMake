# Z-PasMake（pmmake）

> 语言切换：[English README](README_en.md) ｜ [使用指南（中文）](USAGE.md) ｜ [Usage Guide (English)](USAGE_en.md) ｜ [LLM 入口](llm.txt)

`pmmake` 是一个面向 Object Pascal 的小型工程文件生成器与构建驱动工具。
它从一份纯文本 `.script` 脚本生成两大主流工具链所需的原生工程文件，并且可以直接调用编译器完成构建：

- **Lazarus / FPC** —— 在 `.lpr` 旁边生成 `.lpi`
- **Delphi** —— 在 `.dpr` 旁边生成 `.dproj`（msbuild / dcc32 / dcc64）

同一份脚本既可以驱动单个程序，也可以驱动一批共享默认配置的程序，还可以递归扫描并接管整棵源码树。写进生成工程文件的每一条路径都是**相对于该工程文件自身**的相对路径；仓库是自包含的，可以整体复制到其他目录或机器而不需要修改。

工具本身使用 Object Pascal 编写，同时支持 FPC 3.2.2（Lazarus 4.x）和 Delphi（已用 Delphi 37.0 实测）编译，并链接随仓库一起分发的 `src\` 中的 PM 基础库。

## 仓库结构

```
cli\                      pmmake 命令行前端（.lpr / .dpr / .dproj / .lpi）
gui\                      pmmake 图形前端（LCL：PM.UI.Main.lfm + .pas、.lpi）
src\                      工具自身单元与随仓库分发的 PM 基础库单元（PM.*.pas / PM.Define.inc）
examples\hello\           一个控制台程序，生成两份工程文件（.lpi 和 .dproj）
examples\lclapp\          Lazarus LCL 窗口，.lfm + .pas
examples\vclapp\          Delphi VCL 窗口外加一个控制台工具
examples\pack\            一份脚本构建七个工程，覆盖两种编译器
examples\autogen_pack\    14 个只有源码的工程，由 discover 块自动发现并生成工程文件
pmmake.script             工具自身的工程文件生成脚本
make.cmd                  Windows 构建驱动：CLI / GUI / Delphi / gen / doctor
USAGE.md / USAGE_en.md    中文与英文使用指南
README_en.md              英文版 README
llm.txt                   面向 LLM 的精简入口文档
LICENSE                   MIT
```

`src\` 中的 PM 基础库单元属于本仓库的一部分；任何工程文件或脚本都不引用仓库之外的路径。

## 环境要求

- Windows（工具在 Windows 上构建和运行；PM.* 源码尽量避免 Windows 专属 API）
- Lazarus 4.x + FPC 3.2.2，用于 `.lpi` 工程（实测版本：Lazarus 4.8 / FPC 3.2.2）
- Delphi 37.0 + msbuild，用于 `.dproj` 工程（Delphi 10.3 及以上应当可用）
- `make.cmd` 会在 `PATH` 或 `C:\lazarus` 中查找 `lazbuild.exe`，在 `PATH` 或 Visual Studio 2022 目录下查找 `MSBuild.exe`；Delphi Studio 默认目录为 `C:\Program Files (x86)\Embarcadero\Studio\37.0`。可以通过环境变量 `LAZBUILD`、`DELPHI_BDS`、`MSBUILD_EXE` 覆盖。

## 构建

### 使用 `make.cmd`（Windows）

```bat
make.cmd            rem 等同于 "make.cmd all"：用 lazbuild 构建 CLI 和 GUI
make.cmd cli        rem cli\pmmake.lpi     -> %PMMAKE_OUT%\bin\pmmake.exe
make.cmd gui        rem gui\pmmake_gui.lpi -> %PMMAKE_OUT%\bin\pmmake_gui.exe
make.cmd delphi     rem cli\pmmake.dproj   -> %PMMAKE_OUT%\bin\delphi\pmmake.exe
make.cmd gen        rem 用构建好的 pmmake.exe 重新生成 pmmake.script 里的工程文件
make.cmd doctor     rem 输出本机工具链检查报告
make.cmd clean      rem 删除 %PMMAKE_OUT%
```

所有编译中间文件和可执行文件都输出到 `PMMAKE_OUT` 之下，默认是 `C:\Temp\Z-PasMake`，源码树保持干净。可以把 `PMMAKE_OUT` 指到别处：

```bat
set PMMAKE_OUT=D:\build\Z-PasMake
make.cmd all
```

### 直接用 lazbuild

`.lpi` 文件包含 `Release` 和 `Debug` 两种构建模式，输出目录均相对于 `.lpi` 自身：

```bat
lazbuild cli\pmmake.lpi --bm=Release
lazbuild gui\pmmake_gui.lpi --bm=Release
```

不修改工程文件、仅重定向输出目录时，追加编译器参数即可（后面的 `-FU` / `-FE` 生效）：

```bat
lazbuild cli\pmmake.lpi --bm=Release --opt=-FU..\out\cli --opt=-FE..\out\bin
```

### 直接用 Delphi

```bat
call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat"
msbuild cli\pmmake.dproj /t:Build /p:Config=Release /p:Platform=Win64
```

`cli\pmmake.dproj` 带有 `DCC_UnitSearchPath = ..\src`，因为 `pmmake.script` 设置了 `emitpaths = on`，所以不需要全局 Delphi 库路径也能用 `msbuild` 编译。

### 重新生成随仓库分发的工程文件

`cli\` 和 `gui\` 下的工程文件由工具自己生成：

```bat
make.cmd cli
make.cmd gen
```

`make.cmd gen` 运行 `pmmake.exe pmmake.script`，原地重写 `cli\pmmake.lpi`、`cli\pmmake.dproj` 和 `gui\pmmake_gui.lpi`。重复生成得到完全相同的文件（GUID 稳定、不含时间戳）。

## 命令行参考

```
pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]
                [--ignore-env] [--verbose] [--quiet]
pmmake --doctor [--report=<file>]
pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]
                [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]
```

| 选项 | 含义 |
|---|---|
| `--dry-run` | 只解析脚本并报告将要写入什么，不写任何文件。 |
| `--dump` | 打印解析出的工程模型。 |
| `--build` | 写完工程文件后立刻编译（`.lpi` 用 lazbuild，`.dproj` 用 msbuild）。 |
| `--mode=NAME` | `--build` 使用的构建配置（`Debug`、`Release` 或脚本里命名的模式）。 |
| `--rebuild` | 与 `--build` 连用：强制全量重建（lazbuild 加 `-B`）。 |
| `--ignore-env` | 即使本机无法构建也照样写出工程文件。 |
| `--verbose` | 输出详细级别日志。 |
| `--quiet` | 只输出警告和错误。 |
| `--doctor` | 检查本机 FPC、Lazarus、Delphi、dcc 编译器和 msbuild 并输出报告。 |
| `--report=<file>` | 与 `--doctor` 连用：同时把报告保存为纯文本文件。 |
| `--build-tree=<dir>` | 不依赖脚本，构建 `<dir>` 下所有 `.lpi` / `.dproj`。 |
| `--jobs=N` | 与 `--build-tree` 连用：并行任务数（1..64，默认等于 CPU 核数）。 |
| `--target=lpi\|dproj\|both` | 与 `--build-tree` 连用：限制只构建某类工程。 |
| `--depth=N` | 与 `--build-tree` 连用：限制目录遍历深度。 |
| `--log-dir=<dir>` | 与 `--build-tree` 连用：为每个工程保留完整日志。 |
| `--help` | 打印用法。 |

脚本里的 `discover` 块可以和 `--build-tree` 配合使用：先由脚本生成或修正工程文件，再构建整棵树。

退出码：`0` = 全部工程文件写入成功（且请求的构建全部成功）；`1` = 至少有一处失败；`2` = 用法错误。`--doctor` 在至少有一种可用工具链时退出码为 `0`。

典型运行方式：

```bat
bin\pmmake.exe pmmake.script --verbose
bin\pmmake.exe pmmake.script --build --mode=Release
bin\pmmake.exe --doctor
bin\pmmake.exe --build-tree=examples\pack --mode=Release --jobs=4 --log-dir=C:\Temp\Z-PasMake\logs
```

普通运行的输出是一行摘要：

```
projects=3 dproj=1 lpi=2 failed=0 warnings=0
builds=3 buildfailed=0
corrected=0 kept=0            (仅在执行了 discover 扫描后打印)
```

## GUI 参考（`pmmake_gui.exe`）

窗口是真正的 LCL 窗体，设计于 `gui\PM.UI.Main.lfm`（每个子控件都设置了 `Anchors`，缩放窗口时布局会跟着重排）。

- **Script file** / **Browse** —— 选择要处理的 `.script`
- **Mode** —— `(project default)`、`Debug`、`Release`
- **Preview** —— 试运行：只解析并报告将写入什么，不落盘
- **Generate** —— 写入工程文件；勾选 **Build after write** 后还会逐个编译
- **Dry run** / **Verbose log** / **Build after write** —— 选项开关
- **Check tools** —— 执行与 `pmmake --doctor` 相同的环境检查并显示完整报告
- **Copy report** / **Save report** —— 复制或保存报告文本
- 底部状态栏显示最近一次操作的结果

无人值守开关（用于自动化验证和无头运行）：

| 开关 | 作用 |
|---|---|
| `--doctor` | 点击 **Check tools**，把报告填进文本框。 |
| `--report=<file>` | 把文本框内容保存到 `<file>`（隐含 `--doctor`）。 |
| `--generate=<script>` | 把 `<script>` 填入输入框并点击 **Generate**。 |
| `--preview` | 生成前先点击 **Preview**。 |
| `--build` | 生成前勾选 **Build after write**。 |
| `--mode=<name>` | 生成前选择构建模式。 |
| `--ignore-env` | 即使本机无法构建也写出工程文件。 |
| `--shot=<file.bmp>` | 把窗口截图保存为 `<file.bmp>`，同时写一份 `<file.bmp>.txt` 轨迹文件，然后退出。 |
| `--wait=<ms>` | 退出前让窗口在屏幕上停留 `<ms>` 毫秒。 |

## 脚本语言

脚本按行组织，语句以换行或 `;` 结束。

```
// line comment          # line comment (CMake style)
(* block comment *)      { block comment - no closing brace inside }

set out = '..\bin';             // 字符串变量，用 ${out} 引用
include 'common.script';        // 引入共享设置（路径相对于包含者）

defaults begin                  // 被下面每个工程继承
  kind      = console;
  unitpath  = '${zlib}';        // 内置变量：包含 PM.Define.inc 的目录
  output    = '${out}';
  optimize  = 2;
  debuginfo = on;
end

project Hello begin
  source = '..\src\hello.dpr', '..\src\hello.lpr';
  unit   = '..\src\hello_util.pas';
end

discover 'projects' begin       // 遍历目录树，查找 .lpr / .dpr，生成或修正工程文件
  depth    = 6;
  kinds    = both;
  missing  = generate;
  existing = correct;
  kind     = auto;
end
```

脚本里的所有相对路径都相对于包含它的文件所在目录解析（顶层脚本或 `include` 指定的文件）。

### 内置变量

| 变量 | 取值 |
|---|---|
| `${zlib}` | 基础库根目录的绝对路径。解析脚本时从脚本所在目录逐级向上，对每个祖先目录 `d` 依次检查：若 `<d>\src\PM.Define.inc` 存在则取 `<d>\src`；否则若 `<d>\PM.Define.inc` 存在则取 `d`；同时兼容旧布局 `<d>\src\Z.Define.inc` / `<d>\Z.Define.inc`。它让同一份脚本既能在发布仓库（库随仓库放在 `src\`），也能在作者工作树（库位于工具旁边的上级目录）中直接运行，无需改路径。脚本仍可用显式的 `set zlib = '...';` 覆盖它。 |

变量以 `${name}` 形式用在任何接受取值的位置。未知变量会原样保留在文本中并由生成器报告，而不是悄悄替换为空串。

### 工程属性

| 属性 | 取值 | 含义 |
|---|---|---|
| `kind` | `console`、`vcl`、`fmx`、`lcl`、`auto` | 工程类型。`lcl` 会为 Lazarus 添加 LCL 包依赖；`auto`（discover 用）根据源文件旁的 `.lfm` / `.dfm` 判断。 |
| `apptype` | `console`、`gui` | 写入 `.dproj` / `.lpi` 的应用类型。 |
| `source` | 一个或多个路径 | `*.dpr` 生成 `.dproj`，`*.lpr` 生成 `.lpi`；可以同时列出。 |
| `unit` / `units` | 一个或多个路径 | 登记到工程文件里的额外源码单元。 |
| `unitpath` / `unitpaths` / `searchpath` | 目录列表 | 单元搜索目录。Lazarus 总会写进 `.lpi`（`OtherUnitFiles`）；Delphi 仅在 `emitpaths = on` 时写进 `.dproj`。重复目录会自动去重。 |
| `define` / `defines` | 名称列表 | 额外的条件编译定义。 |
| `requires` | 包名列表 | 额外的 Lazarus 依赖包。 |
| `packages` | 包名列表 | 额外的 Delphi 包。 |
| `output` / `outdir` | 目录 | 可执行文件输出目录（相对脚本解析，写入工程文件时转换成相对工程文件的路径）。 |
| `intdir` / `dcuout` / `unitout` | 目录 | 编译中间目录，按原文相对工程文件写入。 |
| `icon` | `.ico` 路径 | 应用程序图标。 |
| `platforms` | `win32`、`win64` | Delphi 目标平台（默认两者都生成）。 |
| `optimize` | `0`..`3` | 优化等级。 |
| `debuginfo` | `on`、`off`、`0`..`3` | 调试信息等级（`on` = 完整）。 |
| `emitpaths` | `auto`（默认）、`on`、`off` | 是否把 `DCC_UnitSearchPath` 写进 `.dproj`。`auto` 对 Delphi 不写（依赖全局库路径构建）；`on` 写入相对 `unitpath` 列表；`off` 永不写入。Lazarus 的 `.lpi` 始终携带搜索路径。 |
| `scan` | `on`、`off`、`deep` | 递归扫描源码树，把含源码文件的子目录追加进单元搜索路径。 |
| `scandepth` | `0`..`32`（默认 6） | 扫描深度。 |
| `scanskip` | 目录名列表 | 扫描时额外跳过的目录名。 |
| `scandir` | 目录 | 主源文件目录之外的扫描根目录。 |
| `modes` / `configs` / `buildmodes` | 名称列表 | 要生成的构建配置（默认 `Debug, Release`）。 |
| `defaultmode` / `defaultconfig` | 名称 | 默认选中的配置（未声明时默认第一个模式 `Debug`；随仓库的示例脚本都显式写了 `defaultmode = Release`）。 |
| `dpi` | `96`、`120` 等 | 写进 `.lpi` 的设计期 DPI。 |
| `delphi` / `lazarus` | 显式源码路径 | 覆盖某一目标的入口源码。 |

### `discover` 选项

| 选项 | 取值 | 含义 |
|---|---|---|
| `discover 'dir'` | 目录 | 要遍历的根目录（相对脚本）。 |
| `depth` | 数字 | 在根目录之下搜索多少层。 |
| `kinds` | `both`、`dpr`、`lpr` | 允许生成哪类工程文件。 |
| `missing` | `generate`、`skip` | 没有工程文件时的行为。 |
| `existing` | `correct`、`keep`、`skip` | 已有工程文件时的行为：只重写工具负责的部分、保持不动、或忽略该源码。 |
| `kind` | 同工程 `kind` | 被发现的工程使用的类型（`auto` = 根据窗体文件判断）。 |

修正已有工程文件时会保留脚本不负责的全部内容：图标、版本信息、额外的包、额外单元以及手工修改都会存活；只刷新编译选项、构建模式和工具路径。已经正确的文件不会被重写，计入 `kept`。

## 示例

每个示例目录都有自己的脚本，必要时附 README。执行 `make.cmd all` 之后工具位于 `%PMMAKE_OUT%\bin\pmmake.exe`（默认 `C:\Temp\Z-PasMake\bin\pmmake.exe`）；在仓库根目录运行示例：

```bat
set PM=%PMMAKE_OUT%\bin\pmmake.exe
%PM% examples\hello\script\hello.script --build --mode=Release
%PM% examples\lclapp\script\lclapp.script --build --mode=Release
%PM% examples\vclapp\script\vclapp.script --build --mode=Release
%PM% examples\pack\pack.script --build --mode=Release
%PM% examples\autogen_pack\autogen.script --build --mode=Release
```

- `examples\hello` —— 最小控制台程序，分别由 FPC（`bin\hello.exe`）和 Delphi（`bin\delphi\hello.exe`）构建，真实链接 PM 基础库单元。
- `examples\lclapp` —— LCL 窗体（`.lfm` + `.pas`），带自检按钮。
- `examples\vclapp` —— VCL 窗体（`.dfm` + `.pas`）外加一个控制台工具，按适用情况覆盖 Delphi 与 FPC。
- `examples\pack` —— 一份脚本构建七个程序（控制台、目录扫描、基础库、LCL、VCL），每个程序正常时输出 `RESULT: PASS`。
- `examples\autogen_pack` —— 14 个只有源码的工程，由单个 `discover` 块生成。签入的源码树里没有 `.lpi` / `.dproj`，脚本按需创建。

控制台示例自带校验（成功输出 `RESULT: PASS`，失败退出码 1）；GUI 示例接受 `--auto`，可无人值守完成点击并自检。

更完整的逐项讲解、排错与实战建议见[使用指南](USAGE.md)。

## 设计说明

- **零绝对路径**：脚本和生成的工程文件中不出现绝对路径；工具会把每条路径转换成相对于工程文件的路径（无法相对的路径会给出警告而不是硬写盘符路径）。
- **输出稳定**：GUID 由工程路径推导而来，重复生成得到逐字节一致的文件，IDE 不会看到无意义变动。
- **最小改写**：生成的 `.dproj` / `.lpi` 是固定缩进的纯文本；修正已有文件时只做外科式修改，从不整体重排。
- **环境闸门**：机器上没有 Delphi 或没有 Lazarus 时，`pmmake` 拒绝写出对应的 `.dproj` / `.lpi`，除非显式传入 `--ignore-env`，避免悄悄产出没人能编译的工程文件。
- **Unicode 安全路径**：路径处理统一基于 `UnicodeString` 辅助函数，非 ASCII 目录名在 FPC 的 UTF-8 控制台下不会损坏。

## 许可证

MIT，见 `LICENSE`。