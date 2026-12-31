# Turnaround

A practice player for musicians, for the Mac. Slow a solo down, loop the hard bars, change the key, and learn it by ear.

**[How the slow-down works](#how-the-slow-down-works)** · **[Install](#install-from-the-disk-image)** · **[Using it](#using-it)**

![Turnaround in full screen: the library, the speed dial at 50% and a loop in the waveform](docs/turnaround.jpg)

## What it does

- **Slow down to 10%** without changing the pitch. In full screen, at 40% and below, our own algorithm, SLOW HD, keeps the notes clear.
- **Loop a passage**, drag its edges, and zoom into the waveform.
- **Transpose** by up to 12 semitones in either direction.
- **Mark places** in a song with A, B, C…, and jump back to where you started.
- **Play video too.** The picture stays in step with the sound at any speed.
- **Remembers every song**: speed, loop, key and marks. When you open the app, you are back where you stopped.
- **Opens your own files**, or downloads from Spotify and YouTube links, including playlists and channels.

## How the slow-down works

Slowing music down means making sound that was never recorded: at 25%, three quarters of what you hear has to be filled in. The usual way is to cut the song into short overlapping pieces, called windows, and lay them out further apart. Held notes survive that. Attacks don't: a window that covers the end of one note and the start of the next stretches both together, and a sharp attack turns into a soft smear.

SLOW HD, the algorithm in Turnaround, starts from one idea: **a note that begins, a note that goes on and a note that ends need different treatment, even when they sound at the same moment.** So it takes the sound apart, treats each kind in its own way, and puts it back together.

Here is the same phrase, slowed down both ways. Bright lines are tones, vertical edges are attacks.

![Three spectrograms of one phrase. The textbook method at 25% blurs the attacks and the grace note. Turnaround at 25% keeps their edges as sharp as in the original.](docs/slow-4-result.png)

In this phrase, the four melody notes that have no grace note take 1.8 to 5.2 ms to build up. Slowed to 25%, they take 37 to 87 ms with the textbook method, and 1.8 to 5.2 ms with Turnaround.

### The structure

![Diagram in four steps: find the note starts, split by pitch, sort the partials into starting, going on, ending and noise, then put everything back together on one clock.](docs/slow-1-structure.png)

**1. Find the note starts.** The song is searched for moments when new energy appears. Many narrow slices of the pitch range each vote for the instant they rise fastest. That is how a grace note 20 to 40 ms before its main note gets a start of its own. Then the exact instant is pinned down by surprise: from the 30 ms before, Turnaround works out how the sound would go on if nothing new happened, and takes that away from what really follows. Tones that keep ringing cancel out. The first thing left over is the new note.

**2. Split by pitch.** Low notes need long windows to sound steady; high notes need short ones to sound quick. The song is therefore handled in three bands, and in each band the window length follows the music. Close to an attack, windows get shorter still.

| Band | Window length |
| --- | --- |
| Below 350 Hz | 93 to 370 ms |
| 350 to 2200 Hz | 93 to 190 ms |
| Above 2200 Hz | 46 to 93 ms |

**3. Sort the partials.** Every tone is made of partials: the note itself and its overtones. At each note start, Turnaround compares the partials just before with those just after, by frequency and by strength. A partial found on both sides that has not become louder is *going on*. One that is only there afterwards, or has become louder, is *starting*. One that is only there before is *ending*.

![Two drawings of partials around a note start. The ordinary method puts one window over old and new notes. Turnaround gives long windows to partials that go on, and separate short ones to those that end and start.](docs/slow-2-note-start.png)

The partials that go on are lifted out as a signal of their own and keep their long windows straight through the new note, so a held chord doesn't wobble each time the melody moves. What remains is cut cleanly at the note start.

**4. Put it back together on one clock.** An attack is only an attack at its real speed. So the first moments of each new note play at full speed, and then the note waits at half pace until the clock has caught up. The ending note slows down to make room. Held partials never leave the clock.

![Graph of song time against playback time at 25% speed. The new note runs at full speed for 49 ms, then at half pace, and is back on the clock after 0.35 seconds.](docs/slow-3-clock.png)

### Three details that matter

- **Breath and cymbals.** Slowed down like a tone, noise turns metallic and watery. Above 2200 Hz, Turnaround measures how much of each spot is tone and how much is noise, and replaces the noisy part with fresh noise of the same color and level, taken from the same note.
- **Stereo.** Left and right get exactly the same corrections, so every instrument stays in its place.
- **No waiting.** The sound is made while you listen, up to 4 seconds ahead. A loop of up to a minute and a half is made once and then repeated. If SLOW HD isn't ready yet, macOS's own slow-down fills in until it is.

### Where to find it in the code

| File in [`SlowHD`](SlowHD) | What it does |
| --- | --- |
| [`Onsets.swift`](SlowHD/Onsets.swift) | Finds the note starts |
| [`Analysis.swift`](SlowHD/Analysis.swift) | The three bands, window lengths, tone or noise |
| [`Layer.swift`](SlowHD/Layer.swift) | Sorts the partials, runs the clock, makes the sound |
| [`Pitch.swift`](SlowHD/Pitch.swift) | Transposes |
| [`Song.swift`](SlowHD/Song.swift) | Reads and measures the song, 8 seconds at a time |
| [`Stream.swift`](SlowHD/Stream.swift) | Works ahead of playback, limits peaks, repeats loops |
| [`DSP.swift`](SlowHD/DSP.swift) | The Fourier transform underneath |

### What it can't do

It works from the finished recording, not from separate instruments. A soft or slow attack under a loud chord can be missed, and is then slowed like a held note.

<sub>About the comparison: the phrase was synthesized for this page, and one phrase is not a listening test. "Textbook" is a plain phase vocoder with one window of 93 ms and every frequency handled on its own; it is not the method macOS uses. Build-up is the time from 10% to 90% of an attack's peak, measured on the rapid changes in the sound.</sub>

## Install from the disk image

The short way. You need a Mac with Apple silicon (M1 or later) and macOS 14 or later, nothing else.

1. Download the `.dmg` from the [latest release](https://github.com/lovejzzz/Turnaround/releases/latest).
2. Open it and drag **Turnaround** to **Applications**.
3. Open Turnaround. The first time, macOS asks whether you want to open an app from the internet: press **Open**. Apple has checked the disk image and the app for malicious software.

From then on, Turnaround looks for a new version each time it opens, and shows a small lamp at the wave in the title bar when there is one. It asks GitHub for the number of the newest version and sends nothing about you. You can switch this off in **Settings**. **Turnaround → Check for Updates…** looks at once.

The rest of this chapter is for building it yourself.

## Before you install

You need:

- a Mac with Apple silicon (M1 or later)
- macOS 14 or later. Turnaround was built and tested on macOS 27; earlier versions should work but have not been tried
- about 1 GB of free disk space
- an internet connection while installing

Turnaround is built on your own Mac from the source in this repository. The script does the work; it takes a few minutes.

## Build and install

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

In the app, press **Check for Updates…** in the Turnaround menu, or in the window behind the wave in the title bar. It puts the newest disk image in place, also of a copy you built yourself.

To build the new version instead, in the `Turnaround` folder you cloned:

```bash
git pull && ./install.sh
```

Your music and practice records are kept.

## Using it

1. Drop an audio or video file on the window, or paste a link and press **Download**. The link field shows how far the download is; when it is done, click the field to enter the next link. The folder that appears beside it shows the song in Finder. To save downloads somewhere else, click the wave at the top of the window, then **Settings** (or press **⌘,**). If the folder you choose has other things in it, Turnaround makes its own `Turnaround Library` folder inside. Songs you already have stay where they are, and stay in the library. With **Audio Only** you choose the format: Original keeps the sound exactly as YouTube has it, the others are made from it.
2. Press the space bar to play.
3. Go to full screen (⌃⌘F). That is where you practice: the speed dial, transpose, loop and the large waveform are there.
4. Slow down with the speed panel: turn its knob, press its keys, or drag its number. A double-click on the knob goes back to 100%. Press **L** to loop from where you are. With a loop, the space bar always starts at its beginning, unless you put the playhead somewhere else. Volume and transpose have panels of their own that work in the same way; hold Shift while you drag for small steps. In full screen, click any of the four screws of a panel to choose another one: the library makes room for all twelve, and for a blank plate that covers the place and leaves its value as it is. **Use for All** changes the three together. The knob at the top right of the window changes the style of everything at once.
5. Press **Mark**, beside the zoom, to mark the place you hear. Click a mark to go there and write on it, drag it to move it, double-click it to delete it. The tags stand above the waveform.
6. To cut off the beginning or the end, right-click a song in the library and choose **Trim…**. Drag the two yellow edges and press **Done**. **In Turnaround Only** leaves the file as it is, and you can change the trim at any time. **Save as New File** puts a second song, “… (Edit)”, beside it. **Overwrite the File** makes the file itself shorter and puts the original in the Trash. Loops and marks move along.
7. In full screen every song in the library has a pair of scissors. Click them to edit the song: here you can also cut inside it. Point at the head of the playhead: it turns into a blade. Click, or press **S**, to cut there. Or press **B**: the mouse becomes a blade and cuts wherever you click, until you press **B** or **Esc** again. The waste basket under the chosen piece (**Delete**) takes it out. What is cut away turns grey, stays in its place and is silent while you edit; the finished song goes on without it. If you want to keep the gaps as silence, untick **Close gaps** when you press **Done**. Click a grey part and press **Delete** to take it away too: what is left closes up. Drag a **[** or **]** to change where a piece begins or ends. Hold **T** and drag a piece to move it along the song. The keys stand where the loop is otherwise. The arrow, or **⌘Z**, undoes; **Reset** brings the whole song back; **Esc** cancels. Marks work here as everywhere else, and they are the same ones: a mark you make while editing stays, also when you cancel. **Done** gives the same choices as for a trim. If you go to another song without pressing Done, the edit is kept in Turnaround only. When a song with cuts inside is written to a file, MP3, AAC, Opus and OGG sound and the picture of a video are encoded once more; FLAC, ALAC, WAV and AIFF lose nothing. A WebM video can be saved as a new file (MKV), but not changed itself.

| Key | What it does |
| --- | --- |
| Space | Play or pause |
| ← → | Move 1 second (with ⇧, 0.1 second) |
| L | Loop on or off (in full screen) |
| , . | Slower or faster by 5% (with ⇧, 1%), in full screen |
| B | Mark this place; while editing in full screen, turn the mouse into a blade |
| M | Mark this place, also while editing |
| R | Play again from where you started |
| + − | Zoom the waveform (then swipe with two fingers to move along) |
| ⌘O | Open an audio or video file |
| ⌘F | Search the library |
| ⌃⌘F | Full screen |

The keys beside the songs are your playlists. **All Songs** holds everything, with the latest downloads on top, and the first star you give makes **Favorites**. Press **+** for a playlist of your own and drag songs onto its key. When you download a Spotify playlist or videos of a YouTube channel, a playlist with that name is made for them. Drag the keys to change their order, click a name to change it, and right-click a key to rename or delete it: the songs stay in the library. With **Autoplay** on, the next song in the list follows when one is over; click the key beside the search field to turn it off.

To remove or delete a song, click the waste basket beside it in full screen, or right-click it in the small window. **Remove from Library** only takes it off the list: the file stays in its folder. If the song is in the player, it leaves the player too; a song that is playing stays until you pause it or it ends. To bring it back, open the file and press **Add to the Library**, or download it again. Deleting asks first, then moves the file to the Trash.

You can also drag the record to scratch, or, in full screen, click it to change it. The banner turns into the place where you choose, with twelve media, each in three looks: LP, 45, 78, tape reel, cassette, MiniDisc, CD, music box, 8-track, game cartridge, floppy disk and jukebox. Needles and tape stand where the song is, and a jukebox changes its record when the song changes. What you choose is on the player at once. Click anywhere beside it, or press Return, to keep it; press Esc to go back to what was there. Each look of the app comes with a medium of its own. The knob at the top right changes the look of the whole app, and the wave in the middle of the title bar shows the version and what's new.

## Where things are kept

| What | Where |
| --- | --- |
| Your music | `~/Turnaround Library`, or the folder you chose in **Settings** |
| Download tools | `~/Library/Application Support/Turnaround` |
| Cover pictures | `~/Library/Caches/local.tianxing.spotdlmac` |

## If something goes wrong

**The installer says something is missing.** It names the tool and the command that installs it. Run that command, then `./install.sh` again.

**`xcrun: error` or `swiftc` not found.** The Command Line Tools are missing or damaged. Run `xcode-select --install`, or `sudo xcode-select --reset` if they are already installed.

**YouTube downloads stop working.** YouTube changes often, and yt-dlp follows with updates. Turnaround looks for a new yt-dlp once a day when you download something, and whenever you press **Check for Updates…**. Do that, then try again.

**A Spotify song is not found.** Turnaround looks for the same song on YouTube Music, because Spotify itself doesn't allow downloads. Some songs aren't there.

## Uninstall

Move Turnaround from Applications to the Trash. To remove the download tools and the saved covers as well:

```bash
rm -r ~/"Library/Application Support/Turnaround" ~/Library/Caches/local.tianxing.spotdlmac
```

Your music stays in its folder (`~/Turnaround Library`, unless you chose another) until you delete it yourself.

## Please note

Download only music and videos that you have the right to download, and follow the terms of the service they come from. Turnaround is not connected with Spotify or YouTube.

## Built with

Swift, SwiftUI and AVFoundation, with [FFmpeg](https://ffmpeg.org), [spotDL](https://github.com/spotDL/spotify-downloader) and [yt-dlp](https://github.com/yt-dlp/yt-dlp).

Made by Tian Xing.
