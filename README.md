# OneMind

OneMind is a SwiftUI app for Apple Silicon Macs. It turns a recording, a document, or pasted text into a short summary you can read, revise, and listen to in English or Mandarin Chinese.

**Development has ended.** This source release is available for study, reuse, and forks. No further updates or support are planned.

## Try it

Use an Apple Silicon Mac running macOS 14 or later with full Xcode, Git, CMake, and Python 3.11. Allow about 15 GB of free space for dependencies, models, and build products. A Mac with at least 16 GB of memory is recommended.

With Xcode installed and selected, you can install the remaining tools with Homebrew using `brew install cmake python@3.11`. Run the following from the project directory.

```sh
./build.sh
./build.sh models
open build/Build/Products/Release/OneMind.app
```

The first command builds whisper.cpp, installs Python packages and the English spaCy model in `.venv/`, and builds the app. The second downloads about 6 GB of model files from Hugging Face into `Models/`. Setup requires an internet connection.

Keep the app in the checkout. It uses the scripts, Python environment, models, and Whisper executable alongside the source. To run from Xcode, open `OneMind.xcodeproj` and select the shared **OneMind** scheme. It passes the checkout path through `ONEMIND_PROJECT_ROOT`.

1. Choose **Text**, paste a short passage, and click **Continue**. You can also open a recording under **Media** or a text-based PDF, plain text, Markdown, or RTF file under **Document**.
2. Click **Generate Audio Summary**. Review the transcript and summary before sharing the narration.
3. Edit the summary or use **Refine with AI**, then regenerate the audio. Click **Finder** to locate the WAV file.

## Local files and privacy

OneMind processes input locally. The app passes text to its Python helpers through standard input. Model setup and the **Models needed** button contact external download services.

**Outputs remain on disk.** The app writes to `~/OneMind/output/` and reuses the same filenames. A new run can overwrite earlier results, and starting a new session does not erase old files. Copy anything you want to keep and delete sensitive outputs when finished.

| File | Contents |
| --- | --- |
| `extracted_audio.wav` | Audio extracted or converted from media |
| `transcription.txt` | Speech transcript from media |
| `summary.txt` | Initial generated summary, before edits |
| `final_audio.wav` | Most recently generated narration |

## How it works

| Stage | Implementation |
| --- | --- |
| Input | AVFoundation converts media to 16 kHz mono audio. PDFKit and Foundation read documents. Scanned PDFs need a text layer. |
| Transcription | [whisper.cpp](https://github.com/ggml-org/whisper.cpp) runs [Whisper large-v3-turbo](https://huggingface.co/ggerganov/whisper.cpp) on media inputs. Documents and pasted text skip this step. |
| Summarization | [MLX LM](https://github.com/ml-explore/mlx-lm) runs [Qwen2.5-7B-Instruct 4-bit](https://huggingface.co/mlx-community/Qwen2.5-7B-Instruct-4bit) for the first summary and follow-up revisions. |
| Speech | [Kokoro](https://github.com/hexgrad/kokoro) reads the summary with [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) and writes 24 kHz audio. |

The SwiftUI views and processing services live in [OneMind/](OneMind/). [Scripts/](Scripts/) contains the model downloader and the two inference helpers. [Extras/](Extras/) preserves earlier SwiftData and Kokoro experiments outside the app target.

## Troubleshooting

- **Models needed** — Run `./build.sh models` in Terminal to retry an interrupted download and see any errors. The app checks for all three models, even for text input.
- **Python errors** — Run `./build.sh python` to install the versions in [requirements.txt](requirements.txt). If you moved the checkout, recreate the virtual environment at its new location.
- **Build only** — Use `./build.sh xcode` to compile the macOS app without downloading models or installing Python packages. Use `./build.sh whisper` to prepare the transcription executable separately.
- **Long inputs** — OneMind holds extracted audio in memory and passes the transcript to the model in one request. Split large files into shorter sections if you hit memory or context limits.

## License

Copyright (c) 2026 Kilbex. OneMind is released under the [MIT License](LICENSE). The external libraries, models, and voices are distributed separately under their own terms.
