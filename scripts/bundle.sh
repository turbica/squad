#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/build/Squad.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$ROOT_DIR/build/Squad.iconset"

CREATE_ZIP=false
UNIVERSAL=false
for arg in "$@"; do
    case "$arg" in
        --zip) CREATE_ZIP=true ;;
        --universal) UNIVERSAL=true ;;
        *)
            echo "Unknown option: $arg" >&2
            echo "Usage: $0 [--zip] [--universal]" >&2
            exit 1
            ;;
    esac
done

if [ -z "${DEVELOPER_DIR:-}" ]; then
    SELECTED_DEV="$(xcode-select -p 2>/dev/null || true)"
    if [ -n "$SELECTED_DEV" ] && [ -x "$SELECTED_DEV/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift" ]; then
        export DEVELOPER_DIR="$SELECTED_DEV"
    elif [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
        export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
    fi
fi

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/tmp/squad-module-cache}"
export SWIFT_MODULE_CACHE_PATH="${SWIFT_MODULE_CACHE_PATH:-/tmp/squad-module-cache}"

if [ -n "${DEVELOPER_DIR:-}" ] && [ -x "$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift" ]; then
    SWIFT_BIN="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
else
    SWIFT_BIN="$(command -v swift)"
fi

if [ -n "${DEVELOPER_DIR:-}" ] && [ -x "$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/lipo" ]; then
    LIPO_BIN="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/lipo"
else
    LIPO_BIN="$(command -v lipo)"
fi

SQUAD_VERSION="${SQUAD_VERSION:-1.0.0}"
SQUAD_BUNDLE_ID="${SQUAD_BUNDLE_ID:-dev.jorgeturbica.squad}"

echo "Building Squad (release ${SQUAD_VERSION})..."
cd "$ROOT_DIR"

if [ "$UNIVERSAL" = true ]; then
    echo "Building arm64 slice..."
    "$SWIFT_BIN" build -c release --disable-sandbox --arch arm64 --product Squad
    ARM64_BIN="$("$SWIFT_BIN" build -c release --disable-sandbox --arch arm64 --show-bin-path)/Squad"
    if [ ! -f "$ARM64_BIN" ]; then
        echo "Error: arm64 binary not found at $ARM64_BIN" >&2
        exit 1
    fi

    echo "Building x86_64 slice..."
    "$SWIFT_BIN" build -c release --disable-sandbox --arch x86_64 --product Squad
    X86_64_BIN="$("$SWIFT_BIN" build -c release --disable-sandbox --arch x86_64 --show-bin-path)/Squad"
    if [ ! -f "$X86_64_BIN" ]; then
        echo "Error: x86_64 binary not found at $X86_64_BIN" >&2
        exit 1
    fi

    rm -rf "$APP_DIR" "$ICONSET_DIR"
    mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
    "$LIPO_BIN" -create "$ARM64_BIN" "$X86_64_BIN" -output "$MACOS_DIR/Squad"
    "$LIPO_BIN" -info "$MACOS_DIR/Squad"
else
    "$SWIFT_BIN" build -c release --disable-sandbox --product Squad

    BIN_PATH="$("$SWIFT_BIN" build -c release --disable-sandbox --show-bin-path)/Squad"
    if [ ! -f "$BIN_PATH" ]; then
        echo "Error: compiled binary not found at $BIN_PATH" >&2
        exit 1
    fi

    rm -rf "$APP_DIR" "$ICONSET_DIR"
    mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
    cp "$BIN_PATH" "$MACOS_DIR/Squad"
fi
chmod +x "$MACOS_DIR/Squad"

echo "Generating AppIcon.icns..."
"$SWIFT_BIN" "$ROOT_DIR/scripts/generate_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Squad</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${SQUAD_BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Squad</string>
    <key>CFBundleDisplayName</key>
    <string>Squad</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${SQUAD_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

echo "Ad-hoc code signing Squad.app..."
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --verbose "$APP_DIR"

echo "Bundle ready at: $APP_DIR"

if [ "$CREATE_ZIP" = true ]; then
    ZIP_PATH="$ROOT_DIR/build/Squad-${SQUAD_VERSION}-macOS.zip"
    rm -f "$ZIP_PATH"
    ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"
    echo "Release archive ready at: $ZIP_PATH"
fi
