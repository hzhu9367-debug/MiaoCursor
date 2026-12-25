#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/cache
swiftc -module-cache-path .build/cache -target arm64-apple-macosx13.0 Sources/{Coat,Kitten,CatPaw,CatLeg,CatHead,CatTail,Motion,CatRig,Stride}.swift scripts/Artwork.swift -o .build/art
.build/art
