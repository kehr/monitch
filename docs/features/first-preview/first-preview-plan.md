# Monitch 首版实施计划

## 步骤 1：工程与接口

- 目标：建立原生 App、SwiftPM 模块、公共接口和一键命令。
- 文件：Package.swift、project.yml、Config/、Makefile、Sources/MonitchCore/、Tests/。
- 依据：PRD 交付与验收；TRD 公共接口与工程。
- 验证：每次代码变更后 swift-format lint；领域测试默认可发现；生成真实 Xcode 工程。

## 步骤 2：原生通信与界面并行

- 主任务：Sources/MonitchDDC/ 与 Sources/MonitchProbe/ 原生扫描、EDID、VCP 和输入切换。
- 并行界面任务：App/ 下菜单栏、设置、DisplayStore、全局快捷键；独立工作区实现，不改核心接口和工程配置。
- 依据：PRD 行为；TRD 架构、状态与端口。
- 验证：相关 lint、测试和构建；原生 Probe 读取真实设备，禁止擅自进行硬件写入。
- 依赖：步骤 1 的公共接口。主任务和界面任务互不修改同一文件。

## 步骤 3：集成与交付

- 目标：合入界面实现至预览分支，完成用户文档、打包、真实菜单和快捷键验证。
- 文件：README.md、docs/、.github/workflows/、最终 App 产物。
- 依据：PRD 验收；TRD 工程和许可。
- 验证：make lint/test/build/package；运行真实 App 核对状态，执行双向硬件切换；合并规格与质量审查，修复关键问题。
- 依赖：步骤 2 完成。预览验收前不合并主分支、不安装系统目录。
