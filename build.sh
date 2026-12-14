#!/bin/zsh
# Builds Foldereel and installs it in ~/Applications.
set -e
cd "${0:A:h}"
APP="$HOME/Applications/Foldereel.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -swift-version 5 main.swift Playlist.swift -o "$APP/Contents/MacOS/Foldereel"
codesign --force --sign - "$APP"
echo "Installed: $APP"
