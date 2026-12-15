#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WHISPER="$ROOT/Libs/whisper.cpp"
PYTHON="$ROOT/.venv/bin/python3"

fail() { echo "[OneMind] $*" >&2; exit 1; }

setup_whisper() {
    command -v cmake >/dev/null || fail "Install CMake first."
    if [[ ! -d "$WHISPER" ]]; then
        mkdir -p "$ROOT/Libs"
        git clone --branch v1.8.2 --depth 1 https://github.com/ggml-org/whisper.cpp.git "$WHISPER"
    fi

    if [[ ! -x "$WHISPER/build/bin/whisper-cli" ]]; then
        cmake -S "$WHISPER" -B "$WHISPER/build" \
            -DCMAKE_OSX_ARCHITECTURES=arm64 \
            -DCMAKE_BUILD_TYPE=Release \
            -DGGML_METAL=ON \
            -DBUILD_SHARED_LIBS=OFF \
            -DWHISPER_BUILD_TESTS=OFF
        cmake --build "$WHISPER/build" --target whisper-cli --parallel "$(sysctl -n hw.ncpu)"
    fi
    echo "[OneMind] whisper-cli ready"
}

setup_python() {
    if [[ ! -x "$PYTHON" ]]; then
        command -v python3.11 >/dev/null || fail "Install Python 3.11 first."
        python3.11 -m venv "$ROOT/.venv"
    fi
    "$PYTHON" -m pip install -r "$ROOT/requirements.txt"
    if ! "$PYTHON" -m pip show en-core-web-sm >/dev/null 2>&1; then
        "$PYTHON" -m pip install \
            "https://github.com/explosion/spacy-models/releases/download/en_core_web_sm-3.8.0/en_core_web_sm-3.8.0-py3-none-any.whl#sha256=1932429db727d4bff3deed6b34cfc05df17794f4a52eeb26cf8928f7c1a0fb85"
    fi
}

download_models() {
    [[ -x "$PYTHON" ]] || fail "Run ./build.sh python first."
    "$PYTHON" "$ROOT/Scripts/download_models.py" "$@"
}

build_app() {
    xcodebuild -project "$ROOT/OneMind.xcodeproj" \
        -scheme OneMind -configuration Release \
        -destination 'platform=macOS,arch=arm64' \
        -derivedDataPath "$ROOT/build" build
    echo "[OneMind] Built $ROOT/build/Build/Products/Release/OneMind.app"
}

case "${1:-all}" in
    all)
        [[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || fail "Use an Apple Silicon Mac."
        xcodebuild -version >/dev/null || fail "Install Xcode and select it as the active developer directory."
        setup_whisper
        setup_python
        build_app
        echo "[OneMind] Run ./build.sh models to download model weights before first use."
        ;;
    whisper) setup_whisper ;;
    python)  setup_python ;;
    kokoro)  download_models kokoro ;;
    models)  download_models ;;
    xcode)   build_app ;;
    *) fail "Usage: ./build.sh [all|whisper|python|models|kokoro|xcode]" ;;
esac
