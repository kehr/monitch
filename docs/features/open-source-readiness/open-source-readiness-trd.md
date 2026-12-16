# Monitch 开源发布技术设计

## 发布资产

MIT License 以 Monitch contributors 署名；README 提供构建、兼容性、隐私、诊断和贡献入口；CHANGELOG 记录 0.1.0。SECURITY.md 指向 GitHub 私有漏洞报告，CODE_OF_CONDUCT.md 定义最低协作边界。

## 隐私边界

应用不建立网络连接，不包含遥测。`UserDefaults` 只保存本地配置，包括显示器身份元数据、连接路径、输入名称和编码、目标选择及快捷键。贡献文档要求公开 issue 前移除设备序列号、完整 EDID、主机名、内网地址、个人路径和原始日志。

## 语言边界

功能目录以外的文档和界面默认文案使用英文；`docs/features/` 保留中文过程与需求记录。工程默认开发语言为英文。

## 工程规范

Bundle ID 使用 `io.github.kehr.monitch`，CI 显式声明 `contents: read` 并限制触发范围。发布包命名 `Monitch.zip`。Info.plist 保留 0.1.0 版本；签名保持 ad-hoc，未承诺公证。

## 历史清理

推送前用当前工作树重建单一公开提交，避免旧开发历史中的公司账号和辅助提交身份进入远端。远端只接收清理后的 `main`。
