#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

output="喵光标.app"
plutil -lint Info.plist

mkdir -p .build/cache
stage="$(mktemp -d /private/tmp/MiaoBuild.XXXXXXXX)"
bundle="$stage/$output"
contents="$bundle/Contents"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$output" ]]; then
        mv "$stage/previous.app" "$output" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

mkdir -p "$contents/MacOS" "$contents/Resources"
cp -X Info.plist "$contents/Info.plist"
ditto --norsrc --noextattr --noacl Resources "$contents/Resources"
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    -swift-version 5 -O -whole-module-optimization Sources/*.swift \
    -o ".build/MiaoCursor"
cp -X .build/MiaoCursor "$contents/MacOS/MiaoCursor"

if [[ -f "$contents/Resources/AppIcon.icns" && "$contents/Resources/AppIcon.icns" -nt .build/Icon.png ]]; then
    : # Already rendered by the artwork script or supplied with the project.
elif [[ -f .build/Icon.png ]]; then
    icons="$stage/AppIcon.iconset"
    mkdir -p "$icons"
    for size in 16 32 128 256 512; do
        twice=$((size * 2))
        sips -z "$size" "$size" .build/Icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
        sips -z "$twice" "$twice" .build/Icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns -o "$contents/Resources/AppIcon.icns" "$icons"
else
    plutil -remove CFBundleIconFile "$contents/Info.plist"
fi

# Remove only Finder metadata on the freshly staged app if present.
for key in com.apple.FinderInfo com.apple.ResourceFork; do
    xattr -rd "$key" "$bundle" 2>/dev/null || true
done
codesign --force --verbose=4 --timestamp=none --sign - "$bundle"
codesign --verify --strict --verbose=2 "$bundle"

# Replace only a verified build. Restore the previous bundle if the final move fails.
if [[ -e "$output" || -L "$output" ]]; then
    if [[ -L "$output" || "$(plutil -extract CFBundleIdentifier raw -o - "$output/Contents/Info.plist" 2>/dev/null)" != "local.miaocursor.desktop" ]]; then
        echo "目标位置不是本项目生成的应用，已保留原文件。请先检查 $PWD/$output" >&2
        exit 1
    fi
    mv "$output" "$stage/previous.app"
fi
mv "$bundle" "$output"
echo "构建完成  $PWD/$output"
