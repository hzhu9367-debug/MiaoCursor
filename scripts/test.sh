#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/cache
args=(-module-cache-path .build/cache -target arm64-apple-macosx13.0)
swiftc "${args[@]}" Sources/Motion.swift Tests/MotionTests.swift -o .build/motion-tests
.build/motion-tests
swiftc "${args[@]}" Sources/{Coat,Kitten,CatPaw,CatLeg,CatHead,CatTail,Overlay,CursorVisibility,Motion,CatRig,Stride,FrameDriver}.swift Tests/OverlayTests.swift -o .build/placement-tests
.build/placement-tests
# Substitute only CoreAudio I/O in this isolated test executable.
sed -E 's/AudioObject(HasProperty|GetPropertyData|AddPropertyListenerBlock|RemovePropertyListenerBlock)\(/mock\1(/g' Sources/VolumeWatcher.swift > .build/VolumeMock.swift
cat Tests/VolumeTests.swift >> .build/VolumeMock.swift
swiftc "${args[@]}" .build/VolumeMock.swift -o .build/volume-tests
.build/volume-tests
swiftc "${args[@]}" Sources/{Motion,CatRig,Stride}.swift Tests/RigTests.swift -o .build/rig-tests
.build/rig-tests
swiftc "${args[@]}" Sources/{Motion,CatRig,Stride,CatHead,CatTail}.swift Tests/HeadTailTests.swift -o .build/head-tail-tests
.build/head-tail-tests
