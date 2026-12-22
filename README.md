# Turnaround

A practice player for musicians, for the Mac. Slow a solo down, loop the hard bars, change the key, and learn it by ear.

![Turnaround in full screen: the library, the speed dial at 50 % and a loop in the waveform](docs/turnaround.jpg)

## What it does

- **Slow down to 10 %** without changing the pitch. At 40 % and below, SLOW HD keeps the notes clear.
- **Loop a passage**, drag its edges, and zoom into the waveform.
- **Transpose** by up to 12 semitones in either direction.
- **Mark places** in a song and jump back to where you started.
- **Play video too.** The picture stays in step with the sound at any speed.
- **Remembers every song**: position, speed, loop, key and marks.
- **Opens your own files**, or downloads from Spotify and YouTube links, including playlists and channels.

## Before you install

You need:

- a Mac with Apple silicon (M1 or later)
- macOS 14 or later
- about 1 GB of free disk space
- an internet connection while installing

Turnaround is built on your own Mac from the source in this repository. The script does the work; it takes a few minutes.

## Install

Open **Terminal** (in Applications → Utilities) and run these steps one at a time.

**1. Apple's Command Line Tools.** If they are already installed, the command says so and you can go on.

```bash
xcode-select --install
```

**2. Homebrew.** If you don't have it, follow the one-line instruction at [brew.sh](https://brew.sh). At the end, Homebrew prints two or three commands under "Next steps". Run those too.

**3. The tools Turnaround uses** for reading audio and for downloads:

```bash
brew install ffmpeg uv deno
```

**4. Get Turnaround:**

```bash
git clone --depth 1 https://github.com/lovejzzz/Turnaround.git
```

**5. Build and install it:**

```bash
cd Turnaround && ./install.sh
```

When it says **Done**, open **Turnaround** from your Applications folder.

If you can't write to `/Applications`, for example on a work computer, install it in your own folder instead:

```bash
./install.sh ~/Applications
```

## Update

In the `Turnaround` folder you cloned:

```bash
git pull && ./install.sh
```

Your music and practice records are kept.

## Using it

1. Drop an audio or video file on the window, or paste a link and press **Download**.
2. Press the space bar to play.
3. Go to full screen (⌃⌘F). That is where you practice: the speed dial, transpose, loop and the large waveform are there.
4. Turn the dial to slow down, and press **L** to loop from where you are.

| Key | What it does |
| --- | --- |
| Space | Play or pause |
| ← → | Move 1 second (with ⇧, 0.1 second) |
| L | Loop on or off (in full screen) |
| B | Mark this place |
| R | Play again from where you started |
| + − | Zoom the waveform |
| ⌘F | Search the library |
| ⌃⌘F | Full screen |

You can also drag the record to scratch. The knob at the top right changes the look of the whole app, and the wave in the middle of the title bar shows the version and what's new.

## Where things are kept

| What | Where |
| --- | --- |
| Your music | `~/Turnaround Library` |
| Download tools | `~/Library/Application Support/Turnaround` |
| Cover pictures | `~/Library/Caches/local.tianxing.spotdlmac` |

## If something goes wrong

**The installer says something is missing.** It names the tool and the command that installs it. Run that command, then `./install.sh` again.

**`xcrun: error` or `swiftc` not found.** The Command Line Tools are missing or damaged. Run `xcode-select --install`, or `sudo xcode-select --reset` if they are already installed.

**YouTube downloads stop working.** YouTube changes often, and yt-dlp follows with updates. Get the newest one:

```bash
uv pip install --upgrade yt-dlp --python ~/"Library/Application Support/Turnaround/runtime/bin/python"
```

Running `./install.sh` again puts back the version Turnaround was tested with.

**A Spotify song is not found.** Turnaround looks for the same song on YouTube Music, because Spotify itself doesn't allow downloads. Some songs aren't there.

## Uninstall

Move Turnaround from Applications to the Trash. To remove the download tools and the saved covers as well:

```bash
rm -r ~/"Library/Application Support/Turnaround" ~/Library/Caches/local.tianxing.spotdlmac
```

Your music stays in `~/Turnaround Library` until you delete it yourself.

## Please note

Download only music and videos that you have the right to download, and follow the terms of the service they come from. Turnaround is not connected with Spotify or YouTube.

## Built with

Swift, SwiftUI and AVFoundation, with [FFmpeg](https://ffmpeg.org), [spotDL](https://github.com/spotDL/spotify-downloader) and [yt-dlp](https://github.com/yt-dlp/yt-dlp).

Made by Tian Xing.
