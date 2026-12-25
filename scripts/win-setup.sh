#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/.build/win"
tools="$out/nsis-tools"
mkdir -p "$tools"

# Optional, Mac Apple silicon only. Pinned arm64_tahoe digests from
# https://formulae.brew.sh/api/formula/{makensis,sevenzip}.json
# Extract locally. No brew install, root privileges, or global PATH change.
fetch_bottle() {
  local name="$1" digest="$2" token archive="$tools/$1.tar.gz"
  if [[ ! -f "$archive" ]]; then
    token=$(curl -fsSL --max-time 30 "https://ghcr.io/token?service=ghcr.io&scope=repository:homebrew/core/$name:pull" |
      python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')
    curl -fsSL --max-time 120 --retry 2 -H "Authorization: Bearer $token" \
      "https://ghcr.io/v2/homebrew/core/$name/blobs/sha256:$digest" -o "$archive.part"
    mv "$archive.part" "$archive"
  fi
  echo "$digest  $archive" | shasum -a 256 -c -
  mkdir -p "$tools/$name"
  tar xzf "$archive" -C "$tools/$name" --strip-components=2
}
if [[ "${1:-}" = --fetch-tools ]]; then
  [[ "$(uname -sm)" = "Darwin arm64" ]] || { echo "Use local makensis and 7zz on this platform." >&2; exit 1; }
  fetch_bottle makensis e7c507dc02c50a630db44948fc68ff4dea7c2bae64592d96d134952c2624ddc1
  fetch_bottle sevenzip 634f2c2ddeb348c0ed2780aa584ac3ee8d95b587f8abcc47ec5adec4860b733a
  exit 0
fi

compiler="${MAKENSIS:-$tools/makensis/bin/makensis}"
extractor="${SEVENZIP:-$tools/sevenzip/libexec/7zz}"
if [[ "$compiler" = "$tools/makensis/bin/makensis" && -x "$compiler" ]]; then
  export NSISDIR="$tools/makensis/share/nsis"
fi
if [[ ! -x "$compiler" ]]; then compiler=$(command -v makensis || true); fi
if [[ ! -x "$extractor" ]]; then extractor=$(command -v 7zz || command -v 7z || true); fi
if [[ -z "$compiler" || -z "$extractor" ]]; then
  echo "Need makensis 3 and 7-Zip. On Apple silicon, run $0 --fetch-tools first." >&2
  exit 1
fi

payload="$out/MiaoCursor.exe"
icon="$out/MiaoCursor.ico"
credits="$PWD/Resources/Credits.txt"
name="MiaoCursor-1.4.4-Windows-x64-Setup.exe"
if [[ ! -f "$payload" || ! -f "$icon" ]]; then
  echo "Build the application first with ./scripts/build-windows.sh" >&2
  exit 1
fi
python3 - "$payload" <<'PY'
from pathlib import Path
import struct, sys
data=Path(sys.argv[1]).read_bytes()
pe=struct.unpack_from('<I',data,0x3c)[0]
if data[:2] != b'MZ' or data[pe:pe+6] != b'PE\0\0\x64\x86':
    sys.exit('Expected an x86-64 Windows executable.')
if not all(t.encode('utf-16le') in data for t in ['MiaoCursor.exe','喵光标','1.4.4']):
    sys.exit('Expected MiaoCursor 1.4.4 resources.')
PY

stage=$(mktemp -d "$out/installer.XXXXXXXX")
args=(-NOCONFIG -WX -V2 -INPUTCHARSET UTF8 "-DOUTPUT=$stage/$name" "-DICONFILE=$icon"
      "-DPAYLOAD=$payload" "-DCREDITS=$credits")
# The welcome and finish pages use the same project renderer as the Mac app.
if [[ $(uname -s) = Darwin ]] && command -v swiftc >/dev/null; then
  cat > "$stage/Wizard.swift" <<'SWIFT'
import AppKit
@main enum Wizard {
    static func main() throws {
        let w = 328, h = 628
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.translateBy(x:0,y:CGFloat(h))
        c.scaleBy(x:2,y:-2)
        c.drawLinearGradient(CGGradient(colorsSpace:nil,colors:[NSColor(hex:"FFEBAB").cgColor,
            NSColor(hex:"FFCE60").cgColor] as CFArray,locations:nil)!,
            start:CGPoint(x:0,y:0),end:CGPoint(x:164,y:314),options:[])
        c.setFillColor(NSColor.white.withAlphaComponent(0.42).cgColor)
        for x in stride(from:10,to:164,by:18) {
            for y in stride(from:12,to:314,by:18) {
                c.fillEllipse(in:CGRect(x:x,y:y,width:2,height:2))
            }
        }
        c.setFillColor(NSColor(hex:"61422A").withAlphaComponent(0.14).cgColor)
        c.fillEllipse(in:CGRect(x:33,y:194,width:98,height:9))
        c.translateBy(x:17,y:91)
        c.scaleBy(x:1.13,y:1.13)
        Kitten(.ink).draw(c,action:.move,time:0.078,marker:true)
        var bmp = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.bmp,properties:[:])!
        // NSIS expects a bottom-up bitmap. AppKit may emit a top-down DIB.
        let rows = bmp.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:22,as:Int32.self) }
        if rows < 0 {
            let offset = Int(bmp.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:10,as:UInt32.self) })
            let bytes = (bmp.count-offset)/h
            let topDown = bmp
            bmp = bmp.prefix(offset)
            withUnsafeBytes(of:Int32(h).littleEndian) { bmp.replaceSubrange(22..<26,with:$0) }
            for i in (0..<h).reversed() {
                let start = offset+i*bytes
                bmp.append(topDown[start..<(start+bytes)])
            }
        }
        try bmp.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
    }
}
SWIFT
  mkdir -p .build/cache
  swiftc -module-cache-path .build/cache Sources/{Motion,Coat,CatRig,Stride,CatLeg,CatPaw,CatTail,CatHead,Kitten}.swift \
    "$stage/Wizard.swift" -o "$stage/wizard"
  "$stage/wizard" "$stage/Welcome.bmp"
  args+=("-DPANEL=$stage/Welcome.bmp")
fi

"$compiler" "${args[@]}" windows/setup.nsi
"$extractor" x -y "-o$stage/extract" "$stage/$name" MiaoCursor.exe Credits.txt Uninstall.exe >/dev/null
cmp "$payload" "$stage/extract/MiaoCursor.exe"
cmp "$credits" "$stage/extract/Credits.txt"
test -s "$stage/extract/Uninstall.exe"
mv "$stage/$name" "$name"
shasum -a 256 "$name"
