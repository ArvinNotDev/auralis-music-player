# Auralis

<p align="center">
  <strong>Your music. Your themes. Your home screen.</strong><br />
  An offline-first Android music player designed around the music already on your device.
</p>

<p align="center">
  <a href="https://github.com/ArvinNotDev/auralis-music-player/releases/latest"><img src="https://img.shields.io/github/v/release/ArvinNotDev/auralis-music-player?display_name=tag&style=for-the-badge&color=19c56b" alt="Latest release" /></a>
  <img src="https://img.shields.io/badge/Android-arm64--v8a-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android ARM64" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-8b7cf6?style=for-the-badge" alt="MIT license" /></a>
</p>

Auralis brings your on-device music together in a fast, expressive player. Build a library from local audio, shape the interface with a theme that fits your taste, and control playback from the player, Android notifications, or a customizable home screen widget.

## Get Auralis

### Auralis 0.2.1

**[Download the Android ARM64 APK](https://github.com/ArvinNotDev/auralis-music-player/releases/download/v0.2.1/Auralis-0.2.1-arm64-v8a.apk)** · [Release notes](https://github.com/ArvinNotDev/auralis-music-player/releases/tag/v0.2.1)

This release adds three graphics profiles, refined Liquid Glass surfaces, and a more balanced full-screen player layout. It is built for modern 64-bit ARM Android phones (`arm64-v8a`). Download the APK to your phone, open it, and follow Android's install prompt. If asked, allow your browser or file manager to install apps. Your library and preferences remain on the device when you update the app.

## A look inside

<p align="center">
  <img src="2026-12-13-033049.png" alt="Auralis Home screen with a dark green theme and recently played music" width="31%" />
  &nbsp;
  <img src="2026-12-13-033249.png" alt="Auralis Home screen in the light Porcelain theme" width="31%" />
  &nbsp;
  <img src="2026-12-13-033357.png" alt="Auralis Library with music browsing and playback controls" width="31%" />
</p>

<p align="center"><sub>Home in Spotify and Porcelain themes · Library in SoundCloud theme</sub></p>

## What you can do

- **Build your library your way.** Scan music on your device or pick audio files and folders. Browse songs, albums, artists, genres, folders, favorites, and playlists; search your collection and edit track details.
- **Keep listening anywhere.** Play from a queue with seek, shuffle, repeat, and playback speed controls. Android media notifications, lock-screen controls, headset actions, and the compact in-app player keep playback close at hand.
- **Add a home screen player.** Choose from nine Android widgets, each with its own Auralis theme. See track details and artwork, control playback, and seek through a track. Widget controls can resume playback after you leave the app.
- **Make the sound yours.** Use Android's available audio effects and equalizer controls, with settings saved on your device.
- **Choose your look.** Pick from nine built-in palettes—Obsidian, Amethyst, Porcelain, Sunset, Spotify, SoundCloud, Aurora, Forest, and Rose Quartz—or create your own. The interface is available in English and Persian.
- **Bring lyrics along.** Add lyrics manually or search LRCLIB. Timed lyrics follow the song, and saved lyrics are available offline.
- **Keep your library safe.** Export or restore playlists, favorites, listening counts, and saved lyrics. Backup files do not include your audio; tracks stay where they are.
- **Use native Android actions.** Share tracks, manage audio access, and control playback through Android's media session and notifications.

## Privacy by design

Auralis is built for music stored on your device. Your library index, playlists, favorites, themes, preferences, and saved lyrics are kept locally. The app does not upload or copy your audio files. Lyrics lookup is optional; when you request a match, Auralis sends the song title and available artist or album details to LRCLIB.

## Install and update

The release APK is a direct-install Android package for `arm64-v8a`. Install it on a compatible 64-bit ARM phone. When updating, install the new APK over the existing Auralis installation to keep the same app data. Android may ask you to confirm installation from the app you used to download the file.

## Build from source

### Requirements

- Flutter stable and Dart **3.14 or later**
- Android SDK with the project-required platform and build tools
- An Android device or emulator; the published release targets `arm64-v8a`

### Run on a connected device

```sh
flutter pub get
flutter run -d <android-device-id>
```

### Build the release APK

```sh
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

The ARM64 APK is generated at `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

## Project map

```text
lib/
  app/       App setup, themes, and localization
  music/     Library, discovery, metadata, storage, and playback
  ui/        Home, library, player, lyrics, search, and settings
android/     Android player service, widgets, permissions, and platform code
docs/        Architecture and development notes
```

## Contributing

Bug reports and focused improvements are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a change. Auralis is actively developed, and behavior can vary across Android versions and device audio features.

## License

Auralis is available under the [MIT License](LICENSE).
