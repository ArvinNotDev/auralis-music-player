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

The application is under active development. Theme choice currently offers
system, light, and dark modes. Separate album, artist, genre, and folder views,
folder permission persistence, queue editing from a full player, lyrics,
equalizer, sleep timer, listening statistics, and Persian localization are not
implemented yet. Android playback and file access still need device-level
verification.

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
- `lib/music/` — track model, local library database, app controller, and audio
  service handler.
- `android/` — Android host, media service declaration, and build configuration.
- `docs/architecture.md` — application boundaries and data flow.

## Screenshots

Screenshots will be added after the application can be run and captured on an
Android device. No mock screenshots are included.

## License

MIT. See [LICENSE](LICENSE).
