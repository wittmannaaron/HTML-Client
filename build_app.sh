#!/bin/bash

# Ollama Chat App Builder
# Dieses Script erstellt eine native macOS App aus dem Swift-Code

set -e

echo "🦙 Building Ollama Chat App..."

# Variablen
APP_NAME="OllamaChat"
BUILD_DIR="./build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

# Aufräumen und Verzeichnisse erstellen
echo "📁 Creating app bundle structure..."
rm -rf "$BUILD_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Info.plist erstellen
echo "📝 Creating Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" << 'PLIST_EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>OllamaChat</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.ollamachat</string>
    <key>CFBundleName</key>
    <string>Ollama Chat</string>
    <key>CFBundleDisplayName</key>
    <string>Ollama Chat</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>10.15</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSUIElement</key>
    <false/>
</dict>
</plist>
PLIST_EOF

# Swift-Code kompilieren
echo "🔨 Compiling Swift code..."
if swiftc -framework Cocoa -framework WebKit -o "$MACOS_DIR/OllamaChat" OllamaChat.swift; then
    echo "✅ Build successful!"
    echo "🚀 You can now run: open $APP_DIR"
else
    echo "❌ Build failed!"
    exit 1
fi
