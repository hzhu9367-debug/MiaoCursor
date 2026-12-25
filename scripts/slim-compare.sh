#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/slim-compare
mkdir -p "$out/cache"
# Freeze only the artwork. Both versions share the 1.4 rig and every pose.
for name in CatTail CatHead Kitten; do
    sed -e 's/CatTail/PreviousTail/g; s/CatHead/PreviousHead/g; s/Kitten/PreviousKitten/g' \
        "scripts/fixtures/1.4/$name.swift" > "$out/Previous$name.swift"
done
swiftc -module-cache-path "$out/cache" -target arm64-apple-macosx13.0 \
    Sources/{Motion,Coat,CatTail,Stride}.swift scripts/fixtures/1.4.3/{CatRig,CatLeg}.swift scripts/fixtures/1.4.1/{CatHead,Kitten}.swift \
    "$out"/{PreviousCatHead,PreviousCatTail,PreviousKitten}.swift \
    scripts/SlimCompare.swift -o "$out/render"
"$out/render" "$out/sheet.png" | ffmpeg -nostdin -hide_banner -loglevel error -y \
    -f rawvideo -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/sheet.png" 脸型与白袜修正.png
mv "$out/preview.mp4" 脸型与白袜修正.mp4
