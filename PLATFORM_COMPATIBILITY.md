# Z-PasMake 平台、编译器与兼容性统一规范

> 适用项目：`Z-PasMake`（GitHub：`PassByYou888/Z-PasMake`）
> 规范版本：Z 系 GitHub 开源项目《平台与编译器兼容性统一规范》v1.0（2026-12-21）
> 整理基线：`main` 分支提交 `a9e320d`（整理前 HEAD）；证据来自仓库 README、`docs/`、`THIRD_PARTY_NOTICES.md` 与本次文件扫描。

## 1. 规范摘要

- 项目定位：Object Pascal 工程文件生成器与构建驱动工具（pmmake CLI + LCL GUI）
- 实现语言：Object Pascal（FPC 3.2.2 / Lazarus 4.x 或 Delphi 10.3+ 编译工具自身）；命令行前端 + LCL GUI
- 已验证平台与编译器：见第 3 节（只列仓库有记录者）。
- 源码设计或可移植目标：1 条，见第 4 节。
- 明确不支持或未实测：2 条，见第 4 节。
- 统一结论：工具自身在 FPC 3.2.2/Lazarus 4.8 与 Delphi 37 编译通过；运行宿主限定 Windows 10/11 x64。

## 2. 兼容性分级图例

- L1 运行级验证：已在目标 OS/CPU 上编译并实际运行测试、演示或自测通过。
- L2 编译级验证：已在目标 OS/CPU 上编译链接通过，但未运行或仅少量运行。
- L3 源码可用、未记录实测：源码或构建脚本面向该目标，但仓库内没有可核实的构建/运行记录；对外不宣称已支持。
- L4 明确不支持/不适用：编译期拒绝、文档明确不支持或不在项目职责范围。

## 3. 已验证环境

- 工具自身：FPC 3.2.2（Lazarus 4.x，实测 Lazarus 4.8）与 Delphi 37.0 编译通过。
- 运行环境：Windows 10/11 x64；Delphi 目标使用 MSBuild（实测 Delphi 37.0），Lazarus 目标使用 lazbuild 4.x。
- 示例工程：`examples/hello`、`lclapp`、`vclapp`、`pack`、`autogen_pack` 随仓用于验证 `.lpi` / `.dproj` 生成与构建。

## 4. 源码设计目标、未验证平台与不支持项

源码设计或可移植目标：

- 生成的 Delphi 目标平台可选 `win32` / `win64`；工具运行宿主文档只列 Windows 10/11 x64，不对 Linux/macOS 宿主作支持声明。

未验证或明确不支持：

- Linux、macOS、FreeBSD 作为 pmmake 宿主：README 未支持。
- Delphi 10.3 以下版本：README 要求 Delphi 10.3+；Lazarus 4.x / FPC 3.2.2 为实测基线。

## 5. 编译器、语言模式与构建链

- FPC 3.2.2 / Lazarus 4.x（实测 4.8）；Delphi 10.3+（实测 37.0）+ MSBuild。
- 工具本身用 Object Pascal 编写，链接随仓 `src/` 中 PM 基础库；构建好的 pmmake 为 Windows 可执行文件。

## 6. 运行时与外部依赖

- Windows 10/11 x64；调用 lazbuild 需安装 Lazarus 4.x + FPC 3.2.2；调用 Delphi 构建需 MSBuild 与对应 Delphi。
- 生成的工程使用相对路径，可整体复制到其他目录或机器（但生成/构建动作仍受各工具链平台限制）。

## 7. 兼容性边界与已知限制

- 主要面向 Windows 宿主；不对 Linux/macOS 宿主的执行做支持声明。
- 未提供内置第三方清单与许可全文；商用前需按 README 补全。

## 8. 构建与验证入口

- 从 GitHub Release v1.1 下载 Windows x64 预编译包，或把 `src` 加入搜索路径用 Lazarus / Delphi 编译 `cli/`、`gui/` 工程。
- 运行 `pmmake <脚本>.pms` 生成 `.lpi` / `.dproj`，或用 `--build-tree=... --mode=Release` 调用 lazbuild / MSBuild 构建。
- 参考 `examples/` 与 `BUILD.md`、`USAGE.md`。

## 9. 复核记录与维护规则

- 本文件整理日期：2026-12-21；整理前基线提交：`a9e320d`。
- 本次整理只新增说明文档，不改动源码、工程文件或构建脚本，不把 L2/L3 结论升级为运行级验证。
- 若在目标平台完成真实运行验证，请补充：OS 与版本、CPU 架构、编译器与版本、构建命令、运行或自测结果、日期，再把相应目标从 L2/L3 上调。
- 新增目标平台、编译器版本或条件编译分支时，须同步更新本文件与 README；若只记录理论可移植性，必须明确标注 L3 而非“已支持”。
