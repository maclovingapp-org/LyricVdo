<p align="center">
  <a href="https://macloving.app/apps/lyricvdo"><img src="docs/icon.png" width="128" height="128" alt="LyricVdo app icon"></a>
</p>

<h1 align="center">LyricVdo for Mac</h1>

<p align="center"><strong>Turn a song, its words and a few pictures into a lyric video.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/lyricvdo"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/lyricvdo">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

Make lyric videos in Bangla, Hindi and English, even mixed in one line. Tap along to time the words, choose a look and export in HD or 4K.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Add a song and pictures, paste the lyrics, and time them by pressing Space as each line or word starts. Fine-tune the timing in the timeline or with the keyboard.

Lyrics stay exactly as you typed them. Bangla and Hindi keep their proper letter shapes, also while the words fill with color.

Auto Sync can suggest the times for you with the speech recognition built into macOS. It marks the lines it is unsure about, and nothing changes until you accept. Auto Sync works best with clear, speech-like vocals. It may not find the words in some songs, and tapping along always works.

Use it to:

- Make a lyric video without a general video editor
- Time every line or every word
- Export for wide, tall or square screens

## Features

- **Tap to sync:** Press Space as each line or word starts. Take back a tap without starting over.
- **Auto Sync:** Your Mac listens to the song and suggests times for the lyrics you typed.
- **Four ways to show the words:** Karaoke fill, one line with a soft fade, scrolling lines, or word by word.
- **Fonts included:** 12 font families for Bangla, Hindi and English, or use the fonts on your Mac.
- **Lyrics files:** Import and export SRT, LRC, VTT and plain text.
- **HD and 4K export:** H.264 at 24 to 60 frames a second, or ProRes. LyricVdo checks each file before it says it's done.

## Install

1. [Download LyricVdo](https://macloving.app/download/lyricvdo) from macloving.app.
2. Open the disk image and drag LyricVdo to Applications.
3. Open it. LyricVdo checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- Auto Sync languages depend on your version of macOS. macOS may download a speech model the first time you use one.

## Privacy

- **Network:** Checks macloving.app for updates. macOS downloads Apple's speech models if you use Auto Sync.
- **Your data:** Songs, lyrics, pictures and projects stay on your Mac. Your original files are never changed.
- **AI:** Auto Sync uses Apple's speech recognition on your Mac. The song is not uploaded.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Can it write the lyrics for me?

It can draft them from the song, but expect mistakes. Drafts from Bengali and Hindi songs come out in Latin letters, so you would need to rewrite them in their own script. Lyrics you type or paste keep their script.

### How accurate is Auto Sync?

It depends on the song. Loud music can hide the words, and singing is harder to follow than speech. Check the suggested times, or tap along instead.

### Which files can I use?

Songs in WAV, MP3, M4A, AIFF or FLAC, common picture formats such as PNG and JPEG, and lyrics in SRT, LRC, VTT or plain text.

### Does it work on Intel Macs?

No. It needs Apple silicon and macOS 26 or later.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/LyricVdo.git
cd LyricVdo
open LyricVdo.xcodeproj
```

Pick the **LyricVdo** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/LyricVdo/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [Diet Image](https://github.com/maclovingapp-org/DietImage): Make images smaller without making them worse.
- [Metadata Kit](https://github.com/maclovingapp-org/MetadataKit): Fix the dates on your photos and videos, in batches.
- [Pixelift AI](https://macloving.app/apps/pixeliftai): Makes photos and videos larger and sharper with AI models that run on your Mac's GPU.
- [ReelPull](https://macloving.app/apps/reelpull): Paste a link, pull the video home.

See [all apps](https://macloving.app/apps).

## License

LyricVdo is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and LyricVdo names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
