# README 可视化技术设计

## 资产

- `docs/assets/monitch-icon.png` 复用 App icon 的 512 pt 源图。
- `docs/assets/monitch-preview.gif` 由 `scripts/generate-readme-animation.swift` 生成。
- 渲染画布为 880 x 550 pt，输出 2 倍尺寸 GIF，当前共 72 帧。

## 渲染设计

脚本使用 AppKit 文本绘制与 CoreGraphics 形状绘制。为了避免左下原点坐标系和屏幕左上坐标系混用，布局数据统一使用屏幕左上坐标，最终绘制函数通过 `screenPoint` 和 `screenRect` 各做一次转换。

动图场景包括：

1. M4 Pro 通过 USB-C 显示。
2. 打开 Monitch 菜单并高亮 HDMI。
3. 黑屏并提示显示器重同步。
4. M3 通过 HDMI 显示。
5. 打开菜单并切回 USB-C。
6. 再次重同步后恢复初始画面。

## 工程入口

`make docs-assets` 重建 icon 副本和 README 动图，不引入第三方运行时依赖。生成资产提交到仓库，使 GitHub 直接渲染 README。
