#!/bin/bash
# Pruebas unitarias de la lógica pura (no necesitan permisos).
# Las de integración, con ventanas reales: Tests/Integration/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
swiftc -O Sources/DockGeometry.swift Sources/ClickDecision.swift Sources/WindowFingerprint.swift Sources/WindowServer.swift \
    Tests/Unit/main.swift -o "$OUT/unit-tests"
"$OUT/unit-tests"
