# Z-PasMake（pmmake）

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net/](https://zpascal.net/) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/Z-PasMake/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

> **开发理念：以人类为中心，借助 AI 的力量。** 老张的所有项目都坚持这一原则：离开 AI 之后，人类仍然可以胜任并接手现有的开发。例如，你现在使用一个仓库的代码继续开发，可以完全脱离 AI，依靠源码、文档和常规工程流程独立完成；AI 只是加速开发的力量，不是接手项目的门槛。

> 语言切换：[English README](README_en.md) ｜ [构建文档（中文）](BUILD.md) ｜ [Build Guide (English)](BUILD_en.md) ｜ [使用指南（中文）](USAGE.md) ｜ [Usage Guide (English)](USAGE_en.md) ｜ [LLM 入口](llm.txt)

`pmmake` 是一个面向 Object Pascal 的小型工程文件生成器与构建驱动工具。
它从一份纯文本 `.pms` 脚本生成两大主流工具链所需的原生工程文件，并且可以直接调用编译器完成构建：

- **Lazarus / FPC** —— 在 `.lpr` 旁边生成 `.lpi`
- **Delphi** —— 在 `.dpr` 旁边生成 `.dproj`（msbuild / dcc32 / dcc64）

同一份脚本既可以驱动单个程序，也可以驱动一批共享默认配置的程序，还可以递归扫描并接管整棵源码树。写进生成工程文件的每一条路径都是**相对于该工程文件自身**的相对路径；仓库是自包含的，可以整体复制到其他目录或机器而不需要修改。

工具本身使用 Object Pascal 编写，同时支持 FPC 3.2.2（Lazarus 4.x）和 Delphi（已用 Delphi 37.0 实测）编译，并链接随仓库一起分发的 `src\` 中的 PM 基础库。

---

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
pmmake.pms             工具自身的工程文件生成脚本
BUILD.md / BUILD_en.md   中文与英文构建文档
USAGE.md / USAGE_en.md    中文与英文使用指南
README_en.md              英文版 README
llm.txt                   面向 LLM 的精简入口文档
LICENSE                   MIT
```

`src\` 中的 PM 基础库单元属于本仓库的一部分；任何工程文件或脚本都不引用仓库之外的路径。

---

## 构建

完整环境要求、官方下载地址、依赖与逐行操作见[构建文档](BUILD.md)。核心命令：

```bat
cd /d <repos>\Z-PasMake
if not exist <temp>\Z-PasMake\cli\units mkdir <temp>\Z-PasMake\cli\units
if not exist <temp>\Z-PasMake\gui\units mkdir <temp>\Z-PasMake\gui\units
if not exist <temp>\Z-PasMake\bin mkdir <temp>\Z-PasMake\bin
<Lazarus>\lazbuild.exe cli\pmmake.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\cli\units --opt=-FEC:\Temp\Z-PasMake\bin
<Lazarus>\lazbuild.exe gui\pmmake_gui.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\gui\units --opt=-FEC:\Temp\Z-PasMake\bin
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" pmmake.pms
```

Delphi 版命令行构建与 MSBuild 路径说明见[构建文档](BUILD.md)。`pmmake.pms` 会原地重写 `cli\pmmake.lpi`、`cli\pmmake.dproj` 和 `gui\pmmake_gui.lpi`；重复生成得到逐字节一致的文件（GUID 稳定、无时间戳）。

---

## 命令行参考

```
pmmake <script> [--dry-run] [--dump] [--build [--mode=NAME] [--rebuild]]
                [--ignore-env] [--verbose] [--quiet]
pmmake --doctor [--report=<file>]
pmmake --build-tree=<dir> [--jobs=N] [--mode=NAME] [--rebuild]
                [--target=lpi|dproj|both] [--depth=N] [--log-dir=<dir>]
pmmake --tester=<dir> [--target=lpi|dproj|both] [--mode=NAME] [--tester-keep]
```

**`--dry-run`**：含义：只解析脚本并报告将要写入什么，不写任何文件。

**`--dump`**：含义：打印解析出的工程模型。

**`--build`**：含义：写完工程文件后立刻编译（`.lpi` 用 lazbuild，`.dproj` 用 msbuild）。

**`--mode=NAME`**：含义：`--build` 使用的构建配置（`Debug`、`Release` 或脚本里命名的模式）。

**`--rebuild`**：含义：与 `--build` 连用：强制全量重建（lazbuild 加 `-B`）。

**`--ignore-env`**：含义：即使本机无法构建也照样写出工程文件。

**`--verbose`**：含义：输出详细级别日志。

**`--quiet`**：含义：只输出警告和错误。

**`--doctor`**：含义：检查本机 FPC、Lazarus、Delphi、dcc 编译器和 msbuild 并输出报告。

**`--report=<file>`**：含义：与 `--doctor` 连用：同时把报告保存为纯文本文件。

**`--build-tree=<dir>`**：含义：不依赖脚本，构建 `<dir>` 下所有 `.lpi` / `.dproj`。

**`--jobs=N`**：含义：与 `--build-tree` 连用：并行任务数（1..64，默认等于 CPU 核数）。

**`--target=lpi|dproj|both`**：含义：与 `--build-tree` 或 `--tester` 连用：限制只处理某类工程。

**`--depth=N`**：含义：与 `--build-tree` 连用：限制目录遍历深度。

**`--log-dir=<dir>`**：含义：与 `--build-tree` 连用：为每个工程保留完整日志。

**`--tester=<dir>`**：含义：静默编译验证模式：扫描目录下的 `.pas` / `.pp`，临时生成只用于编译的 tester 工程并调用 Delphi / Lazarus 编译器（只编译，从不运行），结束后自动清理临时文件。

**`--tester-keep`**：含义：与 `--tester` 连用：保留临时 tester 目录用于排查。

**`--help`**：含义：打印用法。

脚本里的 `discover` 块可以和 `--build-tree` 配合使用：先由脚本生成或修正工程文件，再构建整棵树。

退出码：`0` = 全部工程文件写入成功（且请求的构建全部成功）；`1` = 至少有一处失败；`2` = 用法错误。`--doctor` 在至少有一种可用工具链时退出码为 `0`。

典型运行方式（先设置 `set PM=<temp>\Z-PasMake\bin\pmmake.exe`）：

```bat
%PM% pmmake.pms --verbose
%PM% pmmake.pms --build --mode=Release
%PM% --doctor
%PM% --build-tree=examples\pack --mode=Release --jobs=4 --log-dir=<temp>\Z-PasMake\logs
```

普通运行的输出是一行摘要：

```
projects=3 dproj=1 lpi=2 failed=0 warnings=0
builds=3 buildfailed=0
testers=2 testerbuilds=2 testerbuildfailed=0   (仅在脚本请求 tester 或 --build 编译 tester 时打印)
corrected=0 kept=0            (仅在执行了 discover 扫描后打印)
```

### 编译检查 tester（只编译不运行）

对于只想确认代码能否被编译器通过的库或单元集合，pmmake 可以自动生成 `tester` 工程：

- Delphi：`tester.dpr` + `tester.dproj`
- Lazarus / FPC：`tester.lpr` + `tester.lpi`

tester 源码是一个 `uses` 工程全部已登记单元的 console 程序。pmmake 只调用编译器检查语法和依赖，**从不运行**生成的 exe。

**方式一：脚本显式生成。** 在 `project` 或 `defaults` 里写：

```
project MyLib begin
  kind      = console;
  tester    = both;          // off | on | both | delphi | lazarus
  unit      = 'src\MyUnit.pas';
  unitpath  = 'src';
end
```

`tester = on` / `auto` 跟随工程已有的编译器目标；`tester = both` / `all` 同时生成 Delphi 和 Lazarus 两套；`tester = delphi`（别名 `dpr`、`dproj`）只生成 Delphi 一套；`tester = lazarus`（别名 `lpr`、`lpi`、`fpc`）只生成 Lazarus 一套；默认 `off`。`testerdir = 'tester'` 可以指定 tester 文件所在目录（相对脚本解析），`testername = 'mytest'` 可以修改文件基名（默认 `tester`）。纯单元库工程即使没有 `.dpr` / `.lpr`，只要有 `unit` 列表或 `scan = on` 并开启 `tester`，也能生成 tester 并验证。配合 `--build` 时 tester 会被编译，但依然不会运行。

**方式二：静默验证目录。**

```bat
pmmake --tester=src --target=both --mode=Release
```

pmmake 扫描指定目录下的 `.pas` / `.pp`，在临时子目录生成 tester、调用编译器，然后删除临时目录。`--target` 可选 `lpi`、`dproj` 或 `both`（默认 `both`）；`--tester-keep` 保留临时目录。该模式不需要 `.pms` 脚本；缺少的工具链会报告为 `skipped`，只要至少一个目标编译通过且没有失败就返回退出码 0。

---

## GUI 参考（`pmmake_gui.exe`）

`pmmake_gui.exe` 是中文图形工作台：不用背命令行，选目录、点按钮就能把一批 Pascal 源码变成 `.lpi` / `.dproj`，并直接编译、做语法检查。
界面全部来自 `gui\PM.UI.Main.lfm`（四个标签页），逻辑在 `PM.UI.Main.pas`、`PM.UI.Session.pas`、`PM.UI.Worker.pas`，引导文案在 `PM.UI.Guide.inc`；缩放窗口时布局自动重排。

四页按“① 选目录 → ② 看脚本 → ③ 跑起来 → ④ 看引导”排列；顶部显示编译器检测结果，底部状态栏给出每次操作的结论。

**① 目录与参数**：左边是已添加的工程目录列表，右边是所选目录的全部参数，每项旁边都有一句中文说明。

- **＋ 添加目录…**：选一个 Pascal 源码根目录，工作台会自动扫描两层以内所有含 `.pas` 的子文件夹（优先 `src`）填进单元引用路径；可以连续添加多个目录，各自参数互不影响。
- **移除所选目录**：把当前目录从列表删掉（不删除磁盘上的文件）。
- **载入配置… / 保存配置…**：把整个目录列表与参数存成 `.pmw` 文件，下次直接载入继续干活。
- 右侧默认只显示 **① 基础设置** 四项：源码目录、工程类型（kind，默认自动判断）、生成对象（双端 / 只生成 .lpi / 只生成 .dproj）、已有工程（修正 / 保持 / 重写），默认值已经选好，选完源码目录就能直接干活。
- **浏览… 按钮**：源码目录、单元引用路径、输出目录、中间目录旁边都有“浏览…”，点一下选文件夹，自动换算成相对源码目录的路径（跨盘时退回绝对路径并提示）。
- 单元引用路径：添加目录时自动识别；**自动识别引用路径** 可重新扫描并合并新增；右侧输入框可手填（如 `..\common\src`），**添加** / **删除所选** / **浏览…** 随手增减。
- **高级选项**（默认折叠，点“展开 / 收起”查看）：递归深度、输出目录、中间目录、构建模式与默认模式、语法检查（tester）、Delphi 搜索路径（emitpaths）、条件定义、递归扫描（scan）与扫描深度；右上角 **恢复推荐默认值** 一键填回推荐值（保留源码目录和引用路径）。
- 改完任何一项点右上角 **✔ 保存修改到列表**，左边列表与“② 脚本预览”会立刻更新。

**② 脚本预览**：显示按目录列表实时生成的 `.pms` 脚本（带中文注释，可直接交给命令行 `pmmake.exe` 运行，结果完全一致）。

- 脚本保存位置默认是第一个目录下的 `pmmake.pms`，可点 **选择保存位置…** 修改。
- **刷新预览**、**复制脚本**、**保存脚本到磁盘** 分别用于重算、拷贝、落盘。
- **打开外部脚本…** 可临时切到一份手写的 `.pms`（例如仓库示例自带的脚本）；**回到目录列表生成** 切回自动生成模式。

**③ 运行与检查**：动作在后台线程执行，日志实时滚动，干完状态栏给出结论。

- **▶ 试运行预览**：只解析不写文件（对应 `--dry-run`）。
- **生成工程文件**：把 `.lpi` / `.dproj` 写进源码目录。
- **生成并编译**：写入后立即调用 lazbuild / msbuild 编译验证。
- **编译目录内已有工程**：不生成，直接并行编译目录里现成的工程（对应 `--build-tree`）。
- **语法检查（只编译不运行）**：生成临时 tester 只编译不运行（对应 `--tester`），扫描目录内 `.pas` 验证语法与引用，结束自动清理。
- **环境自检**：检查本机 FPC、Lazarus、Delphi 与 msbuild（对应 `--doctor`）。
- 选项：编译模式（跟随脚本 / Debug / Release）、全量重建、并行任务数、保留 tester 临时目录、忽略环境闸门、操作目录（给后两个按钮单独指定目录）。
- 日志下方有 **复制日志**、**保存日志…**、**清空日志**。

**④ 使用引导**：内置 96 行中文说明——这个工具帮你做哪三件事、第一次用的四步走、每个参数的含义、按钮与命令行的对照、常见问题与小技巧。

无人值守开关（用于自动化验证与截图自检；原有开关继续有效，并新增了下表的后半部分）：

**`--shot=<file.bmp>`**：作用：把窗口截图保存为 `<file.bmp>`，同时写一份 `<file.bmp>.txt` 轨迹（含 `page=`、`entries=`、`status=`、`log_lines=` 与每条命令的结果），然后退出。

**`--wait=<ms>`**：作用：退出前让窗口在屏幕上停留 `<ms>` 毫秒。

**`--doctor`**：作用：点击 **环境自检**，把报告填进日志区。

**`--report=<file>`**：作用：把日志区全文保存到 `<file>`（隐含 `--doctor`）。

**`--generate=<script>`**：作用：切到外部脚本模式并填入 `<script>`，再执行 `--run=` 指定的动作（默认生成）。

**`--preview`** / **`--build`**：作用：等价于 `--run=dry` / `--run=build`。

**`--mode=<name>`**：作用：选择构建模式（`Debug` / `Release`）。

**`--ignore-env`**：作用：即使本机无法构建也写出工程文件。

**`--add-dir=<dir>`**：作用：像点了 **＋ 添加目录…** 一样把一个目录加进列表，可重复多次。

**`--out=<file.pms>`**：作用：设置脚本保存位置。

**`--write-script`**：作用：把脚本写入磁盘。

**`--run=dry|gen|build|tree|tester|doctor`**：作用：依次执行对应按钮的动作。

**`--rundir=<dir>`**：作用：设置“操作目录”（给 `tree` / `tester` 用）。

**`--load-session=<file.pmw>`** / **`--save-session=<file.pmw>`**：作用：载入 / 保存工作台配置。

**`--page=<0..3>`**：作用：最后切到指定标签页（0 目录与参数 / 1 脚本预览 / 2 运行与检查 / 3 使用引导）。

**`--show-adv`**：作用：自动展开“高级选项”面板（用于截图检查展开后的布局）。

**`--auto`**：作用：兼容旧脚本的保留开关，自动忽略。

例如（从零写脚本 → 试运行预览 → 切到引导页截图）：

```bat
pmmake_gui.exe --add-dir=examples\hello --add-dir=examples\lclapp --out=examples\pmmake.pms --write-script --run=dry --page=0 --shot=workbench.bmp
```

四页截图见文末[工作台界面截图](#工作台界面截图)。

---

## 脚本语言

脚本按行组织，语句以换行或 `;` 结束。

```
// line comment          # line comment (CMake style)
(* block comment *)      { block comment - no closing brace inside }

set out = '..\bin';             // 字符串变量，用 ${out} 引用
include 'common.pms';        // 引入共享设置（路径相对于包含者）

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

**`${zlib}`**：取值：基础库根目录的绝对路径。解析脚本时从脚本所在目录逐级向上，对每个祖先目录 `d` 依次检查：若 `<d>\src\PM.Define.inc` 存在则取 `<d>\src`；否则若 `<d>\PM.Define.inc` 存在则取 `d`；同时兼容旧布局 `<d>\src\Z.Define.inc` / `<d>\Z.Define.inc`。它让同一份脚本既能在发布仓库（库随仓库放在 `src\`），也能在作者工作树（库位于工具旁边的上级目录）中直接运行，无需改路径。脚本仍可用显式的 `set zlib = '...';` 覆盖它。

变量以 `${name}` 形式用在任何接受取值的位置。未知变量会原样保留在文本中并由生成器报告，而不是悄悄替换为空串。

### 工程属性

**`kind`**：取值：`console`、`vcl`、`fmx`、`lcl`、`auto`；含义：工程类型。`lcl` 会为 Lazarus 添加 LCL 包依赖；`auto`（discover 用）根据源文件旁的 `.lfm` / `.dfm` 判断。

**`apptype`**：取值：`console`、`gui`；含义：写入 `.dproj` / `.lpi` 的应用类型。

**`source`**：取值：一个或多个路径；含义：`*.dpr` 生成 `.dproj`，`*.lpr` 生成 `.lpi`；可以同时列出。

**`unit` / `units`**：取值：一个或多个路径；含义：登记到工程文件里的额外源码单元。

**`unitpath` / `unitpaths` / `searchpath`**：取值：目录列表；含义：单元搜索目录。Lazarus 总会写进 `.lpi`（`OtherUnitFiles`）；Delphi 仅在 `emitpaths = on` 时写进 `.dproj`。重复目录会自动去重。

**`define` / `defines`**：取值：名称列表；含义：额外的条件编译定义。

**`requires`**：取值：包名列表；含义：额外的 Lazarus 依赖包。

**`packages`**：取值：包名列表；含义：额外的 Delphi 包。

**`output` / `outdir`**：取值：目录；含义：可执行文件输出目录（相对脚本解析，写入工程文件时转换成相对工程文件的路径）。

**`intdir` / `dcuout` / `unitout`**：取值：目录；含义：编译中间目录，按原文相对工程文件写入。

**`icon`**：取值：`.ico` 路径；含义：应用程序图标。

**`platforms`**：取值：`win32`、`win64`；含义：Delphi 目标平台（默认两者都生成）。

**`optimize`**：取值：`0`..`3`；含义：优化等级。

**`debuginfo`**：取值：`on`、`off`、`0`..`3`；含义：调试信息等级（`on` = 完整）。

**`emitpaths`**：取值：`auto`（默认）、`on`、`off`；含义：是否把 `DCC_UnitSearchPath` 写进 `.dproj`。`auto` 对 Delphi 不写（依赖全局库路径构建）；`on` 写入相对 `unitpath` 列表；`off` 永不写入。Lazarus 的 `.lpi` 始终携带搜索路径。

**`scan`**：取值：`on`、`off`、`deep`；含义：递归扫描源码树，把含源码文件的子目录追加进单元搜索路径。

**`scandepth`**：取值：`0`..`32`（默认 6）；含义：扫描深度。

**`scanskip`**：取值：目录名列表；含义：扫描时额外跳过的目录名。

**`scandir`**：取值：目录；含义：主源文件目录之外的扫描根目录。

**`modes` / `configs` / `buildmodes`**：取值：名称列表；含义：要生成的构建配置（默认 `Debug, Release`）。

**`defaultmode` / `defaultconfig`**：取值：名称；含义：默认选中的配置（未声明时默认第一个模式 `Debug`；随仓库的示例脚本都显式写了 `defaultmode = Release`）。

**`dpi`**：取值：`96`、`120` 等；含义：写进 `.lpi` 的设计期 DPI。

**`delphi` / `lazarus`**：取值：显式源码路径；含义：覆盖某一目标的入口源码。

**`tester`**：取值：`off`（默认）、`on`、`auto`、`both`、`all`、`delphi`、`dpr`、`dproj`、`lazarus`、`lpr`、`lpi`、`fpc`；含义：自动生成只编译不运行的 tester 源码和工程文件。`on` / `auto` 跟随工程已有目标（纯单元库无主源码时生成两套）；`both` 强制同时生成 Delphi 与 Lazarus 两套。

**`testerdir`**：取值：目录；含义：tester 文件输出目录（相对脚本解析）；缺省写在主源码旁边，纯单元库工程缺省写在脚本目录。

**`testername`**：取值：文件名（不含路径分隔符）；含义：tester 源文件基名，默认 `tester`，因此默认文件是 `tester.dpr` / `tester.dproj` / `tester.lpr` / `tester.lpi`。

### `discover` 选项

**`discover 'dir'`**：取值：目录；含义：要遍历的根目录（相对脚本）。

**`depth`**：取值：数字；含义：在根目录之下搜索多少层。

**`kinds`**：取值：`both`、`dpr`、`lpr`；含义：允许生成哪类工程文件。

**`missing`**：取值：`generate`、`skip`；含义：没有工程文件时的行为。

**`existing`**：取值：`correct`、`keep`、`skip`；含义：已有工程文件时的行为：只重写工具负责的部分、保持不动、或忽略该源码。

**`kind`**：取值：同工程 `kind`；含义：被发现的工程使用的类型（`auto` = 根据窗体文件判断）。

修正已有工程文件时会保留脚本不负责的全部内容：图标、版本信息、额外的包、额外单元以及手工修改都会存活；只刷新编译选项、构建模式和工具路径。已经正确的文件不会被重写，计入 `kept`。

---

## 示例

每个示例目录都有自己的脚本，必要时附 README。先按[构建文档](BUILD.md)构建工具并设置 `set PM=<temp>\Z-PasMake\bin\pmmake.exe`；在仓库根目录运行示例：

```bat
set PM=<temp>\Z-PasMake\bin\pmmake.exe
%PM% examples\hello\script\hello.pms --build --mode=Release
%PM% examples\lclapp\script\lclapp.pms --build --mode=Release
%PM% examples\vclapp\script\vclapp.pms --build --mode=Release
%PM% examples\pack\pack.pms --build --mode=Release
%PM% examples\autogen_pack\autogen.pms --build --mode=Release
```

- `examples\hello` —— 最小控制台程序，分别由 FPC（`bin\hello.exe`）和 Delphi（`bin\delphi\hello.exe`）构建，真实链接 PM 基础库单元。
- `examples\lclapp` —— LCL 窗体（`.lfm` + `.pas`），带自检按钮。
- `examples\vclapp` —— VCL 窗体（`.dfm` + `.pas`）外加一个控制台工具，按适用情况覆盖 Delphi 与 FPC。
- `examples\pack` —— 一份脚本构建七个程序（控制台、目录扫描、基础库、LCL、VCL），每个程序正常时输出 `RESULT: PASS`。
- `examples\autogen_pack` —— 14 个只有源码的工程，由单个 `discover` 块生成。签入的源码树里没有 `.lpi` / `.dproj`，脚本按需创建。

控制台示例自带校验（成功输出 `RESULT: PASS`，失败退出码 1）；GUI 示例接受 `--auto`，可无人值守完成点击并自检。

更完整的逐项讲解、排错与实战建议见[使用指南](USAGE.md)。

---

## 设计说明

- **零绝对路径**：脚本和生成的工程文件中不出现绝对路径；工具会把每条路径转换成相对于工程文件的路径（无法相对的路径会给出警告而不是硬写盘符路径）。
- **输出稳定**：GUID 由工程路径推导而来，重复生成得到逐字节一致的文件，IDE 不会看到无意义变动。
- **最小改写**：生成的 `.dproj` / `.lpi` 是固定缩进的纯文本；修正已有文件时只做外科式修改，从不整体重排。
- **环境闸门**：机器上没有 Delphi 或没有 Lazarus 时，`pmmake` 拒绝写出对应的 `.dproj` / `.lpi`，除非显式传入 `--ignore-env`，避免悄悄产出没人能编译的工程文件。
- **Unicode 安全路径**：路径处理统一基于 `UnicodeString` 辅助函数，非 ASCII 目录名在 FPC 的 UTF-8 控制台下不会损坏。

---

## 版权与授权协议

本仓库的原创源码、脚本、演示与文档由老张（PassByYou888）编写，按根目录 [`LICENSE`](LICENSE) 的 **MIT License** 发布（Copyright (c) 2026 老张）；再分发时保留版权声明与许可声明及下述第三方归属。

`src/` 中包含以下第三方组件或历史来源（部分文件头在整理时被统一为 LaoZhang MIT，但不改变原权利归属）：`PM.Delphi.JsonDataObjects.pas`（JsonDataObjects，MIT，Copyright (c) 2015-2016 Andreas Hausladen）；`PM.MD5.pas` 及汇编（Peter Sawatzki / Maxim Masiutin 的公开工作，MPL-2.0 或 LGPL-3.0-or-later 双许可）；`PM.AES.pas`（历史来源注释：EldoS / Alexander Ionov）与 `PM.Int128.pas`（历史来源注释：eStreamSoftware/delphi-int128）；Blowfish 实现（mbed TLS 移植，Apache-2.0，ARM Limited）；Serpent 实现（官方参考实现移植，上游未附明确许可文本，列为残余风险）；Snappy 算法实现（Google Snappy，BSD-3-Clause）。第三方组件继续适用各自原许可，不应被表述为作者独家原创；商业分发前请核对并保留相应许可全文与归属声明。

本仓库按“现状”提供，不附带任何专利或权利无瑕疵担保。

---

## 环境要求

- Windows 10/11 x64
- Lazarus 4.x + FPC 3.2.2，用于 `.lpi` 工程（实测 Lazarus 4.8 / FPC 3.2.2）
- Delphi 10.3+（实测 37.0）+ MSBuild，用于 `.dproj` 工程

完整的环境下载地址、安装步骤、依赖说明与逐行命令见[构建文档](BUILD.md)。

---

## 技术体系构成

按项目源码文件归类：

- 工具链与发布工具体系（S20）
- 基础库体系（S01）

---

## 代码量统计

- 代码行（非空、非注释）：140,868 行
- 物理行：182,661 行
- 代码文件：180 个
- 语言构成：Pascal 140,868 行（100.0%）
- 统计口径：代码行为非空且非注释行，不统计二进制、窗体与工程描述文件。

---

## AI 重生成成本假设估算

> 说明：本仓库代码不一定是全部由 AI 生成，很多可能由人工编写；以下仅为“如果本项目全部代码由 AI 从零重新生成”的假设性估算，不代表实际发生费用。价格按 2026 年 12 月 API 标价（1 美元 ≈ 7.1 元人民币）；假设白天工作（不使用 DeepSeek 夜间空闲折扣），按统计学估算，平均每个项目会失败 3 次以上；这里按 3 次失败保守计算（1 次成功 + 3 次失败重试，共 4 次尝试），每轮尝试按源码 token 的输入 5 倍、输出 2 倍计算，不含缓存与 Batch 折扣。
>
> 所有项目都不是凭空造出来的，而是在反反复复的失败、跌倒与重试中不断尝试做出来的，这也是 AI 智能体开发项目的常态。在智能体与 AI 时代普及之前，作者经常推翻自己的设计与架构；每一次推翻都是一次进步，每一次推翻也都是从头再来。大家可以从 ZServer4D，以及从 ZNet 到 ZNetV2 等项目的演进中看到这种蛛丝马迹。

- 源码规模：约 1,757,698 tokens（按 3.34 字符/token 抽样换算）
- 假设 token 消耗：输入约 35,153,960 tokens、输出约 14,061,584 tokens
- DeepSeek（deepseek-v4-pro 白天价）：约 ¥696（$98.03）
- Claude（Claude Sonnet 5.5/5.6）：约 ¥1,498（$211）
- GPT（GPT-6.2 Sol）：约 ¥1,498（$211）

---

## 授权与法律风险自评清单

> 本清单为工程自评，不构成法律意见，也不构成权利无瑕疵担保；使用或分发前请阅读根 `LICENSE`、`THIRD_PARTY_NOTICES.md` 与 `LICENSES/`。

- **根许可**：MIT（见根目录 `LICENSE`）；第三方组件（如有）保留其原许可。
- **源码再分发**：保留根 `LICENSE`、版权声明、源文件头归属与第三方许可提示；修改第三方文件须保留原声明并注明修改。
- **二进制与模型分发**：随包附带本仓库的许可与第三方声明；若 Release 附件包含第三方库/模型，按上游要求附带其许可全文与归属。
- **商业/闭源分发**：可保留版权与许可声明后使用原创部分；如包含 GPL/LGPL/专有第三方文件，须先逐项核对其义务并替换或取得授权。
- **专利与标准**：如涉及编解码、算法、模型或行业标准，仓库许可不授予专利许可，商业分发前自行做 FTO/专利评估。
- **无担保**：软件按“现状”提供，不附带适销性、特定用途适用性或不侵权担保，使用风险自担。
- **结论**：如不能接受上述任一残余风险，请先替换相关组件、取得授权或停止使用/分发。

## 关于作者

**老张（QQ: 600585）** — 独立开发者（PassByYou888），长期维护 Z 系开源项目。项目与反馈：<https://github.com/PassByYou888>。

---

## 工作台界面截图

- ① 目录与参数：左边是已添加的目录，右边默认只显示四项基础设置，单元引用路径自动识别；高级选项默认折叠。
  ![](docs/gui/01_dirs.png)
- ① 目录与参数（展开高级选项）：递归深度、输出/中间目录、构建模式、tester、emitpaths、define、scan 全部带默认值与“浏览…”按钮。
  ![](docs/gui/05_advanced.png)
- ② 脚本预览：实时生成的 .pms 脚本，可直接交给命令行复用。
  ![](docs/gui/02_script.png)
- ③ 运行与检查：后台执行生成与编译，日志实时滚动，状态栏给出结论。
  ![](docs/gui/03_run.png)
- ④ 使用引导：内置的中文使用说明。
  ![](docs/gui/04_guide.png)
