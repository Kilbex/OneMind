![OneMind，在 Mac 上本地生成有声摘要](docs/media/onemind.jpg)

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="#安装与运行">安装与运行</a> · <a href="#工作原理">工作原理</a> · <a href="LICENSE">MIT 许可证</a>
</p>

**OneMind** 可以在搭载 Apple 芯片的 Mac 上，把视频、录音、文档或粘贴的文字整理成有声摘要。你可以核对转写稿、手动修改摘要，或请模型再精简一版，然后生成普通话或英语 WAV 音频。完成安装后，模型在本机运行，无需云端 API 密钥。

**试听 14 秒示例**　[普通话 MP3](https://raw.githubusercontent.com/Kilbex/OneMind/main/docs/media/seed-swap-zh.mp3) · [英语 MP3](https://raw.githubusercontent.com/Kilbex/OneMind/main/docs/media/seed-swap-en.mp3)

> [!NOTE]
> 项目已停止开发。欢迎学习、复用代码或创建自己的分支继续维护。原作者不再提供更新或技术支持。

## 把活动通知改成一段简短的广播稿

一场种子交换会临时更换了场地。[原始通知](docs/seed-swap.txt)里还提到了温室维修、种子标签和备用物资。组织者希望听众能记住新地点、入场时间、活动开始时间和下雨时的安排。

![左侧是编辑后的广播稿，右侧是用户的修改要求和模型生成的草稿](docs/media/refine.webp)

右侧的 **Refine with AI** 面板会显示模型改写的草稿。你可以在左侧编辑器中补回遗漏的信息，核对时间、地点，再把书面语改成适合朗读的短句。上面的英语示例使用了图中编辑后的文稿。普通话示例使用了另行撰写的中文稿。

<details>
<summary>查看导入和播放界面</summary>

| 选择媒体、文档或文字 | 播放摘要或定位音频文件 |
| --- | --- |
| ![媒体、文档和文字三种输入方式](docs/media/start.webp) | ![播放按钮及在访达中显示、分享音频的选项](docs/media/audio.webp) |

</details>

## 安装与运行

需要搭载 Apple 芯片的 Mac、macOS 14 或更高版本、完整版 Xcode、Git、CMake 和 Python 3.11。建议使用至少 16 GB 内存，并预留约 15 GB 磁盘空间。安装并选用 Xcode 后，可通过 Homebrew 运行 `brew install cmake python@3.11`。

```sh
git clone https://github.com/Kilbex/OneMind.git
cd OneMind
./build.sh
./build.sh models
open build/Build/Products/Release/OneMind.app
```

也可以[下载源码 ZIP](https://github.com/Kilbex/OneMind/archive/refs/heads/main.zip)，解压后进入项目目录，从 `./build.sh` 开始执行。

- `./build.sh` 编译 whisper.cpp，在 `.venv/` 中安装 Python 依赖和 spaCy 英语模型，然后编译 SwiftUI 应用。
- `./build.sh models` 从 Hugging Face 下载约 6 GB 的模型文件到 `Models/`。这两步都需要联网。
- 请将应用保留在项目目录内。如果使用 Xcode，打开 `OneMind.xcodeproj` 并选择共享的 **OneMind** 方案。该方案会将 `ONEMIND_PROJECT_ROOT` 设为项目根目录。

首次体验时，选择 **Text**，粘贴一段中文或[示例通知](docs/seed-swap.txt)，依次点击 **Continue** 和 **Generate Audio Summary**。**Media** 可导入音视频，**Document** 可读取带文本层的 PDF、纯文本、Markdown 和 RTF 文件。

## 工作原理

| 步骤 | 实现方式 |
| --- | --- |
| 读取输入 | AVFoundation 将媒体转为 16 kHz 单声道音频。PDFKit 和 Foundation 读取文档，扫描版 PDF 需先做文字识别。 |
| 语音转写 | [whisper.cpp](https://github.com/ggml-org/whisper.cpp) 使用 [Whisper large-v3-turbo](https://huggingface.co/ggerganov/whisper.cpp) 转写音视频。文档和粘贴的文字会跳过这一步。 |
| 摘要与改写 | [MLX LM](https://github.com/ml-explore/mlx-lm) 运行 [Qwen2.5-7B-Instruct 4-bit](https://huggingface.co/mlx-community/Qwen2.5-7B-Instruct-4bit)，生成摘要并按要求修改。 |
| 语音合成 | [Kokoro](https://github.com/hexgrad/kokoro) 使用 [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) 根据文稿语言选择声音，输出 24 kHz 音频。 |

可以从 [ProcessingViewModel.swift](OneMind/ViewModels/ProcessingViewModel.swift) 了解完整流程。[Swift 服务](OneMind/Services/)调用 [Python 脚本](Scripts/)下载模型、整理摘要和合成语音。[Extras](Extras/) 保留了早期的 SwiftData 和 Kokoro 实验代码，不参与应用编译。

## 本地文件与隐私

OneMind 在本机处理输入，通过标准输入将文本传给 Python 脚本。安装依赖和点击 **Models needed** 下载模型时会访问外部服务。

**输出文件保存在 `~/OneMind/output/`。** 新建任务不会清空旧文件，下一次运行可能覆盖同名文件。请及时另存需要保留的结果，并在使用后删除含有敏感信息的文件。

| 文件 | 内容 |
| --- | --- |
| `extracted_audio.wav` | 提取或转换后的音频 |
| `transcription.txt` | 音视频转写稿 |
| `summary.txt` | 编辑前的初始摘要 |
| `final_audio.wav` | 最近一次生成的朗读音频 |

## 常见问题

- **提示 Models needed** — 在终端运行 `./build.sh models` 继续下载并查看报错。即使使用文字输入，应用也会检查三组模型是否齐全。
- **Python 报错** — 运行 `./build.sh python` 安装 [requirements.txt](requirements.txt) 中的依赖。移动项目目录后，请在新位置重新创建虚拟环境。
- **只想编译界面** — 运行 `./build.sh xcode` 可单独编译应用，无需下载模型或安装 Python 依赖。运行 `./build.sh whisper` 可单独编译转写工具。
- **输入过长** — 应用会把提取的音频放在内存中，并一次性将整段转写稿交给模型。遇到内存不足或超出上下文长度时，请分段处理。

## 许可证

版权所有 © 2026 Kilbex。OneMind 采用 [MIT 许可证](LICENSE)。外部依赖、模型和音色文件单独分发，适用各自的许可条款。
