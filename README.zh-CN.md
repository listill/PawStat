<h1 align="center">PawStat</h1>

<p align="center">
  <strong>原生 macOS 硬件监控与 2.5D 像素桌宠</strong><br/>
  Swift 6 · Apple Silicon · 免 <code>sudo</code> · 纯本地运行
</p>

<p align="center">
  <a href="https://github.com/listill/PawStat/actions/workflows/ci-and-release.yml"><img src="https://github.com/listill/PawStat/actions/workflows/ci-and-release.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/listill/PawStat/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-2563EB?style=flat-square" alt="License: GPL-3.0" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square" alt="Swift 6.0" />
</p>

<p align="center">
  <a href="./README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <img src="./docs/screenshots/cozy-room.png" alt="PawStat 2.5D 像素温馨小屋" width="100%" />
</p>

---

## 简介

PawStat 是一款原生 Swift 开发的 macOS 菜单栏硬件监控工具，搭配一只会随系统真实负载和活动状态实时反应的 2.5D 像素小宠。

全部采集与渲染都在本机完成，无需 `sudo`、不依赖 Electron，也没有云端账号。下拉面板与主控窗口关闭后会自动暂停高频渲染与刷新；内置英文和简体中文，可在设置里实时切换。

---

## 界面预览

<p align="center">
  <img src="./docs/screenshots/menubar-cascade.png" alt="PawStat 顶部菜单栏与三级硬件级联详情" width="100%" />
</p>

<table>
  <tr>
    <td width="50%">
      <img src="./docs/screenshots/hardware-details.png" alt="PawStat 硬件监控总览" width="100%" />
      <p align="center"><sub><b>硬件详情</b> — CPU/GPU 实时曲线、统一内存、SMC 传感器与温控曲线</sub></p>
    </td>
    <td width="50%">
      <img src="./docs/screenshots/pet-workshop.png" alt="PawStat 宠物工坊与本机拍照定制" width="100%" />
      <p align="center"><sub><b>宠物工坊</b> — 14 款预设、外观与配饰自定义及本机 Vision 照片生成</sub></p>
    </td>
  </tr>
</table>

---

## 功能一览

| 模块 | 说明 |
| --- | --- |
| **菜单栏与硬件遥测** | 可自定义菜单栏排列（CPU 大小核、GPU、内存压力、磁盘读写、网速、电池、AirPods / 蓝牙键鼠电量、SMC 温度与风扇 RPM、Apple Silicon `IOReport` 功耗），支持刘海屏防遮挡布局 |
| **进程与活动识别** | 按 App 合并的 CPU / 内存占用列表，自动识别写码、本地大模型、重度编译与音视频播放，支持自定义进程规则与气泡台词 |
| **2.5D 像素小屋与桌宠** | 基于双缓冲 `IOSurface` 渲染的互动小屋、桌面悬浮宠、可选菜单栏实时活动胶囊、房间主题与摆件、勋章墙以及周报 / 30 天月报 PNG 导出 |
| **宠物工坊** | 内置 14 种宠物预设与毛色/配饰编辑，支持导入猫狗照片在本机通过 Apple Vision + CIE-Lab K-Means 生成像素形象（仅在内存处理，不上传、不保存原图） |
| **实用工具** | 温度/内存/磁盘/失控进程/长任务提醒、番茄钟与环境白噪音、终端 CLI（`PawStatHost`）以及 macOS 屏保目标（`PawStatScreenSaver`） |

---

## 安装

系统要求：**macOS 14.0+**（主要面向 Apple Silicon）。

### 方式一：通过 Homebrew 安装（推荐）

```bash
brew install --cask listill/tap/pawstat
xattr -cr /Applications/PawStat.app
```

> `xattr -cr` 用于为开源自签名版本清理一次 macOS Gatekeeper 隔离标记；如果新版 Homebrew 首次提示未信任第三方 Tap，按提示先执行一次 `brew trust listill/tap` 即可。

### 方式二：从 Releases 下载

1. 前往 [Releases](https://github.com/listill/PawStat/releases) 下载最新的 `PawStat-<version>-arm64.dmg`。
2. 打开镜像，将 `PawStat.app` 拖入 `/Applications`。
3. 由于开源版未使用付费 Apple Developer ID 公证，首次打开会触发 macOS Gatekeeper 拦截，在终端执行一次即可：

```bash
xattr -cr /Applications/PawStat.app
```

也可以前往 **系统设置 → 隐私与安全性** 点击 **仍要打开**。

### 方式三：从源码编译

需要 **Xcode 16+ / Swift 6.0+**。

```bash
git clone https://github.com/listill/PawStat.git
cd PawStat

swift test
swift build -c release --product PawStatMac
.build/release/PawStatMac
```

本地打包 `.app` 与 `.dmg`（Ad-hoc 签名）：

```bash
./scripts/package-app.sh
```

产物会输出到 `dist/PawStat.app` 和 `dist/PawStat-<version>-<arch>.dmg`。

<details>
<summary><b>终端 CLI（<code>PawStatHost</code>）</b></summary>

```bash
swift run PawStatHost --once   # 单次输出
swift run PawStatHost --json   # JSON 输出
```

</details>

---

## 技术栈与结构

- **技术栈**：Swift 6、SwiftUI、AppKit、CoreGraphics / `IOSurface`、Mach / BSD / IOKit、`IOReport`、SMC、Vision
- **模块划分**：`PawStatCore`（数据模型、30 天历史、规则）、`PawStatCollector`（硬件采集与本机照片分析）、`PawStatPixelScene`（2.5D 像素渲染与战绩海报）、`PawStatMacApp`（菜单栏与主界面）、`PawStatHostCLI`、`PawStatScreenSaver`、`PawStatFanHelper`

---

## 开源协议

基于 [**GNU General Public License v3.0 (GPL-3.0)**](./LICENSE) 开源。

<p align="center">
  <sub>© 2026 <a href="https://github.com/listill">listill</a> · <a href="./LICENSE">GPL-3.0</a></sub>
</p>
