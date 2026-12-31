#!/bin/bash
# Builds the TinyASR library and downloads its English and Tamil models into .build/tinyasr. Needs Rust.
# Both are pinned: to update, change the two versions, the checksums and Sources/TinyASR/include/tinyasr.h together.
set -euo pipefail
cd "$(dirname "$0")/.."
code=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
models=0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239
dir="$PWD/.build/tinyasr"
mkdir -p "$dir/models"

if [ "$(cat "$dir/built" 2>/dev/null)" != "$code" ]; then
  if [ ! -d "$dir/code" ]; then
    git init -q "$dir/code"
    git -C "$dir/code" remote add origin https://github.com/dkaraush/tinyasr.git
    git -C "$dir/code" sparse-checkout set src include # The repository also holds 2 GB of models.
  fi
  git -C "$dir/code" fetch -q --depth 1 --filter=blob:none origin "$code"
  git -C "$dir/code" checkout -q "$code"
  MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --release --features c-api --manifest-path "$dir/code/Cargo.toml" \
    --target-dir "$dir/target"
  cp "$dir/target/release/libtinyasr.a" "$dir/libtinyasr.a"
  echo "$code" > "$dir/built"
fi

while read -r sum name; do
  [ -f "$dir/models/$name" ] && continue
  curl -fL --progress-bar -o "$dir/$name.gz" \
    "https://huggingface.co/TelegramMessenger/TinyASR/resolve/$models/models/$name.gz"
  echo "$sum  $dir/$name.gz" | shasum -a 256 -c - >/dev/null
  gunzip -c "$dir/$name.gz" > "$dir/$name.part"
  mv "$dir/$name.part" "$dir/models/$name"
  rm "$dir/$name.gz"
done <<'LIST'
5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53 en-ru-uk.tzf
650a602c38c3472f0edc7aed79419fa059dc1b8887dc2e49e2333503add04853 ta-te-kn-ml.tzf
4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13 silero_vad.onnx
LIST
