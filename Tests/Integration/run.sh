#!/bin/bash
# Pruebas de integración con ventanas reales: abre una app de prueba de dos ventanas y ejecuta sobre ella
# la misma lógica que DockToggle usa con el Dock. Verás ventanas abrirse y minimizarse durante ~1 minuto.
# Requiere que la app desde la que lo ejecutas (Terminal, por ejemplo) tenga el permiso de Accesibilidad.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT=$(mktemp -d)
# Como paquete .app con identificador propio, igual que una app real (DockToggle guarda datos por identificador).
APP="$OUT/TwoWindowApp.app"
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.codewithsebas.docktoggle.testapp</string>
<key>CFBundleExecutable</key><string>TwoWindowApp</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
swiftc -O Tests/Integration/TwoWindowApp.swift -o "$APP/Contents/MacOS/TwoWindowApp"
SOURCES=$(ls Sources/*.swift | grep -vE '/(main|AppDelegate|StatusWindow|LoginItem)\.swift$')
swiftc -O $SOURCES Tests/Integration/main.swift -o "$OUT/integration-tests"
"$OUT/integration-tests" "$APP/Contents/MacOS/TwoWindowApp"
