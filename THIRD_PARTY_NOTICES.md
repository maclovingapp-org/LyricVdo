# Third-party notices and provenance

Every dependency, font and model, with its source and licence. Checked on 2026-12-07.

## Shipped in the app

| Component | Version | Licence | Source | Changes |
|---|---|---|---|---|
| MaclovingKit | 1.0.0 | MIT | https://github.com/maclovingapp-org/macloving-kit | none |
| Sparkle | 2.10.0 | MIT-style, with bundled notices | github.com/sparkle-project/Sparkle | thinned to arm64 |

### Fonts (SIL Open Font License 1.1)

From github.com/google/fonts at commit `4662aa00aa3cbe69de11428b65ead922c2ab9683`, unmodified. Each licence text ships
beside its font as `OFL-<family>.txt`. Files are in `Packages/LyricVdoKit/Sources/LyricRender/Resources/Fonts`.

| Family | Files | Scripts used for |
|---|---|---|
| Baloo Da 2 | variable | Bangla, Latin |
| Hind Siliguri | Medium, Bold | Bangla, Latin |
| Tiro Bangla | Regular | Bangla, Latin |
| Galada | Regular | Bangla, Latin |
| Baloo 2 | variable | Devanagari, Latin |
| Tiro Devanagari Hindi | Regular | Devanagari, Latin |
| Kalam | Bold | Devanagari, Latin |
| Yatra One | Regular | Devanagari, Latin |
| Poppins | SemiBold | Devanagari, Latin |
| Montserrat | variable | Latin |
| Playfair Display | variable | Latin |
| Bebas Neue | Regular | Latin |

## Evaluated as references (no code copied)

| Project | Commit seen | Licence on GitHub | Decision |
|---|---|---|---|
| CuWilliams/lyric-video-generator | e177b3ebd8 | MIT | No-go as a base (Python, PyQt6, FFmpeg). Workflow reference. |
| m-bain/whisperX | 8d8e43bf36 | BSD-2-Clause | No-go in the app (Python, PyTorch, per-language aligners). |
| ggml-org/whisper.cpp | 1978877421 | MIT | Not used. macOS has its own on-device speech models. |
| UseSuno/UseSunoMVStudio | b7bec5171c | AGPL-3.0 | No-go: copyleft. Source not read or ported. |
| calico32/kary | c26ee9544c | GPL-3.0 | No-go: copyleft. Source not read or ported. |
| jianfch/stable-ts | e312072cc0 | MIT, repository archived | No-go: unmaintained, Python. |
| argmaxinc/argmax-oss-swift (WhisperKit) | 9f99b5cb6a | MIT | Not used, for the same reason. The first choice if a third-party model is ever needed. |

## Test files

`clicks-cbr.mp3` and `clicks-vbr.mp3` in the LyricMedia tests are generated tones, encoded with LAME. LAME itself is not
in the repository or the app.

## Models

The app ships no models and downloads none of its own. Auto Sync uses Apple's Speech framework (`SpeechTranscriber`).
macOS downloads, stores and updates those models under the macOS licence.

Licences checked on 2026-12-07 in case that changes. None of these is used:

| Model | Licence | Note |
|---|---|---|
| openai/whisper-large-v3-turbo, argmaxinc/whisperkit-coreml | MIT | Usable |
| AI4Bharat indicwav2vec (Bengali, Hindi), indic-conformer-600m | MIT | Download needs an account and accepted terms |
| MMS forced aligner | CC-BY-NC-4.0 | Not usable: no commercial use |
