#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="WindowSwitcher"
BUILD_DIR="$ROOT_DIR/.build/release"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
INSTALL_DIR="/Applications/HOMEDEV"
INSTALL_BUNDLE="$INSTALL_DIR/$APP_NAME.app"
ICON_PATH="$ROOT_DIR/Resources/brand/AppIcon.icns"

if [[ $# -eq 1 && "$1" == --install ]]; then
    if [[ ! -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
        echo "Build the signed app with its icon before installing: $APP_BUNDLE" >&2
        exit 1
    fi
    codesign --verify --deep --strict "$APP_BUNDLE"

    if /usr/bin/pgrep -x "$APP_NAME" >/dev/null; then
        echo "Quit the running $APP_NAME before installing." >&2
        exit 1
    fi
    if [[ -e "$INSTALL_BUNDLE" || -L "$INSTALL_BUNDLE" ]]; then
        echo "An app already exists at $INSTALL_BUNDLE. Preserve the current bundle before replacing it." >&2
        exit 1
    fi

    mkdir "$INSTALL_BUNDLE"
    if ! /usr/bin/ditto "$APP_BUNDLE" "$INSTALL_BUNDLE" || ! codesign --verify --deep --strict "$INSTALL_BUNDLE"; then
        echo "Installation failed. Inspect the incomplete copy at $INSTALL_BUNDLE before retrying." >&2
        exit 1
    fi
    echo "Installed: $INSTALL_BUNDLE"
    exit 0
fi

if [[ $# -ne 0 ]]; then
    echo "Usage: $ROOT_DIR/build.sh [--install]" >&2
    exit 2
fi

if [[ ! -f "$ICON_PATH" ]]; then
    echo "Error: app icon not found at $ICON_PATH" >&2
    exit 1
fi

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release --arch arm64

BIN_PATH="$BUILD_DIR/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICON_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

SIGN_IDENTITY="${CODESIGN_IDENTITY:-MasterJanitor Local Code Signing}"
if security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"$SIGN_IDENTITY\""; then
    echo "Signing with stable local certificate ($SIGN_IDENTITY)..."
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
else
    echo "Signing ad-hoc (certificate '$SIGN_IDENTITY' not found)..."
    codesign --force --deep --sign - "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Done: $APP_BUNDLE"
