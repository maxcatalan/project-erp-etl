#!/bin/bash
# Quick script to open the built macOS app location

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$SCRIPT_DIR/build/macos/Build/Products/Release"

if [[ ! -d "$APP_DIR" ]]; then
  echo "❌ Build output not found: $APP_DIR"
  exit 1
fi

APP_PATH="$(find "$APP_DIR" -maxdepth 1 -name '*.app' | head -n 1)"

echo "Opening build output in Finder..."
open "$APP_DIR"

echo ""
echo "✅ Finder opened!"
echo ""
if [[ -n "$APP_PATH" ]]; then
  echo "Detected app bundle:"
  echo "  $APP_PATH"
else
  echo "No .app bundle found yet inside:"
  echo "  $APP_DIR"
fi
