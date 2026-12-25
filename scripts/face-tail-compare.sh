#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/face-tail-film
base=scripts/fixtures/1.3
mkdir -p "$out/cache"

# Namespace the previous rig as well as the drawings. Both renderers
# receive the same mouse samples, even when their responses differ.
for name in Kitten CatRig CatLeg Stride; do
    sed -e 's/CatRig/OldCatRig/g; s/CatPose/OldCatPose/g; s/Kitten/OldKitten/g' \
        -e 's/Stride/OldStride/g; s/CatLeg/OldCatLeg/g' \
        -e 's/angleDelta(/oldAngleDelta(/g; s/smooth(/oldSmooth(/g; s/mix(/oldMix(/g; s/unit(/oldUnit(/g' \
        "$base/$name.swift" > "$out/Old$name.swift"
done
swiftc -module-cache-path "$out/cache" -target arm64-apple-macosx13.0 \
    Sources/{Motion,Coat,Stride}.swift scripts/fixtures/1.4.3/{CatRig,CatLeg}.swift scripts/fixtures/1.4/{Kitten,CatTail,CatHead}.swift \
    "$out"/{OldCatRig,OldStride,OldCatLeg,OldKitten}.swift \
    scripts/FaceTailCompare.swift -o "$out/render"
"$out/render" "$out/sheet.png" | ffmpeg -nostdin -hide_banner -loglevel error -y \
    -f rawvideo -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/sheet.png" 脸型尾巴对比.png
mv "$out/preview.mp4" 脸型尾巴对比.mp4
