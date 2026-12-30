#!/bin/bash
# Builds MenubarTodo.app with swiftc (no Xcode project needed).
# Usage: bash build.sh            build only
#        bash build.sh --install  build and copy to ~/Applications
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MenubarTodo"
APP_DIR="$ROOT/${APP_NAME}.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

SWIFTC="${SWIFTC:-}"
if [[ -z "$SWIFTC" ]] && command -v xcrun >/dev/null 2>&1; then
  SWIFTC="$(xcrun --find swiftc 2>/dev/null || true)"
fi
if [[ -z "$SWIFTC" ]] && command -v swiftc >/dev/null 2>&1; then
  SWIFTC="$(command -v swiftc)"
fi
if [[ -z "$SWIFTC" || ! -x "$SWIFTC" ]]; then
  echo "swiftc not found. Install Xcode or the Command Line Tools: xcode-select --install"
  exit 1
fi

ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macos13.0"

SDK_PATH=""
if command -v xcrun >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
fi

echo "Building ${APP_NAME}.app (target ${TARGET})…"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

cat > "$CONTENTS/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>Menubar Todo</string>
	<key>CFBundleExecutable</key>
	<string>MenubarTodo</string>
	<key>CFBundleIdentifier</key>
	<string>com.mikhail-chugaev.menubartodo</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>MenubarTodo</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.productivity</string>
	<key>LSMinimumSystemVersion</key>
	<string>13.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$CONTENTS/PkgInfo"

shopt -s nullglob
SWIFT_SOURCES=( "$ROOT"/Sources/*.swift )
if [[ ${#SWIFT_SOURCES[@]} -eq 0 ]]; then
  echo "No Swift sources found in Sources/."
  exit 1
fi

SWIFT_CMD=("$SWIFTC" -O -target "$TARGET")
if [[ -n "$SDK_PATH" ]]; then
  SWIFT_CMD+=(-sdk "$SDK_PATH")
fi
SWIFT_CMD+=( "${SWIFT_SOURCES[@]}" )
SWIFT_CMD+=(
  -o "$MACOS_DIR/$APP_NAME"
  -framework AppKit
  -framework SwiftUI
  -framework Combine
  -framework ServiceManagement
)
"${SWIFT_CMD[@]}"

if command -v codesign >/dev/null 2>&1; then
  codesign -s - --force --deep --timestamp=none "$APP_DIR"
  echo "Signed ad hoc."
else
  echo "Warning: codesign not found, the app is unsigned."
fi

echo "Done: $APP_DIR"

if [[ "${1:-}" == "--install" ]]; then
  INSTALL_DIR="${HOME}/Applications"
  INSTALL_APP="$INSTALL_DIR/${APP_NAME}.app"
  mkdir -p "$INSTALL_DIR"
  if pgrep -x "$APP_NAME" >/dev/null; then
    echo "The app is running. Quit it from its menu, then copy the build manually:"
    echo "  cp -R \"$APP_DIR\" \"$INSTALL_DIR/\""
  else
    rm -rf "$INSTALL_APP"
    cp -R "$APP_DIR" "$INSTALL_APP"
    echo "Copied to $INSTALL_APP"
    echo "Launch: open \"$INSTALL_APP\""
  fi
fi
