# Monitch 首版技术设计

## 架构

- App/：AppKit NSStatusItem/NSMenu 菜单栏、SwiftUI 设置窗口、主线程 DisplayStore、Carbon 全局快捷键。
- Sources/MonitchCore/：Sendable 领域模型、DDC 响应解析、能力串输入解析、型号配置。
- Sources/MonitchDDC/：NativeDisplayBackend actor，Apple Silicon IOAVService 原生 I2C、EDID 识别、设备扫描和切换，全部硬件访问串行。
- Sources/MonitchProbe/：真实原生控制链路诊断入口，list 只读，set 必须提供明确设备 ID 和输入编码。
- Tests/MonitchCoreTests/：Swift Testing，使用已有真实响应数值与标准协议包验证解码和异常分支。

## 公共接口

InputPort: Identifiable/Codable/Equatable/Sendable，字段 code: UInt16、name: String、origin: InputOrigin、signal: SignalState；id 返回 code。
InputOrigin: String/Codable/Sendable，reported、observed、profile、custom。
SignalState: String/Codable/Sendable，unsupported、unknown、present、absent。
DisplayStatus: String/Codable/Sendable，ready、readFailed、unsupported、disconnected。
DisplaySnapshot: Identifiable/Equatable/Sendable，字段 id/name/manufacturer: String、productCode: UInt16、ports: [InputPort]、selectedInput/rawInput: UInt16?、status: DisplayStatus、message: String?。
DisplayBackend: Sendable，func scan() async -> [DisplaySnapshot]；func selectInput(displayID: String, code: UInt16) async throws。
NativeDisplayBackend: actor，公开 init()，实现 DisplayBackend。
InputCode.parse(_ value: String) -> UInt16?，支持十进制和 0x 十六进制，仅接受 1...255。

## 状态与端口

从 DDC VCP 0x60 读取当前输入，校验报文并最多有限重试。capabilities 的 vcp 60 列表只作为端口候选来源，不证明信号存在。型号配置使用制造商和产品型号，不含本机序列号。PHL27E1N5900R 的 HDMI=17、DP=15、USB-C=21；只有此已验证型号允许低字节输入解码，通用型号的异常高字节应显示读取无法确认。已验证型号的端口配置优先于能力串候选值，避免将芯片家族报告的额外编码视为物理端口。用户自定义端口覆盖相同编码的默认名称。

设备 ID 来自 EDID 制造商、产品、序列及物理服务路径，始终包含连接位置，避免同序列设备随连接数量改变身份。更换 Mac 物理接口后视为新连接，需重新选择快捷键目标。不通过数组下标选择设备。切到其他输入后继续扫描 DDC 服务，服务可达时仍允许切回。

App 的 DisplayStore 使用 NativeDisplayBackend，不复制通信实现。所有异步结果与目标 ID 关联；刷新不重入；写入期间禁止重发；写入后短暂等待再读回。退出、拔出和失败不会把历史命令当成当前输入。

## 工程

Swift 6，最低 macOS 14；SwiftPM 声明 Core、DDC 和 Probe；XcodeGen project.yml 生成独立 App target 并链接本地包产品，提交生成的 xcodeproj 和共享 Scheme。依赖优先系统框架，首版无外部包。swift-format 严格 lint；Makefile 统一常用命令；xcconfig 分离 Debug/Staging/Release，局部签名配置忽略。CI 验证生成、lint、测试、构建及禁止跟踪缓存产物。

## 参考与许可

原生 IOAVService 调用形式参考 MIT 项目 Hopscreen 与 m1ddc/AppleSiliconDDC，所有使用或改写的第三方实质代码保留许可。IOAVService 是私有系统接口，用户文档记录兼容边界；未承诺 Mac App Store 发布。
