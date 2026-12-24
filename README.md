# KeenAmp for Windows

KeenAmp is a Windows-focused fork of [Musly](https://github.com/dddevid/Musly) by dddevid and contributors. The original project and licence are retained below. This is a development build. The upstream download links below install Musly.

The Windows player loads the selected track first and keeps the rest of the queue in the app. Gapless playback is off by default. This may introduce a short pause between tracks. Enable it under Settings → Playback to use the original playlist loader. If a stream fails, the selection stays in place so you can press Play to retry.

## Windows library

Sign in to Navidrome to open the compact desktop player. The first scan loads track metadata in pages. A per-account local cache lets you start browsing during later refreshes. Search combines words across title, artist, album, genre, year and format. Click column headers to sort, double-click to play or right-click for more actions. The dashboard button switches to the original interface.

Press J or Ctrl+F to search, arrows to select, Enter to play, Q to enqueue, Space to pause or resume, and Z or B for previous or next. Escape clears the search. Click the current title to locate it.

**Top 10s** optionally reads a local file named `video20.json.gz` beside the executable. Supply a gzip-compressed UTF-8 JSON array of weeks in date order within each country. Each week contains a country code, ISO date, identifier and ten rows in ascending rank order. Each row contains rank, artist, title and an optional YouTube video ID (use an empty string for no ID). Chart data is separate from this repository. Countdown playback uses matching library tracks only. Clicking a video button opens the supplied YouTube link or sends an artist and title search to YouTube in the default browser.

### KeenAmp Radio

Open **Radio** beside Top 10s. Choose UK, AU or both and a single year, a decade or all years. Preview the order, duration and peak ranks, then choose **New mix** or **Start radio**. At least two matched tracks are required.

Each weekly appearance contributes 11 minus the rank in points. Selection uses the square root of total points to favour chart success while giving every distinct library track one turn per rotation. The player spaces out artists where possible. At the end it replaces the queue with a fresh rotation and avoids repeating the last song. Only Navidrome audio is used.

Start radio replaces the queue and turns off repeat and shuffle. Use Windows playback with casting and jukebox off. Pausing keeps the station. Stop, a new playlist, enabling repeat or shuffle, and exiting the app end automatic renewal.

## Build and check

Use Flutter 3.47.7, Visual Studio with Desktop development with C++ and a Windows environment that supports plugin symlinks.

```powershell
flutter pub get
flutter test test/providers
flutter build windows --release
```

Keep the entire `build/windows/x64/runner/Release` folder together and launch `KeenAmp.exe`. The Windows product name and user model ID are separate from Musly. Some in-app labels still use the upstream name.

For a listening check, select a track midway through a long queue, switch tracks rapidly, then let one finish. Check shuffle and repeat separately. If a track fails, check that Play retries the same selection. Automated tests use a simulated audio backend and do not measure real network or decoder latency.

---

# Musly

A free, cross-platform music player and streaming client for self-hosted libraries, web streams, and local audio files.

[Website](https://musly.devid.lol) · [Releases & Downloads](https://github.com/dddevid/Musly/releases) · [Discord Community](https://discord.gg/k9FqpbT65M) · [Crowdin Translations](https://crowdin.com/project/musly)

---

<p align="center">
  <img src="screenshots/Screenshot_20260101_024726.png" width="200" alt="Musly Home Screen" />
  <img src="screenshots/Screenshot_20260101_024746.png" width="200" alt="Now Playing Screen" />
  <img src="screenshots/Screenshot_20260101_024751.png" width="200" alt="Synchronized Lyrics" />
  <img src="screenshots/Screenshot_20260101_024803.png" width="200" alt="Library View" />
</p>

---

## Supported Music Sources & Servers

Musly connects to a wide variety of music sources in a single client:

- **Web Stream**: Direct music search and on-demand streaming from open web sources. No server, user account, or login required, search for songs, discover tracks, create local playlists, cache audio locally, and get time-synced lyrics automatically.
- **Navidrome**: Full Subsonic API support for browsing albums, artists, playlists, genres, and favorites.
- **Jellyfin & Emby**: Direct API connection with user authentication and media library browsing.
- **Subsonic / Airsonic / Gonic**: Standard Subsonic API compatible servers.
- **Internet Radio**: Directory of thousands of live internet radio stations worldwide powered by Radio Browser, plus custom stream URLs.
- **Local Audio Files**: Direct device storage playback supporting MP3, FLAC, AAC, WAV, OGG, OPUS, and M4A.

---

## Supported Platforms

Musly is built with Flutter and runs natively across desktop, mobile, and TV:

- **Linux**: Available across all major distribution ecosystems:
  - `.deb` (Debian, Ubuntu, Linux Mint)
  - `.rpm` (Fedora, RHEL, openSUSE)
  - `.pkg.tar.zst` (Arch Linux, Manjaro)
  - `.AppImage` (Universal standalone executable for any distribution)
  - `.flatpak` (Flatpak standalone bundle)
  - `.snap` (Snap package)
  - `.tar.gz` (Portable standalone archive)
- **Windows**: Windows 10/11 setup installer (`musly-setup.exe`) and portable standalone archive (`musly-windows.zip`).
- **macOS**: Drag-and-drop installer (`musly-macos.dmg`) for Apple Silicon and Intel Macs.
- **iOS**: Sideloadable IPA (`musly-ios.ipa` via AltStore, Sideloadly, or similar), supporting iOS 15.0 and newer.
- **Android**: Universal APK (`app-release.apk`) supporting phones, tablets, foldables, and Android Auto integration.
- **Tizen**: Native Smart TV package (`.tpk`) for Samsung TVs (Tizen 4.0+ / 2018 or newer).
- **Web**: Progressive web client.

Download the latest version for your platform from [GitHub Releases](https://github.com/dddevid/Musly/releases/latest).

---

## Features

### Audio & Playback
- Gapless playback and ReplayGain loudness normalization.
- Smart radio queues with auto-refill based on your favorite tracks and artists.
- Sleep timer, custom playback speeds, and loop/repeat modes.
- Media session integration (system media controls, lock screen player, headphone buttons).

### Synchronized Lyrics
- Time-synced lyrics with interactive tap-to-seek.
- Desktop fullscreen lyrics view with smooth auto-scroll.
- Automatic screen wake lock control while lyrics are open.

### Desktop Experience
- Dedicated desktop layout with persistent sidebar and collapsible navigation.
- Desktop player bar with direct playlist navigation and track options.
- Spotverlay desktop overlay integration.
- System tray and media key support (SMTC on Windows, MPRIS on Linux).

### Offline & Portability
- Download individual tracks, entire albums, and playlists for offline playback.
- Local playlist management independent of remote servers.
- Granular cache controls and storage management.

### Casting & Remote Control
- Cast audio to UPnP, DLNA, and network cast devices directly from the app.

### Customization & Stats
- Material 3 Dynamic Colors (Material You) that adapt to album artwork or system accents.
- Light, dark, and true OLED black themes.
- Musly Wrapped: in-app listening statistics, top genres, and yearly rewind summaries.

---

## Getting Started

1. Download Musly for your operating system from the [Releases page](https://github.com/dddevid/Musly/releases/latest).
2. Launch the app and pick your music source:
   - **Self-Hosted Server** (Navidrome, Subsonic, Jellyfin, Emby): enter your server URL, username, and password.
   - **Web Stream**: start searching and streaming immediately with zero setup.
   - **Local Storage**: select your music folder to index audio files.
   - **Internet Radio**: explore live stations by genre or country.
3. Tap **Connect** and start listening.

---

## Building from Source

### Setup
```bash
git clone https://github.com/dddevid/Musly.git
cd Musly
flutter pub get
flutter run
```

---

## Translations

Musly is translated into 27 languages thanks to community contributors on Crowdin:

- [Contribute Translations on Crowdin](https://crowdin.com/project/musly)
- See [TRANSLATIONS.md](TRANSLATIONS.md) for contribution guidelines.

---

## Community

Have questions, feedback, or ideas?
- Join the [Musly Discord](https://discord.gg/k9FqpbT65M) community.
- Report bugs or submit feature requests on [GitHub Issues](https://github.com/dddevid/Musly/issues).

---

## License

This project is open source and distributed under the **Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0)** License. See [LICENSE](LICENSE) for details.

> [!IMPORTANT]
> Do not redistribute or publish this app to commercial application stores.

---

<div align="center">
  <sub>Made with ❤️ in Italy by an Albanian developer</sub>
</div>
