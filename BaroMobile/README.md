# Baro for iOS / iPadOS

> **Read-only vitals for iPhone & iPad. Zero intrusion.**
> 纯只读、零权限弹窗、支持 Liquid Glass 与桌面/锁屏小组件的 iOS / iPadOS 原生系统晴雨表。

## 功能特性

- **零权限、纯只读**：不请求定位、不请求蓝牙、不请求本地网络、不收集任何隐私或联网遥测。
- **三舱一屏 Bento 仪表盘**：底部悬浮 Liquid Glass 导航栏将监控分为 **核心 / 传感 / 设备**（iPad 宽屏额外提供 **总览**），核心舱采用 2×2 紧凑矩阵 + 全宽网速焦点条，一屏尽览不拉长；点击核心卡片支持半屏详情抽屉。
- **灵动岛 & 锁屏实时活动（`ActivityKit`）**：顶栏一键开启，支持 **实时网速 (`↓ / ↑`)** 或 **核心晴雨 (`CPU / RAM`)** 模式；灵动岛机型常驻顶部两侧，iPhone SE 与 iPad 显示于锁屏及通知中心实时胶囊条。
- **交互式桌面 & 锁屏小组件（WidgetKit）**：支持小 / 中 / 大桌面组件（含 iPad 大组件）及锁屏圆形、矩形、单行组件；桌面小组件自带一键「原地刷新」按钮，无需打开 App 即可刷新读数。
- **实时核心指标**：
  - **CPU 负载**：系统/应用级占比、实时交互波形图（支持手指滑动与 iPad 触控板悬停读数）、P/E 核心分簇与全核柱状图。
  - **统一内存**：活跃 / 联动 / 压缩内存分段可视化、`os_proc_available_memory` 进程可用预算及系统压力分级。
  - **电池与热状态**：环形电量表、`ProcessInfo.thermalState` 四级热状态仪表（冷静 / 温热 / 偏热 / 过热降频）及低电量模式标识。
  - **网络吞吐**：`NWPathMonitor` 通道识别（Wi-Fi / 蜂窝 / 有线）、5G/4G 制式识别、VPN 隧道与 IPv6 状态、实时上下行速率与波形、内网 IP 与会话流量。
  - **本机存储**：对齐 iOS 系统设置口径的可用容量、预警变色进度条及可清除缓存估算。
  - **30Hz 精密水平仪 & 物理传感（零权限）**：独立于系统定时器的 30Hz 高频刷新 + EMA 平滑滤波 + 水平对齐轻触觉反馈，三轴磁力计实时磁场强度 (µT) 与波形、气泡水平仪 (Pitch/Roll) 及净震动幅度 (g)。
  - **显示、音频与 Metal GPU（零权限）**：屏幕亮度、刷新率、P3/HDR 状态、当前音频输出路由与音量、Metal GPU 架构代际、硬件光追与推荐显存上限。
  - **物理气压晴雨表（可选开关，默认零弹窗）**：调用硬件气压计 (`CMAltimeter`) 实时读取大气压 (hPa)、气压波形与相对海拔爬升（支持归零）。
  - **一键脱敏快照**：支持一键复制到剪贴板或调用系统分享面板（自动隐藏内网 IP 末段）。
- **桌面 & 锁屏小组件（WidgetKit）**：支持小 / 中 / 大桌面组件（含 iPad 大组件）及锁屏圆形、矩形、单行组件。

## iOS 沙盒能力边界说明

受 Apple iOS/iPadOS 系统沙盒公开 API 限制，任何合规 App Store / 侧载应用均无法读取：
- 机身各传感器的具体摄氏温度数值（改用苹果公开的 4 级 `thermalState`）；
- 整机实时瓦数（W）与电池循环次数 / 健康度百分比；
- 其他第三方 App 的进程列表与单独内存/CPU 占用。

## 使用免费 Apple ID 安装到真机（3 步）

> 本工程**未配置 App Groups**，专门兼容个人免费 Apple ID，无需付费开发者账号即可签名。

1. 在仓库根目录用 Xcode 打开工程（或运行 `python3 BaroMobile/scripts/generate_xcodeproj.py` 重新生成工程）：
   ```bash
   open BaroMobile/BaroMobile.xcodeproj
   ```
2. 选择你的签名团队（App 与 Widget 两个 Target 都要选）：
   - 在左侧导航点击顶部 **BaroMobile** 工程；
   - 分别选中 **TARGETS → BaroMobile** 和 **BaroMobileWidget** 的 **Signing & Capabilities**；
   - 在 **Team** 下拉选择你的个人 Apple ID（如遇 Bundle ID 冲突，把 `com.baro.mobile` 改为含你名字前缀的唯一 ID，并同步把 Widget 设为 `<主ID>.widget`）。
3. 用数据线连接 iPhone 或 iPad，顶部运行目标选择你的设备，点击 **Run (⌘R)** 即可安装（首次运行需在设备「设置 → 通用 → VPN 与设备管理」中点击信任开发者证书）。
