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

# Check which version to build
if [ "$1" = "refactored" ]; then
    echo "📦 Building refactored modular version..."
    # Note: The refactored modules contain JavaScript code generators, not executable Swift
    # They need to be integrated into a main Swift file first
    echo "⚠️  Refactored modules need integration - building original version instead"
    SWIFT_FILES="OllamaChat.swift"
elif [ "$1" = "final" ]; then
    echo "📦 Building final integrated version..."
    SWIFT_FILES="OllamaChat-final.swift"
else
    echo "📦 Building original version (with MCP parameter fixes)..."
    SWIFT_FILES="OllamaChat.swift"
fi

echo "🔧 Compiling: $SWIFT_FILES with modules"
if swiftc -framework Cocoa -framework WebKit -o "$MACOS_DIR/OllamaChat" $SWIFT_FILES Models.swift MCP-connector.swift Utilities.swift ViewControllers.swift system-prompt.swift; then
    echo "✅ Build successful!"
    echo "🚀 You can now run: open $APP_DIR"
    echo ""
    echo "📋 Available versions:"
    echo "   • Original: OllamaChat.swift (working with MCP parameter fixes)"
    echo "   • Final: OllamaChat-final.swift (if available)"
    echo "   • Refactored modules: Need integration into main file"
else
    echo "❌ Build failed!"
    exit 1
fi
