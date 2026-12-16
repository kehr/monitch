# README 可视化执行报告

## 已完成

- README 开头加入 App icon 和模拟操作动图。
- 新增 Mermaid 架构图，说明 UI、状态编排、本地配置、EDID/协议解析、IOKit/IOAVService、DDC/CI 和显示器读回确认。
- 新增 `scripts/generate-readme-animation.swift` 和 `make docs-assets`。
- 生成 `docs/assets/monitch-icon.png` 与 `docs/assets/monitch-preview.gif`。
- 抽帧检查 USB-C 桌面、菜单高亮、黑屏过渡、HDMI 桌面、回切菜单和最终 USB-C 桌面。

## 验证

- `swift-format lint` 通过。
- `swift test` 通过，共 13 个测试。
- Release 构建通过，ad-hoc 签名校验通过。
- `make docs-assets` 输出 72 帧 GIF，尺寸为 1760 x 1100，时长约 6.48 秒。
- README 无中文内容、无 AI 痕迹，并且 icon 与动图的相对资源引用有效。
- `git diff --check` 通过。

## 限制

- 动图是示意画面，不代表真实桌面截图。
- Mermaid 图中 IOAVService 是 Apple Silicon 上的私有接口，未来 macOS 版本可能改变其可用性。
- GIF 中的 DisplayPort 仅说明可选输入，未被真实活动源测试。
