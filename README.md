![OneMind — Local audio summaries for Mac](docs/media/onemind.jpg)

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="#build-on-macos">Build on macOS</a> · <a href="#how-it-works">How it works</a> · <a href="LICENSE">MIT license</a>
</p>

**OneMind** turns videos, audio recordings, documents, and pasted text into narrated summaries on Apple Silicon Macs. Read the transcript, edit the script or ask for a shorter version, then generate a WAV in English or Mandarin. The models run locally after setup. No cloud API key is needed.

**Hear a 14-second example** &nbsp; [English MP3](https://raw.githubusercontent.com/Kilbex/OneMind/main/docs/media/seed-swap-en.mp3) · [普通话 MP3](https://raw.githubusercontent.com/Kilbex/OneMind/main/docs/media/seed-swap-zh.mp3)

> [!NOTE]
> Development has ended. This is a source release for anyone who wants to study the app, reuse the code, or maintain a fork. No further updates or support are planned.

## From a long note to a short announcement

A seed swap has moved to a new venue. The [original note](docs/seed-swap.txt) also covers greenhouse repairs, labeling seeds, and spare supplies. The organizer wants a spoken reminder that keeps the location, times, and rain plan.

![OneMind’s Summary tab with the edited announcement on the left and the refinement request and draft on the right](docs/media/refine.webp)

The **Refine with AI** panel shows the model’s draft on the right. The editor on the left lets you restore details, check names and numbers, and adjust how the text sounds. The English clip above uses that edited script. The Mandarin clip uses a separately written Chinese version of the same announcement.

<details>
<summary>See the input and playback screens</summary>

| Choose a recording, document, or text | Play the narration or find the WAV |
| --- | --- |
| ![OneMind’s input selector and media drop area](docs/media/start.webp) | ![Audio playback with Finder and Share buttons](docs/media/audio.webp) |

</details>

## Build on macOS

Use an Apple Silicon Mac with macOS 14 or later, full Xcode, Git, CMake, and Python 3.11. Allow about 15 GB of free space. At least 16 GB of memory is recommended. With Xcode installed and selected, you can install CMake and Python with `brew install cmake python@3.11`.

```sh
git clone https://github.com/Kilbex/OneMind.git
cd OneMind
./build.sh
./build.sh models
open build/Build/Products/Release/OneMind.app
```

You can also [download the source ZIP](https://github.com/Kilbex/OneMind/archive/refs/heads/main.zip), extract it, and start with `./build.sh` in the extracted directory.

- `./build.sh` builds whisper.cpp, installs the Python dependencies and English spaCy model in `.venv/`, and compiles the SwiftUI app.
- `./build.sh models` downloads about 6 GB of model files from Hugging Face into `Models/`. Both setup steps need internet access.
- Keep the app inside the checkout. To run from Xcode, open `OneMind.xcodeproj` and select the shared **OneMind** scheme. It sets `ONEMIND_PROJECT_ROOT` to the checkout directory.

For a first run, choose **Text**, paste the [example note](docs/seed-swap.txt), and click **Continue** → **Generate Audio Summary**. The **Media** tab accepts recordings and videos. **Document** reads text-based PDFs, plain text, Markdown, and RTF.

## How it works

| Stage | Implementation |
| --- | --- |
| Input | AVFoundation converts media to 16 kHz mono audio. PDFKit and Foundation read documents. Scanned PDFs need a text layer. |
| Transcription | [whisper.cpp](https://github.com/ggml-org/whisper.cpp) runs [Whisper large-v3-turbo](https://huggingface.co/ggerganov/whisper.cpp) on media. Documents and pasted text skip this step. |
| Summarization | [MLX LM](https://github.com/ml-explore/mlx-lm) runs [Qwen2.5-7B-Instruct 4-bit](https://huggingface.co/mlx-community/Qwen2.5-7B-Instruct-4bit) for the first summary and follow-up revisions. |
| Speech | [Kokoro](https://github.com/hexgrad/kokoro) uses [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) to narrate the script at 24 kHz. The script language determines the voice. |

Start with [ProcessingViewModel.swift](OneMind/ViewModels/ProcessingViewModel.swift) to follow the pipeline. The [Swift services](OneMind/Services/) call the [Python helpers](Scripts/) for model downloads, summarization, and speech. [Extras](Extras/) contains earlier SwiftData and Kokoro experiments outside the app target.

## Local files and privacy

OneMind processes input on your Mac and passes text to its Python helpers through standard input. Setup and the **Models needed** button contact external download services.

**Outputs remain in `~/OneMind/output/`.** Starting a new session leaves earlier files on disk. A later run can overwrite files with the same names. Copy anything you want to keep and delete sensitive outputs when finished.

| File | Contents |
| --- | --- |
| `extracted_audio.wav` | Audio extracted or converted from media |
| `transcription.txt` | Speech transcript from media |
| `summary.txt` | Initial generated summary, before edits |
| `final_audio.wav` | Most recently generated narration |

## Troubleshooting

- **Models needed** — Run `./build.sh models` in Terminal to retry an interrupted download and see any errors. The app checks for all three models, even for text input.
- **Python errors** — Run `./build.sh python` to install the versions in [requirements.txt](requirements.txt). If you moved the checkout, recreate the virtual environment at its new location.
- **Build only** — Use `./build.sh xcode` to compile the app without downloading models or installing Python packages. Use `./build.sh whisper` to prepare the transcription executable separately.
- **Long inputs** — OneMind holds extracted audio in memory and passes the transcript to the model in one request. Split large files into shorter sections if you hit memory or context limits.

## License

Copyright (c) 2026 Kilbex. OneMind is released under the [MIT License](LICENSE). The external libraries, models, and voices are distributed separately under their own terms.
