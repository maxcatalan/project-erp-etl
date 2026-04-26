#!/bin/bash

# Path to the macOS app (name matches pubspec.yaml `name` field)
APP_NAME=$(grep '^name:' pubspec.yaml | awk '{print $2}')
APP_PATH="$(pwd)/build/macos/Build/Products/Release/${APP_NAME}.app"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "🚀 ERP - macOS App"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "📍 App Location:"
echo "   $APP_PATH"
echo ""
echo "📦 App Size:"
du -sh "$APP_PATH" | awk '{print "   " $1}'
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Ask user what to do
PS3="Choose an action: "
options=("Open App" "Show in Finder" "Copy Path to Clipboard" "Exit")
select opt in "${options[@]}"
do
    case $opt in
        "Open App")
            echo "🚀 Opening app..."
            open "$APP_PATH"
            break
            ;;
        "Show in Finder")
            echo "📂 Opening in Finder..."
            open "$(dirname "$APP_PATH")"
            break
            ;;
        "Copy Path to Clipboard")
            echo "$APP_PATH" | pbcopy
            echo "✅ Path copied to clipboard!"
            break
            ;;
        "Exit")
            echo "👋 Goodbye!"
            break
            ;;
        *) echo "❌ Invalid option $REPLY";;
    esac
done
