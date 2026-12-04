#!/bin/bash
set -euo pipefail
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "SDK: $SDK"
xcrun -sdk iphoneos clang -arch arm64 -fobjc-arc -miphoneos-version-min=15.0 -isysroot "$SDK" -dynamiclib -install_name @executable_path/Frameworks/HJFilza.dylib -o HJFilza.dylib HJFilza.m HJNewUI.m HJShim.m WQLicense.m WQLicenseUI.m WQLicenseDiag.m -framework Foundation -framework UIKit -framework WebKit -framework QuartzCore -framework CoreGraphics -framework Security
if ! command -v ldid >/dev/null 2>&1; then brew install ldid >/dev/null 2>&1 || true; fi
if command -v ldid >/dev/null 2>&1; then ldid -S HJFilza.dylib; else codesign --force --sign - HJFilza.dylib; fi
file HJFilza.dylib
ls -lh HJFilza.dylib
