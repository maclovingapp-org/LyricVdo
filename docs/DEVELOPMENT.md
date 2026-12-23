# Working on LyricVdo

## What it does

- **Import** a song and pictures. Originals are never changed.
- **Lyrics** pasted as text or imported from SRT, LRC or VTT, kept exactly as written.
- **Sync** by tapping along, by dragging in the timeline, or by asking the Mac to suggest times (Auto Sync).
- **Style** with four looks: karaoke fill, one line with a soft fade, scrolling lines and word by word.
- **Export** H.264 in 1080p or 4K at 24 to 60 frames a second, or ProRes. Each file is reopened and checked before
  the app calls it finished.

Projects are `NSDocument` packages that can carry their media with them. Songs and lyrics are not uploaded. Auto Sync uses the
speech models built into macOS, which macOS downloads the first time a language is used.

## Build

Needs Xcode 27, XcodeGen, an Apple silicon Mac.

    script/build_and_run.sh

Tests:

    script/test.sh

Third-party licences are in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
