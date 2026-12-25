#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/compare
sed 's/struct Kitten {/struct OldKitten {/' scripts/fixtures/Kitten-v1.swift > .build/compare/OldKitten.swift
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    Sources/{Coat,Motion}.swift scripts/fixtures/v11/{Kitten,CatRig}.swift .build/compare/OldKitten.swift scripts/Comparison.swift \
    -o .build/compare/render
.build/compare/render | ffmpeg -nostdin -hide_banner -loglevel error -y -f rawvideo \
    -pix_fmt rgba -video_size 1280x720 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart .build/compare/preview.mp4
mv .build/compare/preview.mp4 动作对比.mp4
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames 动作对比.mp4
