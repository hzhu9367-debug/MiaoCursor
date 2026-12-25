#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/paw-film
mkdir -p "$out" .build/cache
# The head, tail, pose and timing are shared. Keep just the previous
# arm and pad drawing alongside the current renderer.
for name in Kitten CatLeg; do
    sed -e 's/CatLeg/OldCatLeg/g; s/Kitten/OldKitten/g' \
        "scripts/fixtures/1.4.3/$name.swift" > "$out/Old$name.swift"
done
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    Sources/{Motion,Coat,CatRig,Stride,CatHead,CatTail,CatLeg,CatPaw,Kitten}.swift \
    "$out"/{OldKitten,OldCatLeg}.swift scripts/PawCompare.swift -o "$out/render"
"$out/render" "$out/sheet.png" | ffmpeg -nostdin -hide_banner -loglevel error -y \
    -f rawvideo -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/sheet.png" 举爪对比.png
mv "$out/preview.mp4" 举爪对比.mp4
