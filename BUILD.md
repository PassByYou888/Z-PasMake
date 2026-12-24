# Z-PasMake 构建文档

> 语言切换：[English Build Guide](BUILD_en.md) ｜ [中文 README](README.md) ｜ [使用指南](USAGE.md) ｜ [LLM 入口](llm.txt)

本文说明从源码构建 `pmmake.exe` 与 `pmmake_gui.exe` 所需的环境、下载地址、依赖关系和逐行命令。`make.cmd` 已移除，以下命令均在 Windows 命令提示符 `cmd.exe` 中执行。

## 1. 环境要求

| 目标 | 必需环境 | 说明 |
|---|---|---|
| 构建 `pmmake.exe`（命令行） | Lazarus 4.x + FPC 3.2.2 | 实测 Lazarus 4.8 / FPC 3.2.2，64 位 Windows |
| 构建 `pmmake_gui.exe`（图形界面） | Lazarus 4.x + FPC 3.2.2 + LCL | LCL 随 Lazarus 安装，不需要额外安装包 |
| 构建 `.lpi` / Lazarus 工程 | Lazarus 4.x + FPC 3.2.2 | `lazbuild.exe` 随 Lazarus 一起安装 |
| 构建 `.dproj` / Delphi 工程 | Delphi 10.3+（实测 37.0）+ MSBuild | 需要 Delphi 自带的 dcc 编译器和 `rsvars.bat` |
| 运行环境 | Windows 10/11 x64 | 生成的程序不依赖额外运行时组件 |

### 1.1 Lazarus 与 FPC 下载安装

- 官方下载页：<https://www.lazarus-ide.org/index.php?page=downloads>
- SourceForge 文件页：<https://sourceforge.net/projects/lazarus/files/>
- Free Pascal 独立下载页：<https://www.freepascal.org/download.html>

安装步骤：

1. 从官方页面下载 Windows 64 位 Lazarus 4.8 安装包（安装包内含 FPC 3.2.2）。
2. 按默认路径安装到 `<Lazarus>`；如果使用其他目录，后面命令中的 `<Lazarus>\lazbuild.exe` 需要改成实际路径。
3. 安装完成后验证：

```bat
<Lazarus>\lazbuild.exe --version
```

### 1.2 Delphi 与 MSBuild 下载安装

- Delphi 官方产品页（商业版、试用版或免费版本入口）：<https://www.embarcadero.com/products/delphi>
- Visual Studio Build Tools 2022：<https://visualstudio.microsoft.com/visual-cpp-build-tools/>
- Visual Studio 下载页：<https://visualstudio.microsoft.com/downloads/>
- MSBuild 文档：<https://learn.microsoft.com/visualstudio/msbuild/msbuild>

安装步骤：

1. 安装 Delphi 10.3 或更高版本（本仓库用 Delphi 37.0 实测）。
2. 确认 Delphi 的 `rsvars.bat` 存在。默认版本路径示例：

```bat
dir "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
```

   如果你的 Delphi 安装在其他版本目录，把后面命令中的 `37.0` 目录改成实际安装目录。
3. Delphi 构建还需要 `msbuild.exe`。先检查 `PATH` 中是否已有：

```bat
where msbuild
msbuild -version
```

4. 如果找不到 `msbuild`，安装 Visual Studio Build Tools 2022，并勾选包含 MSBuild 的生成工具组件；然后把 MSBuild 所在目录加入 `PATH`，或者使用完整路径执行（见第 2.2 节）。

## 2. 依赖说明

1. **PM 基础库随仓库分发**：`src\` 目录已经包含 `PM.*.pas` 和 `PM.Define.inc`，不需要另外下载 Z 库，也不依赖仓库之外的绝对路径。
2. **Lazarus LCL 依赖**：`gui\pmmake_gui.lpi` 使用 Lazarus 自带的 LCL 组件库；安装 Lazarus 时已自带，不需要额外包管理器或第三方组件。工作台用到的 `PM.PascalStrings`、`PM.Status` 等单元也随仓库 `src\` 分发，不需要另装 zCore 或配置全局单元路径。
3. **Delphi 搜索路径依赖**：`pmmake.pms` 中设置了 `emitpaths = on`，所以生成的 `cli\pmmake.dproj` 带有相对搜索路径 `DCC_UnitSearchPath = ..\src`；不需要配置全局 Delphi 库路径。
4. **不依赖 `make.cmd`**：所有编译、生成、检查操作都可以用下面的逐行命令完成。
5. **两种工具链互相独立**：只装了 Lazarus 可以构建 `.lpi` 和 Lazarus 版 CLI/GUI；只装了 Delphi 可以构建 `.dproj` 和 Delphi 版 CLI。要同时生成两类工程文件但暂时不编译，可在生成时加 `--ignore-env`。

## 3. 编译 pmmake 本体（逐行执行）

打开 `cmd.exe`，从仓库根目录开始，一行一行执行：

```bat
cd /d <repos>\Z-PasMake
if not exist <temp>\Z-PasMake\cli\units mkdir <temp>\Z-PasMake\cli\units
if not exist <temp>\Z-PasMake\gui\units mkdir <temp>\Z-PasMake\gui\units
if not exist <temp>\Z-PasMake\bin mkdir <temp>\Z-PasMake\bin
<Lazarus>\lazbuild.exe cli\pmmake.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\cli\units --opt=-FEC:\Temp\Z-PasMake\bin
<Lazarus>\lazbuild.exe gui\pmmake_gui.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\gui\units --opt=-FEC:\Temp\Z-PasMake\bin
dir <temp>\Z-PasMake\bin
```

执行完成后应看到：

- `<temp>\Z-PasMake\bin\pmmake.exe`
- `<temp>\Z-PasMake\bin\pmmake_gui.exe`

如果 Lazarus 不在 `<Lazarus>`，把两条 `lazbuild.exe` 命令开头的路径改成实际路径。

### 3.1 用 Delphi 编译命令行版（可选）

如果已安装 Delphi 和 MSBuild，继续逐行执行：

```bat
if not exist <temp>\Z-PasMake\delphi\dcu mkdir <temp>\Z-PasMake\delphi\dcu
if not exist <temp>\Z-PasMake\bin\delphi mkdir <temp>\Z-PasMake\bin\delphi
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
msbuild cli\pmmake.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-PasMake\delphi\dcu /p:DCC_ExeOutput=<temp>\Z-PasMake\bin\delphi /nologo /v:minimal
dir <temp>\Z-PasMake\bin\delphi
```

如果第 4 行提示找不到 `msbuild`，先执行：

```bat
where msbuild
```

找不到时，把命令中的 `msbuild` 换成实际 `MSBuild.exe` 完整路径，例如：

```bat
"<ProgramFiles>\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe" cli\pmmake.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-PasMake\delphi\dcu /p:DCC_ExeOutput=<temp>\Z-PasMake\bin\delphi /nologo /v:minimal
```

## 4. 检查工具与环境（逐行执行）

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
```

输出中至少看到已安装工具链为 `READY`。例如同时装有 Lazarus 和 Delphi 时会有 `lpi READY` 与 `dproj READY`。

## 5. 生成 .lpi 和 .dproj（逐行命令行）

### 5.1 重新生成仓库自带工程文件

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" pmmake.pms --dry-run
"%PM%" pmmake.pms
```

第二条预览命令只显示会写哪些文件，不落盘；第三条正式生成后会在以下位置写入：

- `cli\pmmake.lpi`
- `cli\pmmake.dproj`
- `gui\pmmake_gui.lpi`

### 5.2 生成自己的 .lpi 和 .dproj

规则：`.pms` 脚本中 `source` 写 `.lpr` 就生成同目录的 `.lpi`，写 `.dpr` 就生成同目录的 `.dproj`；两者可以写在同一个脚本的 `source` 列表中。把下面的 `scripts\myapp.pms` 换成你的脚本路径：

```bat
cd /d <repos>\Z-PasMake
set PM=<temp>\Z-PasMake\bin\pmmake.exe
"%PM%" scripts\myapp.pms --dry-run
"%PM%" scripts\myapp.pms
```

只生成、不编译，并且本机暂时缺少另一类工具链时：

```bat
"%PM%" scripts\myapp.pms --ignore-env
```

生成并立即编译（要求本机对应工具链已就绪）：

```bat
"%PM%" scripts\myapp.pms --build --mode=Release
```

### 5.3 示例逐行生成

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

如果还要在生成后直接编译示例：

```bat
"%PM%" examples\hello\script\hello.pms --build --mode=Release
"%PM%" examples\lclapp\script\lclapp.pms --build --mode=Release
"%PM%" examples\vclapp\script\vclapp.pms --build --mode=Release
"%PM%" examples\pack\pack.pms --build --mode=Release
"%PM%" examples\autogen_pack\autogen.pms --build --mode=Release
```

## 6. 结束后交接

执行到生成命令成功返回即可结束。把生成的 `.lpi` / `.dproj` 交给使用者：

- Lazarus/FPC 使用者直接打开 `.lpi`
- Delphi 使用者直接打开 `.dproj`
- 不需要保留或分发 `make.cmd`

## 7. 常见问题

| 现象 | 原因与处理 |
|---|---|
| 找不到 `lazbuild.exe` | 未安装 Lazarus，或安装目录不是 `<Lazarus>`；修改命令中的路径或把 Lazarus 加入 `PATH`。 |
| 找不到 `rsvars.bat` | Delphi 未安装，或版本目录不是 `37.0`；修改 `call` 命令中的实际安装路径。 |
| 找不到 `msbuild` | 未安装 MSBuild，或不在 `PATH`；安装 Visual Studio Build Tools，或使用 `MSBuild.exe` 完整路径。 |
| `Cannot find unit ...` | 脚本缺少 `unitpath`；本仓库脚本应使用 `unitpath = '${zlib}';`（或指向 `src`）；Delphi 工程还应设置 `emitpaths = on`。 |
| `pmmake` 拒绝写出 `.lpi` / `.dproj` | 本机缺少对应工具链；安装工具链，或只做生成时加 `--ignore-env`。 |
| 脚本中的相对路径找不到文件 | 相对路径按 `.pms` 所在目录解析，不是按当前工作目录；确认脚本放进仓库或调整脚本内路径。 |
| 重新生成后工程文件没有变化 | 正常情况；重复生成应为逐字节一致（GUID 稳定、无时间戳）。 |