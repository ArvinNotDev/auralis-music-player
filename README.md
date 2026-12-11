# Auralis

Auralis is an offline-first Flutter music player for Android. It indexes music
selected from local files, stores library and playlist data on-device, and uses
Android's media playback service for background playback and system controls.

## Current functionality

- Import individual audio files or scan a selected folder.
- Read common tags and embedded cover images during import.
- Store tracks, favorites, and playlists in a local SQLite database.
- Play, pause, seek, skip, shuffle, and repeat tracks from a queue.
- Use Android media notification and lock-screen transport controls.
- Search track titles, artists, and albums.
- Create playlists and add tracks to them.
- Open a Now Playing view with cover art, playback progress, and queue access.
- Choose from four full application themes: Obsidian, Amethyst, Porcelain, and
  Sunset, or create and manage custom color presets. Custom themes are saved
  locally and restored on launch.

## Themes

- **Obsidian** — charcoal and midnight navy with electric cyan and cool blue.
- **Amethyst** — deep plum and violet with lavender and lilac.
- **Porcelain** — warm ivory and cream with muted teal.
- **Sunset** — aubergine and warm charcoal with coral and amber.

Each preset styles the whole app, including navigation, lists, dialogs, playback
controls, progress indicators, and the Now Playing view. Theme selection takes
effect immediately and is stored locally.

Custom themes let users name and save their own palettes. Seven independent
color roles can be edited: background, surface, raised surface, primary accent,
secondary accent, main text, and muted text. Colors can be entered as HEX values
or adjusted with hue, saturation, and brightness controls. Presets can be
selected, edited, and deleted; the editor previews the palette and reports text
contrast before it is applied to the app.

The application is under active development. Separate album, artist, and genre
views, persistent folder permissions, lyrics, equalizer, sleep timer, listening
statistics, and Persian localization are not implemented yet. Android playback
and file access still need device-level verification.

## Build and run

Use Flutter stable with Dart 3.14 or newer and an Android SDK. Public Dart
packages resolve from the official `https://pub.dev` registry.

```sh
flutter pub get
flutter run -d <android-device-id>
flutter build apk --debug
```

The Gradle configuration uses Google's Maven repository and Maven Central for
Android dependencies. In the current development environment, the Flutter
artifact mirror returned HTTP 403 for AndroidX and Media3 packages during APK
build, so a successful APK build has not yet been verified.

## Project layout

- `lib/main.dart` — application UI and navigation.
- `lib/app/auralis_theme.dart` — centralized palettes and Material theme styling.
- `lib/music/` — track model, local library database, app controller, and audio
  service handler.
- `android/` — Android host, media service declaration, and build configuration.
- `docs/architecture.md` — application boundaries and data flow.

## Screenshots

Screenshots will be added after the application can be run and captured on an
Android device. No mock screenshots are included.

## License

MIT. See [LICENSE](LICENSE).
