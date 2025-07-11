#!/bin/bash
echo "🚀 Starting debug cycle..."

# Build the app
./build_app.sh

# Check if build was successful
if [ $? -ne 0 ]; then
    echo "❌ Build failed. Aborting."
    exit 1
fi

# Run the app
open ./build/OllamaChat.app

# Tail the log file
echo "👀 App is running. Check for log files in your home directory."