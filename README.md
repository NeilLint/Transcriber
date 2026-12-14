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
- **录音回放**：本地保存录音与文字，点击时间戳可从对应位置播放。给记录命名即可长期保留。
- **重新转写**：用豆包录音文件识别生成录音稿，随时切换实时稿与录音稿，复制或导出当前版本。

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

## 回放和重新转写

结束转录后，点击播放按钮、拖动进度条或点击句子前的时间戳即可回听。也可以打开「历史转录」选择带波形图标的记录。点文件夹按钮可在访达中找到 WAV 文件。旧版本仅保存了文字，无法补回录音。

在 **历史转录** 中点记录右侧的铅笔，输入名称并保存。已命名的记录带有书签标记，可用「已命名」筛选。它们的原始录音、实时稿和录音稿会保留到你手动删除，不占最近 50 条未命名记录的额度。只有文字的旧记录也可以命名。

新名称会同步到本地 WAV 文件和文本导出时的默认文件名。同名录音分目录保存，已有的外部导出文件保持不变。

点 **重新转写 → 上传并转写** 后，应用会把本次录音直接发送至豆包录音文件识别极速版（`volc.bigasr.auc_turbo`）。这需要相应服务权限，可能单独计费。长录音每段最多 5 分钟，尽量在停顿处切分。全部成功后更新录音稿，实时稿始终保留。取消或失败不会覆盖已有稿件，已经提交的音频仍可能计费。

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

实时转录会采集其他应用的系统输出，经加密连接发送至豆包识别，并在本机保存录音和文字。请确认可以录制和上传这些声音后再开启。网络中断可能导致实时稿缺字。密钥保存在 macOS 钥匙串。

录音位于 `~/Library/Application Support/Transcriber/Recordings/`，16 kHz 单声道 WAV 每小时约 115 MB。手动删除记录或未命名记录超过 50 条时，被移除记录的原始录音会移至废纸篓。

[隐私说明](SECURITY.md) · [参与贡献](CONTRIBUTING.md) · [MIT 许可证](LICENSE)
