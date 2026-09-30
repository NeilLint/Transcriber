<div align="center">

# Transcriber

### 让每一句，都清晰可见。

原生 macOS 系统音频转录器 · 即使系统静音，也能实时生成字幕

[English](README.en.md) · **简体中文** · [安装与构建](#安装与构建) · [模型说明](#我们使用的模型) · [参与贡献](CONTRIBUTING.md)

![macOS](https://img.shields.io/badge/macOS-14.2%2B-222222?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-7768DE)
![SwiftUI](https://img.shields.io/badge/SwiftUI-%2B_AppKit-F05138?logo=swift&logoColor=white)
[![MIT](https://img.shields.io/badge/license-MIT-5B9A7B)](LICENSE)
[![Build](https://github.com/NeilLint/Transcriber/actions/workflows/macos.yml/badge.svg)](https://github.com/NeilLint/Transcriber/actions/workflows/macos.yml)

<img src="docs/images/zh/main.png" width="860" alt="Transcriber 中文主界面：带时间戳的演示转录、复制、导出及开始按钮">

</div>

把会议、课程、视频和播客中的声音变成可以阅读、复制、保存的文字。Transcriber 直接采集 Mac 应用输出的音频，通过豆包流式语音识别生成字幕；无需打开麦克风，也无需安装虚拟声卡。

> 截图来自实际运行的原生应用，使用明确标注「演示预览」的虚构文本；不代表识别准确率或延迟测试。应用需要你自己的豆包语音 API Key 和网络连接。

## 日常使用

| 场景 | Transcriber 能做什么 |
| --- | --- |
| 安静地看视频 | 把 Mac 系统音量设为零，继续阅读字幕 |
| 跟上在线会议 | 将字幕窗置顶，边看共享内容边读转录 |
| 回顾课程或播客 | 按时间戳浏览内容，一键复制或导出纯文本 |
| 整理已完成的转录 | 在本机查看最近 50 次记录 |

系统静音与播放器静音不同：**请保持视频或音频正在播放，并保留播放器自身的音量。** 暂停播放、将网页播放器静音，或应用不再输出音频时，转录器没有声音可以识别。当前采集所有其他应用的系统输出，没有按应用筛选。

## 悬浮字幕，把文字放在需要的位置

<img src="docs/images/zh/captions.png" width="860" alt="中文半透明悬浮字幕：置顶、设置、隐藏按钮和右下角缩放手柄">

- 拖动**顶部状态栏**移动窗口；拖动**右下角手柄**调整大小。
- 点击图钉切换置顶；支持跨桌面空间显示。
- 字幕显示最近三段内容，可以滚动查看、选中文字并复制。
- 点击关闭按钮只隐藏字幕窗，当前转录继续进行。
- 开始转录时可自动显示字幕；鼠标主动打开时可操作窗口控件。

## 简洁界面，设置集中管理

<table>
<tr><th>字幕外观</th><th>语音服务</th></tr>
<tr>
<td width="50%"><img src="docs/images/zh/appearance.png" alt="中文外观设置：透明度、字号、主题、置顶和界面语言"></td>
<td width="50%"><img src="docs/images/zh/service.png" alt="中文语音设置：API Key、豆包模型和数据流向说明"></td>
</tr>
</table>

| 设置 | 范围与行为 |
| --- | --- |
| 背景透明度 | 0–80%，即时生效，文字本身保持清晰 |
| 字幕字号 | 16–36 pt |
| 字幕主题 | 深色、浅色、跟随系统 |
| 置顶与自动显示 | 可独立开关 |
| 界面语言 | 简体中文、English、跟随系统；切换即时生效 |
| 语音服务 | 自备 API Key，选择已开通的模型资源 |

主窗口跟随 macOS 深浅色外观；字幕窗可独立设置主题。界面语言与语音识别语言彼此独立，切换界面**不会翻译转录文本**。

<details>
<summary><strong>查看英文界面截图</strong></summary>

<img src="docs/images/en/main.png" width="860" alt="English main window with timestamped demo transcript">
<img src="docs/images/en/captions.png" width="860" alt="English floating captions">
<table>
<tr><td width="50%"><img src="docs/images/en/appearance.png" alt="English appearance settings"></td><td width="50%"><img src="docs/images/en/service.png" alt="English speech service settings"></td></tr>
</table>

完整英文文档：[README.en.md](README.en.md)。

</details>

## 我们使用的模型

**当前实际接入：火山引擎「豆包流式语音识别模型 2.0」（Seed ASR），默认使用小时版资源 `volc.seedasr.sauc.duration`。**

| 角色 | 当前配置 |
| --- | --- |
| 语音转文字 | 豆包流式语音识别模型 2.0 |
| 默认资源 ID | `volc.seedasr.sauc.duration` |
| WebSocket 接口 | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` |
| 协议中的 `model_name` | `bigmodel`；具体服务版本由资源 ID 选择 |
| 输入 | 16 kHz / 16-bit / 单声道 PCM |
| 识别选项 | 自动标点、数字规范化、分句结果、二遍校正 |
| 文本大模型 | **当前应用未接入**，实时转录不调用 LLM，也不需要 `ARK_API_KEY` |

设置页还提供以下资源选项，使用前须在服务商账户中开通对应权限：

| 版本 | 小时版 | 并发版 |
| --- | --- | --- |
| 2.0（默认） | `volc.seedasr.sauc.duration` | `volc.seedasr.sauc.concurrent` |
| 1.0（兼容选项） | `volc.bigasr.sauc.duration` | `volc.bigasr.sauc.concurrent` |

实时字幕只需要 ASR。最初评估时提供过 `doubao-seed-evolving` 文本模型示例，但它**没有进入当前应用的执行链路**；摘要、翻译、问答也尚未实现。界面中的 1.0 和并发资源是可配置选项，不代表每种资源都经过本项目端到端验证。

模型由火山引擎托管，仓库不包含模型权重。模型资源与接入方式参考[官方鉴权说明](https://docs.volcengine.com/docs/6561/2534847?lang=zh)、[流式识别接口说明](https://docs.byteplus.com/en/docs/byteplusvoice/asrstreaming)；本文中的默认配置以[应用源码](app/Sources/SpeechClient.swift)为准。

## 安装与构建

### 环境要求

- **Apple Silicon Mac**，macOS **14.2 或更新版本**。
- 较新的 Xcode 或 Command Line Tools（提供 Swift 编译器及 macOS SDK）。
- 豆包语音服务 API Key、相应模型权限与可用额度。
- 允许应用录制系统音频。

当前公开版本推荐从源码构建。构建脚本输出 `arm64` 应用，尚未提供经过验证的 Intel 版本；应用本体不依赖 Python、Electron 或第三方运行时。

```sh
git clone https://github.com/NeilLint/Transcriber.git
cd Transcriber

zsh scripts/build-app.sh
zsh scripts/test-app.sh
zsh scripts/package-app.sh
open dist/Transcriber.app
```

可将 `dist/Transcriber.app` 放到「应用程序」目录。`dist/Transcriber.zip` 是同一应用的打包文件。当前使用 **ad-hoc 本地签名，未做 Developer ID 签名或 Apple 公证**；这并非经过公证的即装即用发行版。

### 首次使用

1. 打开 **设置 → 语音服务**。
2. 从[豆包语音 API Key 管理页](https://console.volcengine.com/speech/new/setting/apikeys)获取自己的语音服务密钥，填写后点击「保存密钥」。它会保存在 macOS 钥匙串中。
3. 选择账户已开通的模型，默认是「豆包语音 2.0 · 小时版」。语音服务密钥与火山方舟文本模型密钥不是同一个配置。
4. 点击「开始转录」，按 macOS 提示允许系统音频录制。遇到权限问题可从设置页打开系统录制权限设置，授权后重新启动应用。
5. 播放视频、会议或播客。需要安静时，将 **Mac 系统音量调为零或开启系统静音**。

开发者也可复制 `.env.example` 为 `.env`，填写 `DOUBAO_VOICE_APIKEY`。仅当应用位于源码目录的 `.build/` 或 `dist/` 下时，才会在钥匙串未配置时读取根目录 `.env`。打包不会包含该文件；将应用移出源码目录前，请通过设置保存密钥。

## 操作与快捷键

快捷键在 Transcriber 获得焦点时生效，不是全局热键。

| 操作 | 快捷键 / 入口 |
| --- | --- |
| 开始 / 结束转录 | `⌘ R` |
| 显示 / 隐藏悬浮字幕 | `⌘ J` |
| 打开设置 | `⌘ ,` |
| 导出纯文本 | `⌘ E` |
| 显示主窗口 | `⌘ 0` |
| 复制完整转录 | 主界面复制按钮 |
| 查看历史 | 主界面时钟按钮 |
| 后台控制 | macOS 菜单栏波形图标 |

关闭主窗口后，应用仍在菜单栏运行；退出应用会停止采集并保存当前文字。

## 为什么静音时仍能工作？

应用使用 [Apple Core Audio Process Tap](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) 采集进程输出音频。它不依靠麦克风去听扬声器；在本机已验证的输出设备上，将系统音量设为零或开启系统静音不会阻止采集。

```mermaid
flowchart LR
    A[Mac 应用播放音频] --> B[Core Audio Process Tap]
    B --> C[16 kHz 单声道 PCM]
    C --> D[本地音量检测与预缓冲]
    D -->|TLS / WebSocket| E[豆包流式 ASR 2.0]
    E --> F[增量文字与最终校正]
    F --> G[主窗口与悬浮字幕]
    F --> H[本机文字历史]
```

本地检测保留约 **600 ms 预缓冲**，出现声音时连接服务，连续约 **1.6 秒无声**后结束本段并等待最终校正。长时间安静时保持本地监听，避免持续上传静音。二遍校正可能修改先前显示的临时结果。低音量语音、背景音乐及不同设备的行为仍需进一步测试。

## 数据与隐私

| 数据 | 去向 |
| --- | --- |
| 系统音频 | 经加密连接发送至豆包识别服务；正常使用不在本地保存录音 |
| API Key | 设置保存后存于 macOS 钥匙串；开发 `.env` 保留在本地 |
| 转录文字 | `~/Library/Application Support/Transcriber/sessions.json`，最多 50 次记录 |
| 手动导出 | 保存到你选择的纯文本文件 |
| 开发诊断 | 仅显式 smoke-test 模式保存音频、响应和诊断；不提交仓库 |

这是**云端识别**，不是离线模型。语音服务按提供商规则收费、处理数据；应用的 MIT 许可证不包含模型服务使用权。开始前请确认适合将当前应用播放的声音发送给服务商。详情见 [SECURITY.md](SECURITY.md)。

## 验证情况与边界

| 检查 | 已有结果 |
| --- | --- |
| 正常音量、系统音量为零、系统静音 | 固定中文语音均识别成功 |
| 62 秒前置静音后再播放 | 完整识别一次，无重复 |
| 两段语音间隔 4 秒 | 两段保留，时间轴连续 |
| 置顶、透明度、鼠标拖动与缩放 | 本机检查通过 |
| 协议解析、压缩、增量文字与重连时间轴 | `scripts/test-app.sh` 提供离线回归检查 |
| 中英文界面 | 原生窗口截图和交互检查 |

这些是单机功能验证，**不是大规模准确率基准或所有设备的兼容性保证**。测试方法与复跑步骤见 [docs/VALIDATION.md](docs/VALIDATION.md)。

当前限制：需要联网及自备密钥；不支持麦克风、指定应用采集、离线识别、翻译、摘要或说话人分离 UI。网络中断期间可能缺失文字；输出设备切换会重建采集，休眠会停止转录。蓝牙/HDMI 输出、受保护媒体及长时间真实会议需要进一步验收。

## 项目结构

```text
app/
  Sources/       原生 UI、音频采集、ASR 协议、状态与本地化
  Resources/     图标与系统权限提示的语言资源
  Tests/         协议与转录合并回归
prototype/       最初的静音采集可行性验证
scripts/         构建、测试、打包与图标生成
docs/
  images/zh/     中文真实界面截图
  images/en/     英文真实界面截图
  VALIDATION.md  验证方法和已知边界
  SCREENSHOTS.md 截图复现方法
```

欢迎提交设备兼容性报告、识别边界案例和界面改进。提交前请移除密钥和私人内容；开发流程见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 许可证

[MIT](LICENSE) © 2026 NeilLint。豆包 / Seed ASR 是其各自权利人的产品与模型名称；本项目为独立客户端，与提供商无隶属关系。
