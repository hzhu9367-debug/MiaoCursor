#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/leg-film
mkdir -p "$out" .build/cache
sed 's/Kitten/OldKitten/g' scripts/fixtures/v12/Kitten.swift > "$out/OldKitten.swift"
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    Sources/{Stride,Motion,Coat}.swift scripts/fixtures/1.4.3/CatLeg.swift scripts/fixtures/1.3/{CatRig,Kitten}.swift \
    "$out/OldKitten.swift" scripts/LegCompare.swift -o "$out/render"
"$out/render" "$out/sheet.png" | ffmpeg -nostdin -hide_banner -loglevel error -y \
    -f rawvideo -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/sheet.png" 腿形对比.png
mv "$out/preview.mp4" 腿形对比.mp4
