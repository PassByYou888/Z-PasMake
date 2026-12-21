# Z-PasMake 许可协议统一说明

> 适用项目：`Z-PasMake`（GitHub：`PassByYou888/Z-PasMake`）
> 规范版本：Z 系 GitHub 开源项目《许可协议统一规范》v1.0（2026-12-21）
> 整理基线：`main` 分支提交 `a9e320d`（整理前 HEAD）；本文件只汇总许可事实，不替代根 `LICENSE` 与第三方许可原文，也不构成法律意见。

## 1. 结论速览

- 项目定位：Object Pascal 工程文件生成器与构建驱动工具（pmmake CLI + LCL GUI）
- 根许可：**MIT**
- SPDX 标识：`MIT`
- 版权归属：Copyright (c) 2026 老张（PassByYou888）；第三方组件版权归各权利人
- 根许可全文：`LICENSE`（MIT）
- 第三方材料登记：无独立 `THIRD_PARTY_NOTICES.md` 或 `LICENSES/`；第三方在 README 许可段列明
- 许可结构：MIT 主许可 + `src/` 第三方/历史来源组件原许可
- 商业分发关注度：**中**。MIT 主许可但随仓 PM 基础库含多个第三方组件，只有 README 声明、无独立清单与全文；AES/Int128/Serpent 未清。

## 2. 原创部分与许可范围

工具的原创源码、脚本、演示与文档由老张编写，按根目录 MIT 发布；`src/` 另包含随仓分发的 PM 基础库与第三方组件。

## 3. 第三方组件与派生来源

- `PM.Delphi.JsonDataObjects.pas`：JsonDataObjects（MIT，Copyright (c) 2015-2016 Andreas Hausladen）。
- `PM.MD5.pas` 及汇编：Peter Sawatzki / Maxim Masiutin 的公开工作（MPL-2.0 或 LGPL-3.0-or-later 双许可）。
- `PM.AES.pas`（历史来源注释：EldoS / Alexander Ionov）与 `PM.Int128.pas`（历史来源注释：eStreamSoftware/delphi-int128）。
- Blowfish（mbed TLS 移植，Apache-2.0，ARM Limited）；Serpent（官方参考实现移植，上游未附明确许可文本，列为残余风险）；Snappy 算法实现（Google Snappy，BSD-3-Clause）。
- 部分文件头在整理时被统一为 LaoZhang MIT，但不改变原权利归属。

## 4. 非代码资产、预编译产物与外部依赖

- 工具源码与示例工程；GitHub Release v1.1 提供 Windows x64 预编译包；无第三方商业控件。
- `examples/` 与演示工程用于验证生成结果，不含独立第三方资产。

## 5. 专利、标准与名称

- 无额外专利声明；第三方密码/压缩算法涉及的专利与出口管制由使用者自行评估。

## 6. 分发义务与使用前自评

- 分发源码或二进制前：保留 `LICENSE`、版权声明与源文件头归属；本仓库目前没有独立 `THIRD_PARTY_NOTICES.md` 或 `LICENSES/`，正式分发前须按第 7 节补齐第三方声明与全文。如项目为 GPL 许可，须按 GPLv3 提供对应源码并沿用同一许可。
- 修改第三方文件时：保留原版权头与许可声明，并注明修改内容与日期。
- 商业分发、闭源集成、应用商店或硬件内置前：逐项核对第 3、4、5 节的第三方条款与专利状态；GPL 项目不得把衍生作品改为闭源专有许可。
- 不接受任一残余风险时：先替换相关组件或取得授权，否则不要使用或分发。

## 7. 残余风险与待办

- 第三方组件仅 README 列明，无独立清单与许可全文目录。
- `PM.AES.pas` / `PM.Int128.pas` 历史来源与许可未清；Serpent 许可未决。
- README 把运行宿主明确为 Windows 10/11 x64；Linux/macOS 未提供支持说明。

## 8. 维护规则

- 根 `LICENSE` 是根许可的唯一权威文本；本文件只做汇总，冲突时以根许可与第三方原文为准。
- 新增或升级第三方代码、资源、预编译产物时，同步更新 `THIRD_PARTY_NOTICES.md`、`LICENSES/`、源文件头与本文件。
- 第三方许可不得被根许可覆盖或重写；不得删除上游版权头与许可文本。
- 修改本文件须更新整理日期与基线提交。

## 9. 声明

本文件不构成法律意见，不提供专利 FTO 分析，也不构成权利无瑕疵担保。采用前请按自身使用场景核对全部许可原文；有商业或合规疑问时咨询专业律师。
