# Auralis

**A calm, offline-first music player for Android.** Auralis builds a personal
music library from audio already on your device, with a focused player,
background controls, and an interface you can make your own.

[![Android](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)](https://www.android.com/)
[![Flutter](https://img.shields.io/badge/built_with-Flutter-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

## Download

**Auralis 0.1.1 — ARM64 APK:** [Download from GitHub Releases](https://github.com/ArvinNotDev/auralis-music-player/releases/download/v0.1.1/Auralis-0.1.1-arm64-v8a.apk)

The published APK targets 64-bit ARM Android devices (`arm64-v8a`). Download the
APK, open it on your device, and allow installation from your browser or file
manager if Android asks. The first launch can scan music on your device or let
you choose files and folders manually.

## Screenshots

<p align="center">
  <img src="photo_2026-12-12_01-42-33.jpg" alt="Auralis Home screen in the Sunset theme" width="240" />
  &nbsp;&nbsp;
  <img src="photo_2026-12-12_01-42-42.jpg" alt="Auralis music Library screen" width="240" />
  &nbsp;&nbsp;
  <img src="photo_2026-12-12_01-42-45.jpg" alt="Auralis Now Playing screen" width="240" />
</p>

## Features

- **Your local library:** Discover music on the device or import audio from
  selected files and folders. Browse songs, albums, artists, genres, folders,
  favorites, and playlists.
- **Full playback controls:** Manage a play queue, seek, skip, shuffle, repeat,
  and adjust playback speed. Android media notifications, lock-screen controls,
  and headset actions keep playback available outside the app.
- **Lyrics:** Add lyrics yourself or look them up on LRCLIB. Timed lyrics follow
  playback, and saved lyrics remain available offline.
- **Sound controls:** Adjust Android's playback equalizer when the device
  supports it.
- **Make it yours:** Choose a built-in theme or create custom color palettes.
  Select English or Persian for the app interface.
- **Backups:** Export and restore playlists, favorites, listening counts, and
  saved lyrics. Audio files themselves stay in their original locations.
- **Android integration:** Share tracks, manage audio permissions, and use
  native media controls and notifications.

## Privacy and storage

Auralis is designed around music stored on your device. Your library index,
playlists, preferences, and saved lyrics are stored locally. Auralis does not
upload or copy your audio files. Online lyric lookup is optional; when requested,
the song's title and available artist or album details are sent to LRCLIB to
find a match.

## Build from source

### Requirements

- Flutter stable with Dart **3.14 or newer**
- Android SDK and an Android device or emulator
- An `arm64-v8a` device for the published APK

### Run locally

```sh
flutter pub get
flutter run -d <android-device-id>
```

### Build the ARM64 release APK

```sh
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

The APK is written to `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.
For a debug build during development, run `flutter build apk --debug`.

## Project structure

```text
lib/
  app/       Themes, localization, and shared application setup
  music/     Library storage, discovery, metadata, and playback services
  ui/        Home, library, search, playlists, player, lyrics, and settings
android/     Android host, media session, permissions, and native integrations
docs/        Architecture notes
```

## Contributing

Bug reports and focused improvements are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md)
for development guidance. The app is under active development; device-specific
behavior can vary across Android versions and audio hardware.

## License

Auralis is released under the [MIT License](LICENSE).
