# QuickTime Autoplay

A small macOS menu bar app that makes QuickTime Player play the next video in the folder.

QuickTime Player itself is not modified. The app watches it through AppleScript and opens the next file when a video ends.

## Features

- Autoplay the next video in the folder, in the same order as Finder's sort by name
- Previous and next buttons shown on the video, and in the menu bar
- Shuffle, loop folder, repeat video
- Up Next list, with every video in the folder
- Keeps window position, volume, playback speed and full screen
- Gives the focus back if you are working in another app
- Opens at login (can be turned off in the menu)

## Install

Requires macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh
```

This builds the app into `~/Applications`. Open it from there. macOS asks for permission to control QuickTime Player, and to read the folders your videos are in.

The app adds itself to your login items the first time it runs.

## Limits

- Only formats QuickTime Player can open (MP4, MOV, M4V and similar, not MKV).
- QuickTime can't load a new file into an open window, so each video gets a new window in the same place.
- The build is signed locally and not notarized, so it is meant to be built on the Mac that runs it.

## Code

- `main.swift`: menu bar app, on-video controls, communication with QuickTime
- `Playlist.swift`: play order (sorting, shuffle, loop)

Not affiliated with Apple. QuickTime is a trademark of Apple Inc.
