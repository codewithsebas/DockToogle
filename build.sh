#!/bin/bash
# Compila y firma build/DockToggle.app
# Con un certificado propio: SIGN_IDENTITY="Apple Development: …" ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP=build/DockToggle.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$APP/Contents/MacOS/DockToggle"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Listo: $APP"
