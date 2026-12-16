# GitHub 项目配置技术设计

## 仓库元数据

GitHub 描述直接说明 macOS 菜单栏应用和 DDC/CI 输入切换。主题标签覆盖平台、语言、界面形态、协议和目标设备，帮助 GitHub 发现项目但不承诺未经测试的兼容性。

Wiki 与 Projects 关闭，避免和 README、feature 文档、issues 重复。Discussions 保留通用问题入口；缺陷、兼容性和功能请求使用结构化 issue。

## 协作闸门

`main` 使用分支保护：禁止删除和 force push，要求 `Check` 通过，但不要求 pull request review。这样保护公开历史与 CI 结果，同时保留维护者直接修复能力。

GitHub Actions 使用 Dependabot 每周分组更新，避免动作版本分散漂移。漏洞告警作为 SwiftPM 与 Actions 依赖的最低安全信号。

## 反馈模板

Bug 模板收集版本、系统、显示器、复现步骤和结果。兼容性模板只要求公开型号与连接路径，并明确禁止序列号和完整 EDID。PR 模板要求测试证据和隐私自查。安全问题始终通过 `SECURITY.md` 指向的私有报告入口。
