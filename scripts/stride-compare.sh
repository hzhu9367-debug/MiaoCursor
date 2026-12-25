#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/stride-film
mkdir -p "$out" .build/cache
# Keep the reference implementation untouched. Only namespace its symbols.
for source in Kitten CatRig; do
    sed -e 's/CatRig/OldCatRig/g; s/CatPose/OldCatPose/g; s/Kitten/OldKitten/g' \
        -e 's/angleDelta(/oldAngleDelta(/g; s/smooth(/oldSmooth(/g; s/mix(/oldMix(/g; s/unit(/oldUnit(/g' \
        "scripts/fixtures/v11/$source.swift" > "$out/Old$source.swift"
done
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    Sources/{Coat,Motion,CatRig,Stride}.swift scripts/fixtures/v12/Kitten.swift \
    "$out"/{OldKitten,OldCatRig}.swift scripts/StrideCompare.swift -o "$out/render"
"$out/render" | ffmpeg -nostdin -hide_banner -loglevel error -y -f rawvideo \
    -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/preview.mp4" 奔跑对比.mp4
