#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/profile-film
mkdir -p "$out" .build/cache
case "${1:-1.4.3}" in
    1.4.2) previous=1.4.1; current=scripts/fixtures/1.4.2; title=侧脸对比 ;;
    1.4.3) previous=1.4.2; current=scripts/fixtures/1.4.3; title=圆弧侧脸对比 ;;
    *) echo "Choose version 1.4.2 or 1.4.3" >&2; exit 2 ;;
esac

# Both renderers get the same CatPose. Only the previous head and face
# drawing have their own names. No changes to the shapes or markings.
for name in CatHead Kitten; do
    sed -e 's/CatHead/FormerHead/g; s/Kitten/FormerKitten/g' \
        "scripts/fixtures/$previous/$name.swift" > "$out/Former$name.swift"
done
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 \
    Sources/{Motion,Coat,CatTail,Stride}.swift scripts/fixtures/1.4.3/{CatRig,CatLeg}.swift "$current"/{CatHead,Kitten}.swift "$out"/{FormerCatHead,FormerKitten}.swift \
    scripts/ProfileCompare.swift -o "$out/render"
"$out/render" "$out/sheet.png" "$previous" "${1:-1.4.3}" | ffmpeg -nostdin -hide_banner -loglevel error -y \
    -f rawvideo -pix_fmt rgba -video_size 1536x864 -framerate 60 -i pipe:0 -an \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset veryfast \
    -threads 3 -crf 15 -movflags +faststart "$out/preview.mp4"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$out/preview.mp4"
mv "$out/sheet.png" "$title.png"
mv "$out/preview.mp4" "$title.mp4"
