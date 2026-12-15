#!/bin/bash
# Compila, reemplaza la copia de /Applications y abre la app.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
pkill -x DockToggle && sleep 1 || true
rm -rf /Applications/DockToggle.app
cp -R build/DockToggle.app /Applications/
# La firma cambió: el permiso anterior ya no sirve.
tccutil reset Accessibility com.codewithsebas.docktoggle || true
open /Applications/DockToggle.app
