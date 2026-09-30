<div align="center">

# Transcriber

**让每一句，都清晰可见。**

Mac 系统音频实时转录，静音时也能显示字幕。

**简体中文** · [English](README.en.md)

![macOS](https://img.shields.io/badge/macOS-14.2%2B-222222?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-7768DE)
[![MIT](https://img.shields.io/badge/license-MIT-5B9A7B)](LICENSE)

<img src="docs/images/zh/main.png" width="860" alt="Transcriber 中文界面：带时间戳的转录、复制和导出">

</div>

## 能做什么

- **实时转录**：将会议、课程、视频和播客中的声音变成文字，无需麦克风或虚拟声卡。
- **静音阅读**：Mac 系统音量为零或开启静音时，仍可转录正在播放的音频。
- **悬浮字幕**：置顶显示，拖动顶部移动位置，拖动右下角调整大小，支持选中文字复制。
- **自在调整**：透明度、字号、深浅主题均可设置，支持中英文界面。
- **保存与回顾**：一键复制、导出文本，最近 50 次转录保存在本机。

<img src="docs/images/zh/captions.png" width="860" alt="可移动、缩放和置顶的半透明字幕窗">

> 请保持播放器正在播放且自身音量开启；将 **Mac 系统静音**即可安静阅读。播放器静音或暂停后，可能没有音频可供识别。

## 安装

需要 **Apple Silicon Mac、macOS 14.2+**。从 [Releases](https://github.com/NeilLint/Transcriber/releases/latest) 下载 `Transcriber-macOS-arm64.zip`，解压后将应用移入「应用程序」。

也可从源码构建（需要 Xcode 或 Command Line Tools）：

```sh
git clone https://github.com/NeilLint/Transcriber.git
cd Transcriber
zsh scripts/build-app.sh
zsh scripts/package-app.sh
open dist/Transcriber.app
```

可将 `dist/Transcriber.app` 移入「应用程序」。当前版本使用本地签名，尚未经过 Apple 公证。

## 开始使用

1. 打开 **设置 → 语音服务**，填写自己的[豆包语音 API Key](https://console.volcengine.com/speech/new/setting/apikeys)，点击「保存密钥」。
2. 默认使用 **豆包流式语音识别 2.0**，请确认账户已开通对应服务并有可用额度。
3. 点击「开始转录」，按 macOS 提示允许系统音频录制，然后播放你想转录的内容。
4. 打开悬浮字幕，把窗口放在合适的位置。关闭字幕窗只会隐藏窗口，转录继续进行。

<table>
<tr><th>字幕外观</th><th>语音服务</th></tr>
<tr>
<td width="50%"><img src="docs/images/zh/appearance.png" alt="透明度、字号、主题和语言设置"></td>
<td width="50%"><img src="docs/images/zh/service.png" alt="API Key 与语音模型设置"></td>
</tr>
</table>

截图为真实应用窗口，使用演示文本；英文界面见 [English README](README.en.md)。

| 操作 | 快捷键 |
| --- | --- |
| 开始 / 结束转录 | `⌘ R` |
| 显示 / 隐藏字幕 | `⌘ J` |
| 设置 | `⌘ ,` |
| 导出文本 | `⌘ E` |

快捷键在应用获得焦点时生效。关闭主窗口后，也可通过菜单栏波形图标控制转录。

## 数据与使用须知

音频通过加密连接发送至豆包识别，需联网，服务费用由提供商收取。密钥保存在 macOS 钥匙串；正常使用不保存录音，文字历史保存在本机。当前会采集其他应用的系统输出，请在适合上传这些声音时开启。网络中断可能导致部分文字缺失。

[隐私说明](SECURITY.md) · [参与贡献](CONTRIBUTING.md) · [MIT 许可证](LICENSE)
