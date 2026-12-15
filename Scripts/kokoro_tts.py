#!/usr/bin/env python3
"""Read a summary from stdin or a file and synthesize a 24 kHz WAV."""

import argparse
import json
import sys
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path


def synthesize(args, text):
    import numpy as np
    import soundfile as sf
    from kokoro import KModel, KPipeline

    lang = args.lang
    if lang == "auto":
        letters = [c for c in text if c.isalpha()]
        chinese = sum("\u4e00" <= c <= "\u9fff" for c in letters)
        lang = "zh" if chinese > 0.3 * len(letters) else "en"

    voice = args.voice or ("zf_xiaoxiao" if lang == "zh" else "af_heart")
    voice_path = args.model_dir / "voices" / f"{voice}.pt"
    repo = "hexgrad/Kokoro-82M"
    model = KModel(
        repo_id=repo,
        config=str(args.model_dir / "config.json"),
        model=str(args.model_dir / "kokoro-v1_0.pth"),
    ).eval()
    pipeline = KPipeline(lang_code="z" if lang == "zh" else "a", model=model, repo_id=repo)
    chunks = [
        audio.numpy()
        for _, _, audio in pipeline(text, voice=str(voice_path), speed=args.speed)
        if audio is not None
    ]
    if not chunks:
        raise ValueError("No audio generated")
    samples = np.concatenate(chunks)
    sf.write(args.output, samples, 24000)
    return len(samples)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--text")
    source.add_argument("--text-file", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--model-dir", type=Path, required=True)
    parser.add_argument("--voice", help="Local voice name without the .pt extension")
    parser.add_argument("--speed", type=float, default=1.0)
    parser.add_argument("--lang", choices=["zh", "en", "auto"], default="auto")
    args = parser.parse_args()

    try:
        text = args.text_file.read_text(encoding="utf-8") if args.text_file else args.text
        if text is None:
            text = sys.stdin.read()
        if not text.strip():
            raise ValueError("No input text provided")
        # Some phonemizers print fragments of user input. Keep stdout for the JSON response.
        with redirect_stdout(StringIO()):
            count = synthesize(args, text.strip())
    except Exception as error:
        print(json.dumps({"success": False, "error": str(error)}))
        return 1

    print(json.dumps({
        "success": True,
        "output": str(args.output),
        "duration": count / 24000,
        "samples": count,
    }))
    return 0


if __name__ == "__main__":
    sys.exit(main())
