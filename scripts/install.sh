#!/bin/bash
# Downloads the latest Menubar Todo release, installs it to /Applications
# (or ~/Applications if /Applications is not writable), removes the quarantine
# attribute, and launches the app.
#
# Usage: curl -fsSL https://raw.githubusercontent.com/m-chugaev/menubar-todo/main/scripts/install.sh | bash
set -euo pipefail

main() {
APP_NAME="MenubarTodo"
DOWNLOAD_URL="https://github.com/m-chugaev/menubar-todo/releases/latest/download/${APP_NAME}.zip"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Menubar Todo runs only on macOS." >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading the latest release of Menubar Todo…"
curl -fsSL "$DOWNLOAD_URL" -o "$TMP/${APP_NAME}.zip"
ditto -x -k "$TMP/${APP_NAME}.zip" "$TMP"

if [[ ! -x "$TMP/${APP_NAME}.app/Contents/MacOS/$APP_NAME" ]]; then
  echo "The downloaded archive does not contain ${APP_NAME}.app." >&2
  exit 1
fi

DEST_DIR="/Applications"
if [[ ! -w "$DEST_DIR" ]]; then
  DEST_DIR="${HOME}/Applications"
  mkdir -p "$DEST_DIR"
fi
DEST="${DEST_DIR}/${APP_NAME}.app"

if pgrep -x "$APP_NAME" >/dev/null; then
  echo "Quitting the running ${APP_NAME}…"
  pkill -x "$APP_NAME" || true
  sleep 1
fi

rm -rf "$DEST"
ditto "$TMP/${APP_NAME}.app" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

echo "Installed to ${DEST}"
open "$DEST"

}

main "$@"
