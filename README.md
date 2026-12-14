<div align="center">

<img src="assets/logo.svg" width="160" alt="Foldereel logo: a folder with a film reel on it">

# Foldereel

**Autoplay, shuffle and Up Next for QuickTime Player on macOS.**

Open one video. Foldereel plays the rest of the folder.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-3A2A55)
![Swift](https://img.shields.io/badge/Swift-AppKit-FFA632)
![License: MIT](https://img.shields.io/badge/license-MIT-3A2A55)

<img src="assets/controls.png" width="420" alt="Controls shown on the video: previous, Autoplay On, next, and the Up Next list">

</div>

QuickTime Player is a lovely way to watch a video and an annoying way to watch ten. When one ends, it just stops. Foldereel is a small menu bar app that opens the next one for you and puts the missing controls right on the video.

It doesn't modify or replace QuickTime Player. You keep the player you know.

## Features

- **Autoplay.** When a video ends, the next one in the folder starts, in the same order as Finder's sort by name (2 comes before 10).
- **Controls on the video.** Move the mouse over it for previous, next, autoplay and the Up Next list. They hide when the mouse rests.
- **Up Next.** See what's coming and click any video in the folder to play it.
- **Shuffle.** Every video plays once before any repeats, and Previous retraces your steps.
- **Loop and repeat.** Start the folder over at the end, or replay a single video.
- **Picks up where the last video was.** Same place on screen, same width, volume and playback speed. Full screen stays full screen.
- **Stays out of your way.** If you're working in another app when a video changes, you stay in that app.

## Install

You need macOS 14 or later and Apple's Command Line Tools:

```sh
xcode-select --install
```

Then build it from the project folder:

```sh
./build.sh
open ~/Applications/Foldereel.app
```

The build script compiles the app and puts it in `~/Applications`. There is no prebuilt download yet.

### First launch

1. Look for the ⏭ icon in the menu bar. Foldereel has no Dock icon.
2. Open a video in QuickTime Player.
3. macOS asks whether Foldereel may control QuickTime Player. Click **Allow**.
4. macOS may also ask for access to the folder your videos are in. Foldereel needs it to find the next one.

Foldereel adds itself to your login items on first launch. You can turn that off under **Open at Login** in its menu.

## Using it

| To do this | Use |
|---|---|
| Turn autoplay on or off | The middle button on the video, or the ⏭ menu |
| Go to the previous or next video | The arrows on the video, or the ⏭ menu |
| Shuffle, loop the folder, repeat a video | The list button on the video, or the ⏭ menu |
| Jump to any video in the folder | **Up Next** or **All Videos** in either list |

Pausing a video never skips it. Next and Previous work even when autoplay is off.

## Privacy

Foldereel has no analytics, no accounts and no network code. It reads the names of the files in the folder you're watching from, and talks only to QuickTime Player on your Mac.

## How it works

QuickTime Player can be controlled with AppleScript, and Foldereel builds on that:

- **Spotting the end.** Twice a second it asks QuickTime Player for the state of every open video. One that was playing and has now stopped at its very end has finished. One that stopped anywhere else was paused, and is left alone.
- **Changing videos.** QuickTime Player can't load a new file into an open window. Foldereel opens the next video, moves its window exactly over the old one, starts it, and only then closes the old one.
- **Controls on the video.** Other apps can't add buttons to QuickTime Player, so the controls are a small floating panel that Foldereel places on the video window. It hides while you drag the window.
- **Keeping your focus.** Going full screen always brings QuickTime Player to the front. If you were working elsewhere, Foldereel hands the focus straight back.

| File | Contents |
|---|---|
| [`main.swift`](main.swift) | Menu bar app, controls on the video, communication with QuickTime Player |
| [`Playlist.swift`](Playlist.swift) | Play order: sorting, shuffle, loop |
| [`build.sh`](build.sh) | Builds, signs and installs the app |

There are no dependencies and no Xcode project.

## Good to know

- It plays what QuickTime Player can open: MP4, MOV, M4V, 3GP and MPEG. MKV is not supported.
- You may see a brief flicker between videos, because each one gets its own window.
- Full screen on the same display you're working on may slide into view and back when the video changes.
- The app is signed only for the Mac that builds it. macOS may ask for permissions again after you rebuild.

## Troubleshooting

**The next video doesn't start.** Open **System Settings > Privacy & Security > Automation** and check that Foldereel may control QuickTime Player. Then check **Files & Folders** in the same place. Foldereel shows the last problem it ran into in its menu.

**The controls don't appear.** Move the mouse over the video itself. They stay hidden while another window covers the video at that spot.

## License

[MIT](LICENSE) © 2026 Ervin Močić

Foldereel is an independent project and is not affiliated with Apple. QuickTime, Finder and macOS are trademarks of Apple Inc.
