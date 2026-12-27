# amplayer

[![CI](https://github.com/chen3feng/amplayer/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/chen3feng/amplayer/actions/workflows/ci.yml)

A Winamp-inspired music player, **remastered** in Flutter for **macOS, Windows, Linux and Android**, to reminisce about my youth.

The classic three-window layout (Main Player, Equalizer, Playlist Editor) is rebuilt
with crisp vector graphics and anti-aliased typography. The default **Original**
theme recalls the classic Winamp look — indigo panels, hard-edged beveled steel
buttons, a green LCD and gold faders — with switchable **Bento** (dark graphite,
silver buttons, blue accents) and **Modern** (silver panels, blue LCD, orange
accents and rounded controls) themes in the main menu. Bundled JSON skins
(`assets/skins/*.json`) and classic `.wsz` skins (`pledit.txt` / `viscolor.txt`)
can recolour the vector UI too.

## Download

**[Download the latest release](https://github.com/chen3feng/amplayer/releases/latest)**

Each release ships packages for every platform:

| Platform | Package |
| --- | --- |
| Android | `amplayer-v<version>-android.apk` |
| macOS | `amplayer-v<version>-macos.zip` |
| Linux (x64) | `amplayer-v<version>-linux-x64.tar.gz` |
| Windows (x64) | `amplayer-v<version>-windows-x64.zip` |

## Screenshots

<p align="center">
  <img src="docs/screenshots/desktop.png" alt="amplayer desktop" width="420" />
</p>

## Features

- **Three switchable themes** — **Original** (default): indigo panels with
  hard-edged classic Winamp bevels, steel buttons, green seven-segment LCD, gold
  faders/knobs and blue playlist selection; **Bento**: dark graphite panels,
  silver buttons, white display and blue accents; **Modern**: silver panels,
  blue LCD, orange accents and rounded modern controls. Each theme pairs a
  palette with its own surface style. The corner logo is a miniature of the
  app icon: a gold badge holding a dark vinyl record with a gold play triangle.
  Pick a theme from the main menu (W → Theme) or cycle with `Alt+S`;
  the choice is persisted. **JSON skins** in `assets/skins/*.json` (palettes or
  token overrides on a built-in base) load alongside the built-ins, and
  **W → Open skin (.wsz)...** reads `pledit.txt` + `viscolor.txt` from a classic
  `.wsz` archive to recolour the playlist and visualizer (no bitmap skinning;
  see [docs/skins.md](docs/skins.md)). The main window title bar is branded
  **AMPLAYER**.
- **Main Player**
  - Seven-segment elapsed-time display
  - Track title with duration and real bitrate / mono-stereo / sample-rate line
  - **Real-time FFT spectrum analyzer** fed by the audio mixer (simulated fallback
    when no engine is attached, e.g. in tests)
  - Seek bar (tap or drag), transport controls (prev / play / pause / stop / next)
  - **Volume slider + mute button** (persisted)
  - **Balance slider (L / R)** (persisted; double-click to center)
  - Eject button opens the native file picker and plays the first new track
  - Shuffle, repeat (off → all → one), gapless playback and crossfade
    (2–5 s, chosen from the main menu) toggles — persisted
  - EQ / ML / PL panel buttons, main menu, About dialog
  - **Keyboard shortcuts** (Winamp-style transport, seek, volume, playlist and
    panel keys — see [Keyboard shortcuts](#keyboard-shortcuts))
- **Real audio engine** — [SoLoud](https://pub.dev/packages/flutter_soloud) plays
  WAV, MP3, FLAC, OGG and more on macOS, Windows, Linux and Android.
- **Supported formats**
  - SoLoud-native: MP3, WAV, FLAC, OGG Vorbis/Opus.
  - Pure-Dart AIFF/AIFC decoder (works on every platform): big-endian PCM
    8/16/24/32-bit, AIFC `sowt` little-endian PCM, `fl32`/`fl64` float and
    G.711 µ-law/A-law, converted to 16-bit WAV before playback.
  - Platform decoder (`audio_decoder`): M4A/M4B/AAC/ALAC, WMA and MPEG Layer I/II
    (`.mp1`/`.mp2`). MP1/MP2 support depends on the platform's MPEG audio
    decoder (verified on macOS/iOS through AVFoundation/AudioToolbox; Linux
    GStreamer and Windows Media Foundation generally provide MPEG audio
    decoders; Android depends on the device's MediaExtractor/MediaCodec
    implementation). If a platform cannot decode a file, playback reports the
    error instead of crashing.
- **Equalizer**
  - ON / AUTO toggles, response graph reflecting the current curve
  - **Real 10-band parametric EQ** applied to the audio output (SoLoud global
    filter chain), with preamp gain and auto-preamp
  - PREAMP fader + 10 bands (60 Hz – 16 kHz)
  - 13 presets (Flat, Rock, Pop, Jazz, Classical, Dance, Bass Boost, …)
- **Playlist Editor**
  - Track list with durations, current-track highlight, scrollbar
  - **Real metadata parsing** (title, artist, album, genre, year, duration,
    bitrate, sample rate, channels) read off the UI isolate on add, with file-name
    fallback; persisted with the playlist
  - **Multi-select** — long-press or Ctrl/Cmd/Shift-click rows, Sel toggles all
    visible tracks; Del removes the selection
  - **Drag to reorder** tracks using the grip handle (keeps the current track and
    selection attached to the right tracks)
  - Filter field, track-jump dropdown
  - **M3U / M3U8 / PLS import** and **M3U / PLS export** via the native file picker
  - Add (files or directory, with duplicate-path skipping) / Del / Sel / Sort,
    shuffle order, clear playlist, Media Library
- **Android background playback** — `audio_service` media session keeps music
  playing when the app is backgrounded and exposes play / pause / prev / next /
  stop / seek in the notification and on the lock screen.
- **Persistence** — playlist (with metadata), current index, volume, mute,
  shuffle/repeat, EQ settings, panel visibility and the selected theme are saved
  with `shared_preferences`.
- **Built-in demo track** — a generated retro synth loop plays on first launch.
- **Auto-adaptive layout** — the stage is designed at a 2× resolution and uniformly
  scaled to fit any screen:
  - Android portrait/tablet: stacked panels fill the whole screen, with the
    playlist editor expanding to use the remaining height
  - Android landscape: two-column layout (Main + Playlist | Equalizer)
  - Desktop: scales with the window, initial window sized to fit the stack

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| `Space` | Play / pause |
| `Z` / `B` | Previous / next track |
| `X` | Play |
| `C` | Pause |
| `V` | Stop |
| `S` | Toggle shuffle |
| `R` | Cycle repeat (off / all / one) |
| `M` | Mute / unmute |
| `←` / `→` | Seek back / forward 5 seconds |
| `↑` / `↓` | Volume up / down 5% |
| `Numpad 5` | Play / resume |
| `Numpad 4` / `6` | Previous / next track |
| `Numpad 1` / `3` | Jump 10 tracks back / forward |
| `Numpad 7` / `9` | Rewind / fast-forward 5 seconds |
| `Numpad 8` / `2` | Volume up / down 5% |
| `Numpad 0` | Open files and play |
| `Numpad .` | Jump to track |
| `Ctrl/Cmd+Numpad 0` | Add directory |
| `L` | Open files and play |
| `Shift+L` | Add directory (adds every audio file recursively, skipping duplicates) |
| `J` | Jump to track |
| `1`–`0` (equalizer focused) | Raise EQ band 1–10 by 1 dB |
| `Q`–`P` (equalizer focused) | Lower EQ band 1–10 by 1 dB |
| `` ` `` / `Tab` (equalizer focused) | Raise / lower preamp by 1 dB |
| `N` (equalizer focused) | Toggle EQ on / off |
| `A` (equalizer focused) | Toggle EQ auto preamp |
| `S` (equalizer focused) | Open EQ presets |
| `↑` / `↓` (playlist focused) | Select previous / next track |
| `PgUp` / `PgDn` (playlist focused) | Select one page up / down |
| `Home` / `End` (playlist focused) | Select first / last track |
| `Enter` (playlist focused) | Play selected track |
| `Ctrl/Cmd+A` | Select all tracks |
| `Ctrl/Cmd+I` | Invert selection |
| `Alt+↑` / `Alt+↓` | Move selected tracks up / down |
| `Delete` | Remove selected tracks |
| `Alt+E` / `Alt+G` / `Alt+L` | Toggle Equalizer / Playlist / show all panels |
| `Ctrl/Cmd+Shift+1/2/3` | Sort by title / file name / file path |
| `Alt+S` | Cycle themes (built-ins + loaded JSON / `.wsz` skins) |
| `F1` | Show the shortcut list |

Shortcuts are suspended while typing in the playlist filter or a dialog field.
Click the playlist track list to focus it; `↑`/`↓` then select tracks instead of
changing the volume, and `Enter` plays the selected track. Click the Equalizer
panel to focus it and use the Winamp EQ keys (`1`–`0`, `Q`–`P`, `` ` ``, `Tab`,
`N`, `A`, `S`); clicking elsewhere returns to the global shortcuts.

## Run

```bash
flutter pub get
flutter run -d macos      # macOS
flutter run -d windows    # Windows
flutter run -d linux      # Linux
flutter run -d android    # Android device / emulator
```

## Build

```bash
flutter build macos
flutter build windows
flutter build linux
flutter build apk --release
```

## CI & Releases

GitHub Actions (`.github/workflows/ci.yml`) runs `flutter analyze` and
`flutter test`, then builds Android (APK), macOS (zip), Linux (tar.gz) and
Windows (zip) release artifacts. Pushing a `v*` tag publishes a GitHub Release
with all four packages attached.

## Project layout

```text
lib/
  main.dart                  entry point (initializes Android media session)
  app.dart                   app theme + adaptive scaling stage
  skin.dart                  theme palettes/styles (Original, Bento, Modern), bevels, text
  skin_loader.dart           JSON skin parser + classic .wsz (pledit/viscolor) loader
  models/track.dart          track model + metadata fields
  state/player_controller.dart  SoLoud playback, real EQ, playlist, persistence
  state/spectrum_data.dart   FFT bins -> log-spaced visualizer bars
  services/background_audio.dart  Android audio_service handler
  utils/format.dart          duration formatting
  utils/metadata.dart        tag/duration/channel probing (audio_metadata_reader)
  utils/aiff.dart            pure-Dart AIFF/AIFC parser and WAV decoder
  utils/playlist_io.dart     M3U / PLS parser and writer
  widgets/
    main_window.dart         main player window + volume control
    equalizer_window.dart    equalizer window + response graph
    playlist_window.dart     playlist editor window (reorder, multi-select)
    skin_widgets.dart        buttons, title bar, window frame, sliders, menus
    skin_icons.dart          vector icon set (transport, volume, logo, ...)
    digital_display.dart     seven-segment time display
    visualizer.dart          spectrum analyzer (real FFT + simulated fallback)
    actions.dart             file pickers, playlist import/export, dialogs
assets/
  demo_retro.wav             built-in demo loop
  skins/                     bundled JSON colour skins (see docs/skins.md)
  fonts/                     Barlow Semi Condensed (OFL)
```

## Notes

- `flutter_soloud` is pinned to **4.1.7**: 5.x compiles native code through Dart
  build hooks (`hook/build.dart`), which fail on toolchains missing the
  `gen_kernel_aot.dart.snapshot` artifact. 4.1.7 uses CocoaPods / CMake and works
  everywhere. Its parametric EQ spaces 10 bands logarithmically between 30 Hz and
  16 kHz and exposes per-band gain (linear 0–4, 1.0 = 0 dB); the preamp is applied
  as master gain.
- Android: `MainActivity` extends `AudioServiceActivity`; the manifest declares
  the `AudioService` foreground service (type `mediaPlayback`) and
  `MediaButtonReceiver` used by `audio_service`.
- Android release builds shrink resources, which strips `audio_service_*`
  notification icons because the plugin resolves them by name at runtime.
  `android/app/src/main/res/raw/keep.xml` keeps them (`tools:keep`).
- Android application id / namespace: `com.chen3feng.amplayer`. Release builds
  are signed with `android/key.properties` when present and fall back to the
  debug key otherwise.
- `path_provider_foundation` is pinned to 2.5.1 via `dependency_overrides` to avoid
  the `objective_c` native-asset hook, which fails on some Flutter toolchains.
- Linux bundles include hicolor theme icons (`data/icons/hicolor`) and an
  `amplayer.desktop` entry. The GTK runner also loads the icon directly for
  X11 window managers; to pin AmPlayer in a desktop launcher, copy
  `amplayer.desktop` to `~/.local/share/applications/` and the icons to
  `~/.local/share/icons/hicolor/` (with `amplayer` on `PATH`).
