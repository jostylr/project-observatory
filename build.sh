#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
configuration="${1:-release}"
swift build ${SWIFT_BUILD_FLAGS:-} -c "$configuration"
bin=$(swift build ${SWIFT_BUILD_FLAGS:-} -c "$configuration" --show-bin-path)
app="$PWD/build/Project Observatory.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Observatory" "$app/Contents/MacOS/Observatory"
cp "$bin/observe" "$app/Contents/MacOS/observe"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.jostylr.project-observatory</string>
<key>CFBundleName</key><string>Project Observatory</string>
<key>CFBundleExecutable</key><string>Observatory</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app/Contents/MacOS/observe"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$app"
