#!/bin/zsh
# Builds QuickTime Autoplay and installs it in ~/Applications.
set -e
cd "${0:A:h}"
APP="$HOME/Applications/QuickTime Autoplay.app"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -swift-version 5 main.swift Playlist.swift -o "$APP/Contents/MacOS/QuickTimeAutoplay"
codesign --force --sign - "$APP"
echo "Installed: $APP"
