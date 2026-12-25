#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/win
mkdir -p "$out"
if [[ "${1:-}" = --fetch-tools ]]; then
  [[ "$(uname -s)" = Darwin ]] || { echo 'Set LLVM_MINGW to the local compiler directory on this platform.' >&2; exit 1; }
  version=20261215
  sha=b4351e7d29b9b0a706802a29e9006b0c617e06608d8d781d521d463c783bf46c
  archive="$out/llvm.tar.xz"
  if [[ ! -f "$archive" ]]; then
    curl -fsSL --max-time 360 --retry 2 \
      "https://github.com/mstorsjo/llvm-mingw/releases/download/$version/llvm-mingw-$version-ucrt-macos-universal.tar.xz" -o "$archive.part"
    mv "$archive.part" "$archive"
  fi
  echo "$sha  $archive" | shasum -a 256 -c -
  mkdir -p "$out/llvm"
  tar -xf "$archive" -C "$out/llvm" --strip-components=1
  exit 0
fi
tc="${LLVM_MINGW:-$out/llvm}/bin"
target=x86_64-w64-mingw32
if [[ ! -x "$tc/$target-clang++" ]]; then
  echo "Missing llvm-mingw. Set LLVM_MINGW or run $0 --fetch-tools on macOS." >&2
  exit 1
fi
python3 windows/assets.py
"$tc/$target-windres" -I . -c 65001 windows/app.rc -O coff -o "$out/app.res"
flags=(-std=c++17 -O2 -DUNICODE -D_UNICODE -DNOMINMAX -D_WIN32_WINNT=0x0A00 -Iwindows -I"$out" -Wall -Wextra)
for src in motion art main ui; do
  "$tc/$target-clang++" "${flags[@]}" -c "windows/$src.cpp" -o "$out/$src.o"
done
"$tc/$target-clang++" -mwindows -municode -static -s -Wl,--dynamicbase,--nxcompat,--high-entropy-va \
  "$out"/{main,ui,motion,art}.o "$out/app.res" -lgdiplus -lgdi32 -luser32 -lshell32 -lcomdlg32 -lwinmm -lole32 -luuid -ladvapi32 -lshcore -o "$out/MiaoCursor.exe"
"$tc/llvm-objdump" -p "$out/MiaoCursor.exe" > "$out/imports.txt"
grep -i 'DLL Name:' "$out/imports.txt"
if grep -Eiq 'DLL Name: (lib|clang)' "$out/imports.txt"; then echo 'Unexpected runtime dependency' >&2; exit 1; fi
file "$out/MiaoCursor.exe"
