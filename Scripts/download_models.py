#!/usr/bin/env python3
"""Fetch only the model files used by OneMind, at known revisions."""

import argparse
import os
from pathlib import Path

from huggingface_hub import snapshot_download


MODELS_DIR = Path(os.environ.get("MODELS_DIR", Path(__file__).resolve().parents[1] / "Models"))
MODELS = {
    "whisper": (
        "ggerganov/whisper.cpp",
        "5359861c739e955e79d9a303bcbc70fb988958b1",
        ["ggml-large-v3-turbo.bin"],
    ),
    "qwen": (
        "mlx-community/Qwen2.5-7B-Instruct-4bit",
        "c26a38f6a37d0a51b4e9a1eb3026530fa35d9fed",
        ["*.json", "merges.txt", "model.safetensors"],
    ),
    "kokoro": (
        "hexgrad/Kokoro-82M",
        "f3ff3571791e39611d31c381e3a41a3af07b4987",
        ["config.json", "kokoro-v1_0.pth", "voices/af_heart.pt", "voices/zf_xiaoxiao.pt"],
    ),
}


def download(name):
    repo, revision, files = MODELS[name]
    print(f"[OneMind] Downloading {name.title()} from {repo}", flush=True)
    snapshot_download(
        repo_id=repo,
        revision=revision,
        local_dir=MODELS_DIR / name,
        allow_patterns=files,
    )
    print(f"[OneMind] {name.title()} ready", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", nargs="?", choices=MODELS, help="Defaults to all models")
    args = parser.parse_args()
    for model in [args.model] if args.model else MODELS:
        download(model)
